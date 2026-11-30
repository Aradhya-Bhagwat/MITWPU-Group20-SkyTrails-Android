import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/bird_network_image.dart';
import '../../watchlist/screens/unobserved_detail_screen.dart';
import '../../watchlist/services/watchlist_repository.dart';
import '../models/home_models.dart';
import '../services/home_repository.dart';
import '../services/skytrails_api_service.dart';
import '../widgets/geojson_range_helper.dart';
import 'bird_information_screen.dart';

/// Migration Trajectory & Species Range Map screen matching iOS `BirdspredViewController.swift`.
class BirdMigrationMapScreen extends StatefulWidget {
  final List<BirdDateInput> birds;
  final bool isPredictFlow;

  const BirdMigrationMapScreen({
    super.key,
    required this.birds,
    this.isPredictFlow = false,
  });

  @override
  State<BirdMigrationMapScreen> createState() => _BirdMigrationMapScreenState();
}

class _BirdMigrationMapScreenState extends State<BirdMigrationMapScreen> {
  final MapController _mapController = MapController();
  late final PageController _pageController;

  Map<String, List<MigrationTrajectoryPoint>> _trajectories = {};
  List<Polygon> _rangePolygons = const [];
  bool _loadingRange = false;
  int _selectedIndex = 0;
  bool _cardExpanded = true;
  late int _sliderWeek;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _sliderWeek = HomeRepository.instance.weekOfYearFor(
      widget.birds.isNotEmpty ? widget.birds.first.startDate : DateTime.now(),
    );
    _initData();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  BirdDateInput? get _currentBird =>
      widget.birds.isNotEmpty ? widget.birds[_selectedIndex] : null;

  Future<void> _initData() async {
    final map = await HomeRepository.instance.loadMLTrajectories();
    if (!mounted) return;
    setState(() => _trajectories = map);
    await _loadCurrentBirdMapOverlay();
  }

  List<MigrationTrajectoryPoint> _pointsForBird(BirdDateInput bird) {
    final pts = _trajectories[bird.commonName.toLowerCase()];
    if (pts != null && pts.isNotEmpty) return pts;
    return const [];
  }

  Future<void> _loadCurrentBirdMapOverlay() async {
    final bird = _currentBird;
    if (bird == null) return;

    final startWeek = HomeRepository.instance.weekOfYearFor(bird.startDate);
    if (!widget.isPredictFlow) {
      _sliderWeek = startWeek;
    }

    var code = bird.ebirdSpeciesCode;
    if (code == null || code.isEmpty) {
      final info = await HomeRepository.instance.getBirdReferenceInfo(
        commonName: bird.commonName,
      );
      code = info.ebirdSpeciesCode;
    }

    List<Polygon> polys = const [];
    if (code != null && code.isNotEmpty) {
      if (mounted) setState(() => _loadingRange = true);
      final raw = await SkyTrailsApiService.instance.fetchSpeciesRange(
        ebirdSpeciesCode: code,
        weekNumber: _sliderWeek,
      );
      polys = parseGeoJsonToPolygons(raw);
    }

    if (!mounted) return;
    setState(() {
      _rangePolygons = polys;
      _loadingRange = false;
    });
    _fitMapForCurrentBird();
  }

  void _fitMapForCurrentBird() {
    final bird = _currentBird;
    if (bird == null) return;

    final allLatLngs = <LatLng>[];
    for (final pt in _pointsForBird(bird)) {
      allLatLngs.add(LatLng(pt.lat, pt.lon));
    }
    for (final poly in _rangePolygons) {
      allLatLngs.addAll(poly.points);
    }

    if (allLatLngs.length >= 2) {
      final bounds = boundsForLatLngs(allLatLngs);
      if (bounds != null) {
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: bounds,
            padding: const EdgeInsets.fromLTRB(32, 100, 32, 220),
          ),
        );
        return;
      }
    }

    _mapController.move(
      LatLng(LocationService.instance.lat, LocationService.instance.lon),
      5.5,
    );
  }

  Future<void> _onSelectSpecies(int idx) async {
    if (idx == _selectedIndex || idx < 0 || idx >= widget.birds.length) return;
    setState(() {
      _selectedIndex = idx;
      _rangePolygons = const [];
      _sliderWeek = HomeRepository.instance.weekOfYearFor(
        widget.birds[idx].startDate,
      );
    });
    await _loadCurrentBirdMapOverlay();
  }

  Future<void> _addToWatchlist() async {
    final bird = _currentBird;
    if (bird == null) return;
    final model = await WatchlistRepository.instance.findOrCreateBirdByName(
      bird.commonName,
    );
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UnobservedDetailScreen(
          bird: model,
          shouldUseRuleMatching: true,
        ),
      ),
    );
  }

  void _openBirdInfo(BirdDateInput bird) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BirdInformationScreen(
          birdName: bird.commonName,
          speciesCode: bird.ebirdSpeciesCode,
          imageName: bird.imageName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bird = _currentBird;
    final points = bird != null ? _pointsForBird(bird) : const <MigrationTrajectoryPoint>[];
    final latLngs = points.map((p) => LatLng(p.lat, p.lon)).toList();

    final startWeek = bird != null
        ? HomeRepository.instance.weekOfYearFor(bird.startDate)
        : 1;
    final endWeek = bird != null
        ? HomeRepository.instance.weekOfYearFor(bird.endDate)
        : 52;
    final minWeek = startWeek <= endWeek ? startWeek : 1;
    final maxWeek = startWeek < endWeek ? endWeek : 52;

    // Interpolate active marker along trajectory for current week if available
    MigrationTrajectoryPoint? activeWeekPoint;
    if (points.isNotEmpty) {
      activeWeekPoint = points.reduce((a, b) =>
          (a.week - _sliderWeek).abs() <= (b.week - _sliderWeek).abs() ? a : b);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(bird?.commonName ?? 'Migration Routes'),
        actions: [
          TextButton.icon(
            onPressed: _addToWatchlist,
            icon: const Icon(Icons.bookmark_add_outlined, size: 18),
            label: const Text('Watchlist'),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: LatLng(
                LocationService.instance.lat,
                LocationService.instance.lon,
              ),
              initialZoom: 5.0,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.Group20.SkyTrails',
              ),
              if (_rangePolygons.isNotEmpty) PolygonLayer(polygons: _rangePolygons),
              if (latLngs.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: latLngs,
                      color: AppTheme.systemBlue,
                      strokeWidth: 4.0,
                    ),
                  ],
                ),
              if (latLngs.isNotEmpty)
                MarkerLayer(
                  markers: [
                    // Start 'S' marker
                    Marker(
                      point: latLngs.first,
                      width: 28,
                      height: 28,
                      child: _RouteEndpointBadge(
                        label: 'S',
                        color: AppTheme.systemGreen,
                      ),
                    ),
                    // Intermediate waypoint dots
                    for (final p in latLngs.skip(1).take(
                        latLngs.length > 2 ? latLngs.length - 2 : 0))
                      Marker(
                        point: p,
                        width: 10,
                        height: 10,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppTheme.systemBlue,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    // End 'E' marker
                    if (latLngs.length >= 2)
                      Marker(
                        point: latLngs.last,
                        width: 28,
                        height: 28,
                        child: _RouteEndpointBadge(
                          label: 'E',
                          color: AppTheme.systemPink,
                        ),
                      ),
                    // Active week pulse
                    if (widget.isPredictFlow && activeWeekPoint != null)
                      Marker(
                        point: LatLng(activeWeekPoint.lat, activeWeekPoint.lon),
                        width: 22,
                        height: 22,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.systemTeal,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),

          // Loading range pill
          if (_loadingRange)
            Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Loading seasonal range...',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Week Timeline Slider (when in Predict Flow or always useful above card)
          if (widget.isPredictFlow && maxWeek > minWeek)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: (isDark ? Colors.black : Colors.white)
                          .withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Timeline Week $_sliderWeek',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Week $minWeek – $maxWeek',
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: _sliderWeek.clamp(minWeek, maxWeek).toDouble(),
                          min: minWeek.toDouble(),
                          max: maxWeek.toDouble(),
                          divisions: maxWeek - minWeek,
                          activeColor: AppTheme.systemTeal,
                          onChanged: (v) =>
                              setState(() => _sliderWeek = v.round()),
                          onChangeEnd: (_) => _loadCurrentBirdMapOverlay(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Collapsible Floating Species Card / Pill at Bottom
          if (widget.birds.isNotEmpty)
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Floating Header Pill
                    GestureDetector(
                      onTap: () => setState(() => _cardExpanded = !_cardExpanded),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: (isDark ? Colors.black : Colors.white)
                                  .withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.flutter_dash,
                                  size: 16,
                                  color: AppTheme.systemTeal,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${widget.birds.length} ${widget.birds.length == 1 ? 'Species' : 'Species'}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  _cardExpanded
                                      ? Icons.keyboard_arrow_down
                                      : Icons.keyboard_arrow_up,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_cardExpanded) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                          child: Container(
                            height: 118,
                            decoration: BoxDecoration(
                              color: (isDark ? Colors.black : Colors.white)
                                  .withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Column(
                              children: [
                                Expanded(
                                  child: PageView.builder(
                                    controller: _pageController,
                                    itemCount: widget.birds.length,
                                    onPageChanged: _onSelectSpecies,
                                    itemBuilder: (context, index) {
                                      final b = widget.birds[index];
                                      final pts = _pointsForBird(b);
                                      final routeLabel = pts.length >= 2
                                          ? 'Week ${pts.first.week} -> Week ${pts.last.week} Route'
                                          : 'Regional Distribution';
                                      return Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          14,
                                          12,
                                          10,
                                          8,
                                        ),
                                        child: Row(
                                          children: [
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(14),
                                              child: SizedBox(
                                                width: 72,
                                                height: 72,
                                                child: BirdNetworkImage(
                                                  imageKeys: [
                                                    b.imageName,
                                                    b.commonName,
                                                    b.ebirdSpeciesCode,
                                                  ],
                                                  fit: BoxFit.cover,
                                                  fallback: Container(
                                                    color: AppTheme.systemTeal
                                                        .withValues(alpha: 0.14),
                                                    child: const Icon(
                                                      Icons.flutter_dash,
                                                      color: AppTheme.systemTeal,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    b.commonName,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 16,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    HomeRepository.instance
                                                        .formatDateRange(
                                                      b.startDate,
                                                      b.endDate,
                                                    ),
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: AppTheme.systemTeal,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    routeLabel,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurface
                                                          .withValues(alpha: 0.65),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Species Info',
                                              onPressed: () => _openBirdInfo(b),
                                              icon: const Icon(
                                                Icons.info_outline,
                                                color: AppTheme.systemTeal,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                if (widget.birds.length > 1)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: List.generate(
                                        widget.birds.length,
                                        (idx) => Container(
                                          width: idx == _selectedIndex ? 14 : 6,
                                          height: 6,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: idx == _selectedIndex
                                                ? AppTheme.systemTeal
                                                : Colors.grey.withValues(alpha: 0.4),
                                            borderRadius: BorderRadius.circular(3),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RouteEndpointBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _RouteEndpointBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 4,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
