import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../../core/services/location_service.dart';
import '../../../core/services/platform_actions_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/account_sheet.dart';
import '../../../core/widgets/in_app_browser_screen.dart';
import '../../../core/widgets/location_picker_sheet.dart';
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

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const NewsItem _emptyNewsItem = NewsItem(
    title: 'The Birds are Resting',
    summary: 'No new stories at the moment. Check back soon for the latest updates from the avian world.',
    link: '',
    imageName: 'feather',
    sourceName: 'SkyTrails Nature Desk',
  );

  final PageController _newsPageController = PageController(
    viewportFraction: 0.85,
  );

  HomeScreenData? _data;
  bool _isLoading = true;
  bool _isUpdatingArea = false;
  bool _hasLoadedOnce = false;
  int _fetchGeneration = 0;
  String _loadingStatusMessage = 'Loading your area...';
  int _currentNewsPage = 0;
  Set<String> _favoriteBirdNames = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LocationService.instance.addListener(_onLocationOrAuthChanged);
    UserSession.instance.addListener(_onLocationOrAuthChanged);
    WatchlistRepository.instance.addListener(_syncFavoriteNames);
    _loadData(forceRefresh: false, isInitialLoad: true);
    _syncFavoriteNames();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LocationService.instance.removeListener(_onLocationOrAuthChanged);
    UserSession.instance.removeListener(_onLocationOrAuthChanged);
    WatchlistRepository.instance.removeListener(_syncFavoriteNames);
    _newsPageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(LocationService.instance.syncPermissionOnResume());
    }
  }

  void _onLocationOrAuthChanged() {
    _loadData(forceRefresh: true, isInitialLoad: !_hasLoadedOnce);
  }

  Future<void> _syncFavoriteNames() async {
    try {
      final myWlId = await WatchlistRepository.instance
          .ensureMyWatchlistExists();
      final entries = await WatchlistRepository.instance
          .fetchEntriesForWatchlist(myWlId);
      final names = entries
          .map((e) => (e.bird?.commonName ?? '').trim().toLowerCase())
          .where((s) => s.isNotEmpty)
          .toSet();
      if (mounted) {
        setState(() => _favoriteBirdNames = names);
      }
    } catch (_) {}
  }

  Future<void> _loadData({
    required bool forceRefresh,
    bool isInitialLoad = false,
  }) async {
    final activeGeneration = ++_fetchGeneration;
    final loc = LocationService.instance;
    final activeName = loc.resolvedLocationName;
    final isDenied = loc.shouldPromptLocationAccess;

    final loadingMessage =
        (!isInitialLoad &&
            !isDenied &&
            activeName != null &&
            activeName.trim().isNotEmpty)
        ? 'Loading birds in $activeName...'
        : (isInitialLoad ? 'Loading your area...' : 'Updating your area...');

    if (mounted) {
      setState(() {
        _isUpdatingArea = true;
        _loadingStatusMessage = loadingMessage;
        if (_data == null) {
          _isLoading = true;
        }
      });
    }

    try {
      var isCurrentlyDenied = loc.shouldPromptLocationAccess;
      if (isInitialLoad &&
          !loc.isManualOverride &&
          !loc.hasPromptedOsPermission &&
          loc.lastStatus == LocationPermissionStatus.denied) {
        await loc.refreshGpsLocation(requestPermission: true);
        if (!mounted || activeGeneration != _fetchGeneration) return;
        isCurrentlyDenied = loc.shouldPromptLocationAccess;
      }

      double? queryLat = isCurrentlyDenied ? null : loc.resolvedLat;
      double? queryLon = isCurrentlyDenied ? null : loc.resolvedLon;
      String? queryName = isCurrentlyDenied ? null : loc.resolvedLocationName;

      if (!isCurrentlyDenied && !loc.isManualOverride && queryLat == null) {
        await loc.refreshGpsLocation(requestPermission: false);
        if (!mounted || activeGeneration != _fetchGeneration) return;
        final updatedDenied = loc.shouldPromptLocationAccess;
        queryLat = updatedDenied ? null : loc.resolvedLat;
        queryLon = updatedDenied ? null : loc.resolvedLon;
        queryName = updatedDenied ? null : loc.resolvedLocationName;
      }

      final result = await HomeRepository.instance.getHomeScreenData(
        lat: queryLat,
        lon: queryLon,
        locationName: queryName,
        forceRefresh: forceRefresh,
      );
      if (!mounted || activeGeneration != _fetchGeneration) return;

      setState(() {
        _data = result;
        _isLoading = false;
        _hasLoadedOnce = true;
      });
    } finally {
      if (mounted && activeGeneration == _fetchGeneration) {
        setState(() {
          _isUpdatingArea = false;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleEnableLocationFromCard() async {
    await PlatformActionsService.instance.openAppSettings();
  }

  Future<void> _openLocationPickerFromCard() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const LocationPickerSheet(),
    );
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
        .map(
          (b) => FinalPredictionResult(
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
          ),
        )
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showLocationDeniedCard =
        LocationService.instance.shouldPromptLocationAccess;

    return Scaffold(
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: () =>
                _loadData(forceRefresh: true, isInitialLoad: false),
            child: CustomScrollView(
              slivers: [
                RootScreenHeaderSliver(
                  title: 'Home',
                  onProfileTap: _onProfileTapped,
                ),
                if (_isLoading && data == null && !showLocationDeniedCard)
                  const SliverFillRemaining(child: SizedBox.shrink())
                else ...[
                  // Section 0: Your Area
                  if (showLocationDeniedCard || data?.areaCard != null) ...[
                    const SliverToBoxAdapter(
                      child: SectionHeader(title: 'Your Area'),
                    ),
                    SliverToBoxAdapter(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: Curves.easeIn,
                        child: showLocationDeniedCard
                            ? YourAreaLocationDeniedCard(
                                key: const ValueKey('area_denied'),
                                onEnableLocation: _handleEnableLocationFromCard,
                                onSearchLocation: _openLocationPickerFromCard,
                              )
                            : YourAreaCard(
                                key: ValueKey(
                                  'area_${data!.areaCard!.placeName}_${data.areaCard!.lat.toStringAsFixed(2)}_${data.areaCard!.lon.toStringAsFixed(2)}',
                                ),
                                hotspot: data.areaCard!,
                                favoriteBirdNames: _favoriteBirdNames,
                                onCardTap: () =>
                                    _openAreaPredictionMap(data.areaCard!),
                                onBirdTap: _openBirdInfo,
                                onToggleFavorite: (bird) =>
                                    _toggleAreaFavorite(bird, data.areaCard!),
                              ),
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
                            watchlistBirds:
                                data?.watchlistUpcomingBirds ?? const [],
                            recommendedBirds:
                                data?.recommendedBirds ?? upcoming,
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        itemCount: upcoming.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (_, index) {
                          if (index == 0) {
                            return SizedBox(
                              width: 170,
                              child: PredictionActionCard(
                                icon: Icons.alt_route_rounded,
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
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        itemCount: spots.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (_, index) {
                          if (index == 0) {
                            return SizedBox(
                              width: 170,
                              child: PredictionActionCard(
                                icon: Icons.location_on_rounded,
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
                        onPageChanged: (page) =>
                            setState(() => _currentNewsPage = page),
                        itemBuilder: (_, index) {
                          final item = newsList[index];
                          return NewsCard(
                            item: item,
                            onTap: () {
                              if (item.link.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'No article link available right now.',
                                    ),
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
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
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
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: AnimatedOpacity(
                  opacity: _isUpdatingArea ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  child: AnimatedScale(
                    scale: _isUpdatingArea ? 1.0 : 0.94,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (isDark
                                        ? const Color(0xFF1E1E22)
                                        : Colors.white)
                                    .withValues(alpha: 0.86),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: 0.14),
                              width: 0.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.14),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: AppTheme.systemTeal,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _loadingStatusMessage,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
