import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/widgets/account_sheet.dart';
import '../../../core/widgets/in_app_browser_screen.dart';
import '../../../core/widgets/profile_location_header.dart';
import '../../auth/services/user_session.dart';
import '../models/home_models.dart';
import '../services/home_repository.dart';
import '../widgets/news_card.dart';
import '../widgets/prediction_action_card.dart';
import '../widgets/section_header.dart';
import '../widgets/spot_to_visit_card.dart';
import '../widgets/upcoming_bird_card.dart';
import '../widgets/your_area_card.dart';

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
  int _currentNewsPage = 0;

  @override
  void initState() {
    super.initState();
    LocationService.instance.addListener(_onLocationOrAuthChanged);
    UserSession.instance.addListener(_onLocationOrAuthChanged);
    _loadData(forceRefresh: false);
  }

  @override
  void dispose() {
    LocationService.instance.removeListener(_onLocationOrAuthChanged);
    UserSession.instance.removeListener(_onLocationOrAuthChanged);
    _newsPageController.dispose();
    super.dispose();
  }

  void _onLocationOrAuthChanged() {
    _loadData(forceRefresh: true);
  }

  Future<void> _loadData({required bool forceRefresh}) async {
    if (mounted && _data == null) {
      setState(() => _isLoading = true);
    }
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
  }

  void _onProfileTapped() => AccountSheet.show(context);

  void _showStageNotice(String featureName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$featureName will be migrated in the next stage.'),
        duration: const Duration(seconds: 2),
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

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _loadData(forceRefresh: true),
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              floating: false,
              pinned: true,
              expandedHeight: 96,
              flexibleSpace: const FlexibleSpaceBar(
                titlePadding: EdgeInsetsDirectional.only(start: 16, bottom: 14),
                title: Text(
                  'Home',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12, top: 6),
                  child: ProfileLocationHeader(onProfileTap: _onProfileTapped),
                ),
              ],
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
                    onCardTap: () => _showStageNotice('Spot Prediction Map'),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              ],

              // Section 1: This Week's Species
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: "This Week's Species",
                  onChevronTap: () => _showStageNotice("All This Week's Species"),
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
                            icon: Icons.route,
                            title: 'Predict Migrations',
                            onTap: () => _showStageNotice('Predict Migrations'),
                          ),
                        );
                      }
                      final bird = upcoming[index - 1];
                      return SizedBox(
                        width: 170,
                        child: UpcomingBirdCard(
                          bird: bird,
                          onTap: () => _showStageNotice(bird.title),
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
                  onChevronTap: () => _showStageNotice('Explore All Hotspots'),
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
                            icon: Icons.add_location_alt,
                            title: 'Find Your Spots',
                            onTap: () => _showStageNotice('Find Your Spots'),
                          ),
                        );
                      }
                      final spot = spots[index - 1];
                      return SizedBox(
                        width: 170,
                        child: SpotToVisitCard(
                          spot: spot,
                          onTap: () => _showStageNotice(spot.title),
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
                  height: 300,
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
                            _showStageNotice('Article preview');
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
                    padding: const EdgeInsets.only(top: 8, bottom: 24),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(newsList.length, (i) {
                        final active = i == _currentNewsPage;
                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: active ? 8 : 6,
                          height: active ? 8 : 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: active
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey.withValues(alpha: 0.4),
                          ),
                        );
                      }),
                    ),
                  ),
                )
              else
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ],
        ),
      ),
    );
  }
}
