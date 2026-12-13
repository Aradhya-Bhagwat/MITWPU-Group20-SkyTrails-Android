import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/account_sheet.dart';
import '../../../core/widgets/in_app_browser_screen.dart';
import '../../auth/services/user_session.dart';
import '../../navigation/widgets/liquid_glass_nav_bar.dart';
import '../../watchlist/services/watchlist_repository.dart';
import '../models/home_models.dart';
import '../services/home_repository.dart';
import '../widgets/news_card.dart';
import '../widgets/prediction_action_card.dart';
import '../widgets/section_header.dart';
import '../widgets/spot_to_visit_card.dart';
import '../widgets/upcoming_bird_card.dart';
import '../widgets/your_area_card.dart';
import 'all_spots_screen.dart';
import 'all_upcoming_birds_screen.dart';
import 'bird_information_screen.dart';
import 'bird_migration_map_screen.dart';
import 'bird_selection_screen.dart';
import 'predict_map_screen.dart';

/// Home screen matching iOS `HomeViewController.swift`.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const NewsItem _emptyNewsItem = NewsItem(
    title: 'The Birds are Resting',
    summary:
        'No new stories at the moment. Check back soon for the latest updates from the avian world.',
    link: '',
    imageName: 'feather',
    sourceName: 'SkyTrails Nature Desk',
  );

  final PageController _newsPageController = PageController(viewportFraction: 0.85);

  HomeScreenData? _data;
  bool _isLoading = true;
  bool _isFetchingData = false;
  bool _pendingRefreshRequested = false;
  int _currentNewsPage = 0;
  Set<String> _favoriteBirdNames = {};

  @override
  void initState() {
    super.initState();
    LocationService.instance.addListener(_onLocationOrAuthChanged);
    UserSession.instance.addListener(_onLocationOrAuthChanged);
    WatchlistRepository.instance.addListener(_syncFavoriteNames);
    _loadData(forceRefresh: false);
    _syncFavoriteNames();
  }

  @override
  void dispose() {
    LocationService.instance.removeListener(_onLocationOrAuthChanged);
    UserSession.instance.removeListener(_onLocationOrAuthChanged);
    WatchlistRepository.instance.removeListener(_syncFavoriteNames);
    _newsPageController.dispose();
    super.dispose();
  }

  void _onLocationOrAuthChanged() {
    _loadData(forceRefresh: true);
  }

  Future<void> _syncFavoriteNames() async {
    try {
      final myWlId = await WatchlistRepository.instance.ensureMyWatchlistExists();
      final entries =
          await WatchlistRepository.instance.fetchEntriesForWatchlist(myWlId);
      final names = entries
          .map((e) => (e.bird?.commonName ?? '').trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toSet();
      if (mounted) {
        setState(() => _favoriteBirdNames = names);
      }
    } catch (_) {}
  }

  Future<void> _loadData({required bool forceRefresh}) async {
    if (_isFetchingData) {
      if (forceRefresh) {
        _pendingRefreshRequested = true;
      }
      return;
    }
    _isFetchingData = true;
    if (mounted && _data == null) {
      setState(() => _isLoading = true);
    }
    try {
      final loc = LocationService.instance;
      final result = await HomeRepository.instance.getHomeScreenData(
        lat: loc.lat,
        lon: loc.lon,
        locationName: loc.locationName,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _data = result;
          _isLoading = false;
        });
      }
    } finally {
      _isFetchingData = false;
      if (_pendingRefreshRequested && mounted) {
        _pendingRefreshRequested = false;
        _loadData(forceRefresh: true);
      }
    }
  }

  void _onProfileTapped() => AccountSheet.show(context);

  void _openAreaPredictionMap(HotspotPrediction hotspot) {
    final now = DateTime.now();
    final input = PredictionInputData(
      locationName: hotspot.placeName,
      locationDetail: hotspot.locationDetail,
      latitude: hotspot.lat,
      longitude: hotspot.lon,
      areaValueKm: hotspot.pinRadiusKm.round().clamp(1, 50),
      startDate: now,
      endDate: now.add(const Duration(days: 7)),
    );
    final results = hotspot.birdSpecies
        .map((b) => FinalPredictionResult(
              birdName: b.birdName,
              imageName: b.birdImageName,
              likelySpot: hotspot.placeName,
              matchedInputIndex: 0,
              lat: hotspot.lat,
              lon: hotspot.lon,
              spottingProbability: b.sightabilityPercent,
              weekNumber: b.weekNumber ?? hotspot.weekNumber,
              residencyStatus: b.residencyStatus,
              ebirdSpeciesCode: b.ebirdSpeciesCode,
              weekScores: b.weekScores,
              peakWeek: b.peakWeek,
              allWeekNumbers: b.allWeekNumbers,
            ))
        .toList();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PredictMapScreen(
          startInInputMode: false,
          initialInputs: [input],
          initialResults: results,
        ),
      ),
    );
  }

  Future<void> _toggleAreaFavorite(
    BirdSpeciesDisplay bird,
    HotspotPrediction hotspot,
  ) async {
    final added = await HomeRepository.instance.toggleBirdInMyWatchlist(
      commonName: bird.birdName,
      speciesCode: bird.ebirdSpeciesCode,
      lat: hotspot.lat,
      lon: hotspot.lon,
      locationName: hotspot.locationDetail,
    );
    if (!mounted) return;
    setState(() {
      final updated = Set<String>.from(_favoriteBirdNames);
      final key = bird.birdName.toLowerCase();
      if (added) {
        updated.add(key);
      } else {
        updated.remove(key);
      }
      _favoriteBirdNames = updated;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          added
              ? 'Added ${bird.birdName} to My Watchlist'
              : 'Removed ${bird.birdName} from My Watchlist',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _openBirdInfo(BirdSpeciesDisplay bird) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BirdInformationScreen(
          birdName: bird.birdName,
          speciesCode: bird.ebirdSpeciesCode,
          imageName: bird.birdImageName,
        ),
      ),
    );
  }

  void _openUpcomingBirdMap(UpcomingBirdUI bird) {
    final now = DateTime.now();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BirdMigrationMapScreen(
          birds: [
            BirdDateInput(
              birdId: bird.ebirdSpeciesCode ?? bird.title,
              commonName: bird.title,
              imageName: bird.imageName,
              ebirdSpeciesCode: bird.ebirdSpeciesCode,
              startDate: now,
              endDate: now.add(const Duration(days: 7)),
            ),
          ],
          isPredictFlow: false,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final newsList = (data?.news.isNotEmpty == true)
        ? data!.news
        : const [_emptyNewsItem];
    final upcoming = data?.upcomingBirds ?? const [];
    final spots = data?.spots ?? const [];
    final bottomInset = RootShellScope.of(context)?.bottomPadding ?? 24.0;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _loadData(forceRefresh: true),
        child: CustomScrollView(
          slivers: [
            RootScreenHeaderSliver(
              title: 'Home',
              onProfileTap: _onProfileTapped,
            ),
            if (_isLoading && data == null)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              // Section 0: Your Area
              if (data?.areaCard != null) ...[
                const SliverToBoxAdapter(
                  child: SectionHeader(title: 'Your Area'),
                ),
                SliverToBoxAdapter(
                  child: YourAreaCard(
                    hotspot: data!.areaCard!,
                    favoriteBirdNames: _favoriteBirdNames,
                    onCardTap: () => _openAreaPredictionMap(data.areaCard!),
                    onBirdTap: _openBirdInfo,
                    onToggleFavorite: (bird) =>
                        _toggleAreaFavorite(bird, data.areaCard!),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              ],

              // Section 1: This Week's Species
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: "This Week's Species",
                  onChevronTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AllUpcomingBirdsScreen(
                        watchlistBirds: data?.watchlistUpcomingBirds ?? const [],
                        recommendedBirds: data?.recommendedBirds ?? upcoming,
                        allUpcoming: upcoming,
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 190,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    itemCount: upcoming.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (_, index) {
                      if (index == 0) {
                        return SizedBox(
                          width: 170,
                          child: PredictionActionCard(
                            icon: Icons.route_rounded,
                            title: 'Predict Migrations',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => BirdSelectionScreen(
                                  initialRegionalBirds: upcoming,
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                      final bird = upcoming[index - 1];
                      return SizedBox(
                        width: 170,
                        child: UpcomingBirdCard(
                          bird: bird,
                          onTap: () => _openUpcomingBirdMap(bird),
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Section 2: Top Birding Spots
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: 'Top Birding Spots',
                  onChevronTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AllSpotsScreen(
                        watchlistSpots: data?.watchlistSpots ?? const [],
                        recommendedSpots: data?.recommendedSpots ?? spots,
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 190,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    itemCount: spots.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (_, index) {
                      if (index == 0) {
                        return SizedBox(
                          width: 170,
                          child: PredictionActionCard(
                            icon: Icons.pin_drop_outlined,
                            title: 'Find Your Spots',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const PredictMapScreen(
                                  startInInputMode: true,
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                      final spot = spots[index - 1];
                      return SizedBox(
                        width: 170,
                        child: SpotToVisitCard(
                          spot: spot,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PredictMapScreen(
                                startInInputMode: false,
                                initialSpot: spot,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Section 3: Birders' Gossip
              const SliverToBoxAdapter(
                child: SectionHeader(title: "Birders' Gossip"),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 320,
                  child: PageView.builder(
                    controller: _newsPageController,
                    itemCount: newsList.length,
                    onPageChanged: (page) => setState(() => _currentNewsPage = page),
                    itemBuilder: (_, index) {
                      final item = newsList[index];
                      return NewsCard(
                        item: item,
                        onTap: () {
                          if (item.link.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('No article link available right now.'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                            return;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => InAppBrowserScreen(
                                url: item.link,
                                title: item.sourceName ?? item.title,
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
              if (newsList.length > 1)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(top: 8, bottom: bottomInset),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(newsList.length, (i) {
                        final active = i == _currentNewsPage;
                        return GestureDetector(
                          onTap: () => _newsPageController.animateToPage(
                            i,
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOut,
                          ),
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: active ? 8 : 6,
                            height: active ? 8 : 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: active
                                  ? AppTheme.systemTeal
                                  : Colors.grey.withValues(alpha: 0.4),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
            ],
          ],
        ),
      ),
    );
  }
}
