import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../models/home_models.dart';
import '../services/home_repository.dart';
import '../widgets/prediction_action_card.dart';
import '../widgets/spot_to_visit_card.dart';
import 'predict_map_screen.dart';

/// Full birding hotspots explorer matching iOS `AllSpotsViewController.swift`.
class AllSpotsScreen extends StatefulWidget {
  final List<PopularSpotUI> watchlistSpots;
  final List<PopularSpotUI> recommendedSpots;

  const AllSpotsScreen({
    super.key,
    required this.watchlistSpots,
    required this.recommendedSpots,
  });

  @override
  State<AllSpotsScreen> createState() => _AllSpotsScreenState();
}

class _AllSpotsScreenState extends State<AllSpotsScreen> {
  late List<PopularSpotUI> _watchlistSpots;
  late List<PopularSpotUI> _recommendedSpots;
  SpotSortOption _sortOption = SpotSortOption.findingHigh;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _watchlistSpots = List<PopularSpotUI>.from(widget.watchlistSpots);
    _recommendedSpots = List<PopularSpotUI>.from(widget.recommendedSpots);
    _applySort();
  }

  void _applySort() {
    int cmp(PopularSpotUI a, PopularSpotUI b) {
      switch (_sortOption) {
        case SpotSortOption.nameAZ:
          return a.title.compareTo(b.title);
        case SpotSortOption.nameZA:
          return b.title.compareTo(a.title);
        case SpotSortOption.findingHigh:
          return b.speciesCount.compareTo(a.speciesCount);
        case SpotSortOption.findingLow:
          return a.speciesCount.compareTo(b.speciesCount);
      }
    }

    _watchlistSpots.sort(cmp);
    _recommendedSpots.sort(cmp);
  }

  Future<void> _refreshLiveHotspots() async {
    setState(() => _isRefreshing = true);
    final refreshed = await HomeRepository.instance.getLiveRecommendedSpots(
      lat: LocationService.instance.lat,
      lon: LocationService.instance.lon,
      existingSpots: _recommendedSpots,
    );
    if (!mounted) return;
    setState(() {
      _recommendedSpots = refreshed;
      _applySort();
      _isRefreshing = false;
    });
  }

  void _openSpotPrediction(PopularSpotUI spot) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PredictMapScreen(
          startInInputMode: false,
          initialSpot: spot,
        ),
      ),
    );
  }

  void _openFindYourSpots() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const PredictMapScreen(startInInputMode: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore Hotspots'),
        actions: [
          IconButton(
            tooltip: 'Refresh Live Hotspots',
            onPressed: _isRefreshing ? null : _refreshLiveHotspots,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
          PopupMenuButton<SpotSortOption>(
            initialValue: _sortOption,
            onSelected: (opt) {
              setState(() {
                _sortOption = opt;
                _applySort();
              });
            },
            icon: const Icon(Icons.swap_vert),
            tooltip: 'Sort Hotspots',
            itemBuilder: (_) => SpotSortOption.values
                .map((o) => PopupMenuItem(
                      value: o,
                      child: Row(
                        children: [
                          if (o == _sortOption)
                            const Icon(
                              Icons.check,
                              size: 16,
                              color: AppTheme.systemTeal,
                            )
                          else
                            const SizedBox(width: 16),
                          const SizedBox(width: 8),
                          Text(o.label),
                        ],
                      ),
                    ))
                .toList(),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Text(
                'Your Saved Spots',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 195,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.78,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (index == 0) {
                    return PredictionActionCard(
                      icon: Icons.location_on_rounded,
                      title: 'Find Your Spots',
                      onTap: _openFindYourSpots,
                    );
                  }
                  final spot = _watchlistSpots[index - 1];
                  return SpotToVisitCard(
                    spot: spot,
                    onTap: () => _openSpotPrediction(spot),
                  );
                },
                childCount: _watchlistSpots.length + 1,
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 24, 16, 10),
              child: Text(
                'Trending Hotspots',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 195,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.78,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final spot = _recommendedSpots[index];
                  return SpotToVisitCard(
                    spot: spot,
                    onTap: () => _openSpotPrediction(spot),
                  );
                },
                childCount: _recommendedSpots.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
