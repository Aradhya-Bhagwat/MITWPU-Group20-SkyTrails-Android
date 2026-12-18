import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/bird_network_image.dart';
import '../../watchlist/screens/unobserved_detail_screen.dart';
import '../../watchlist/services/watchlist_repository.dart';
import '../models/home_models.dart';
import '../services/dynamic_migration_path_builder.dart';
import '../services/home_repository.dart';
import '../services/route_interpolation_helper.dart';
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

class _BirdMigrationMapScreenState extends State<BirdMigrationMapScreen>
    with TickerProviderStateMixin {
  static const Color _startMarkerColor = Color(0xFF14B885); // Emerald
  static const Color _endMarkerColor = Color(0xFFF55C47); // Coral
  static const Duration _flightDuration = Duration(milliseconds: 7500);

  // Subtle muted map tile color filters to keep POIs/roads unobtrusive.
  static const List<double> _lightMutedMatrix = <double>[
    0.72, 0.20, 0.08, 0, 22,
    0.16, 0.76, 0.08, 0, 22,
    0.16, 0.20, 0.64, 0, 24,
    0, 0, 0, 1, 0,
  ];
  static const List<double> _darkMutedMatrix = <double>[
    -0.55, -0.20, -0.10, 0, 225,
    -0.15, -0.60, -0.10, 0, 225,
    -0.15, -0.20, -0.50, 0, 232,
    0, 0, 0, 1, 0,
  ];

  final MapController _mapController = MapController();
  late final PageController _pageController;
  late final AnimationController _flightController;
  late final AnimationController _pulseController;

  Map<String, List<MigrationTrajectoryPoint>> _mlTrajectories = {};
  final Map<int, List<MigrationTrajectoryPoint>> _sightingsCache = {};
  final Map<int, String> _resolvedSpeciesCodes = {};
  final Map<int, ({String start, String end})> _routeLocationNamesCache = {};

  List<Polygon> _rangePolygons = const [];
  List<int> _currentWeeks = const [];
  int _selectedWeekIndex = 0;
  int? _activeRangeWeek;
  bool _loadingRange = false;
  bool _loadingPath = false;
  int _selectedIndex = 0;
  bool _cardExpanded = true;
  bool _hasCompletedFlightAnimation = false;
  int _activeLoadToken = 0;
  ({String title, String subtitle})? _selectedEndpointCallout;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _flightController = AnimationController(
      vsync: this,
      duration: _flightDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _hasCompletedFlightAnimation = true);
        }
      });
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    _initData();
  }

  @override
  void dispose() {
    _flightController.dispose();
    _pulseController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  BirdDateInput? get _currentBird =>
      widget.birds.isNotEmpty && _selectedIndex < widget.birds.length
          ? widget.birds[_selectedIndex]
          : null;

  int get _activeWeek {
    if (_currentWeeks.isEmpty) {
      return HomeRepository.instance.weekOfYearFor(
        _currentBird?.startDate ?? DateTime.now(),
      );
    }
    return _currentWeeks[_selectedWeekIndex.clamp(0, _currentWeeks.length - 1)];
  }

  Future<void> _initData() async {
    final map = await HomeRepository.instance.loadMLTrajectories();
    if (!mounted) return;
    setState(() => _mlTrajectories = map);
    await _loadCurrentBird();
  }

  List<MigrationTrajectoryPoint> _sightingsForIndex(int index) {
    final cached = _sightingsCache[index];
    if (cached != null && cached.isNotEmpty) return cached;
    if (index < 0 || index >= widget.birds.length) return const [];
    final bird = widget.birds[index];
    final ml = _mlTrajectories[bird.commonName.toLowerCase()];
    if (ml != null && ml.isNotEmpty) return ml;
    return const [];
  }

  String? _cachedSpeciesCodeFor(int index) {
    final cached = _resolvedSpeciesCodes[index];
    if (cached != null && cached.isNotEmpty) return cached;
    if (index < 0 || index >= widget.birds.length) return null;
    final direct = widget.birds[index].ebirdSpeciesCode;
    if (direct != null && direct.trim().isNotEmpty) {
      _resolvedSpeciesCodes[index] = direct.trim();
      return direct.trim();
    }
    return null;
  }

  Future<void> _loadCurrentBird() async {
    final bird = _currentBird;
    if (bird == null) return;

    final speciesIndex = _selectedIndex;
    final token = ++_activeLoadToken;

    _flightController.stop();
    _flightController.reset();

    final weeks = HomeRepository.instance.weekNumbersForRange(
      bird.startDate,
      bird.endDate,
    );
    final safeWeeks = weeks.isNotEmpty
        ? weeks
        : [HomeRepository.instance.weekOfYearFor(bird.startDate)];

    final localSightings = _sightingsForIndex(speciesIndex);
    if (localSightings.isNotEmpty) {
      _sightingsCache[speciesIndex] = localSightings;
    }

    setState(() {
      _currentWeeks = safeWeeks;
      _selectedWeekIndex = 0;
      _rangePolygons = const [];
      _activeRangeWeek = null;
      _hasCompletedFlightAnimation = false;
      _selectedEndpointCallout = null;
      _loadingPath =
          !DynamicMigrationPathBuilder.hasDistinctRoute(localSightings);
    });

    if (localSightings.isNotEmpty) {
      _resolveRouteLocationNames(speciesIndex, localSightings, token);
      _fitMapForCurrentBird();
      if (localSightings.length >= 2) {
        _startSinglePassFlightAnimation();
      }
    }

    // Resolve local code first (synchronously if attached, or via local catalog/Supabase).
    var initialCode = _cachedSpeciesCodeFor(speciesIndex);
    if (initialCode == null) {
      initialCode = await HomeRepository.instance.resolveSpeciesCode(
        commonName: bird.commonName,
        birdId: bird.birdId,
        existingCode: bird.ebirdSpeciesCode,
      );
      if (!mounted ||
          token != _activeLoadToken ||
          _selectedIndex != speciesIndex) {
        return;
      }
      if (initialCode != null && initialCode.isNotEmpty) {
        _resolvedSpeciesCodes[speciesIndex] = initialCode;
      }
    }

    if (initialCode != null && initialCode.isNotEmpty) {
      await _fetchAndAddBirdRange(
        speciesCode: initialCode,
        weekNumber: safeWeeks.first,
        speciesIndex: speciesIndex,
        token: token,
      );
    }

    if (!mounted ||
        token != _activeLoadToken ||
        _selectedIndex != speciesIndex) {
      return;
    }

    // Dynamic multi-tier trajectory resolution when local static sightings are absent or < 2 waypoints.
    if (!DynamicMigrationPathBuilder.hasDistinctRoute(localSightings) ||
        initialCode == null) {
      final resolved = await HomeRepository.instance.getDynamicSpeciesPath(
        input: bird,
        weekNumbers: safeWeeks,
        userLat: LocationService.instance.resolvedLat,
        userLon: LocationService.instance.resolvedLon,
      );
      if (!mounted ||
          token != _activeLoadToken ||
          _selectedIndex != speciesIndex) {
        return;
      }

      if (resolved.speciesCode != null && resolved.speciesCode!.isNotEmpty) {
        _resolvedSpeciesCodes[speciesIndex] = resolved.speciesCode!;
      }
      if (resolved.sightings.isNotEmpty) {
        _sightingsCache[speciesIndex] = resolved.sightings;
      }

      setState(() => _loadingPath = false);

      if (resolved.sightings.isNotEmpty) {
        _resolveRouteLocationNames(speciesIndex, resolved.sightings, token);
        _fitMapForCurrentBird();
        if (resolved.sightings.length >= 2 && !_hasCompletedFlightAnimation) {
          _startSinglePassFlightAnimation();
        }
      }

      if (initialCode == null &&
          resolved.speciesCode != null &&
          resolved.speciesCode!.isNotEmpty) {
        await _fetchAndAddBirdRange(
          speciesCode: resolved.speciesCode!,
          weekNumber: _activeWeek,
          speciesIndex: speciesIndex,
          token: token,
        );
      }
    } else {
      if (mounted) setState(() => _loadingPath = false);
    }
  }

  void _startSinglePassFlightAnimation() {
    if (_hasCompletedFlightAnimation) return;
    _flightController.forward(from: 0.0);
  }

  Future<void> _fetchAndAddBirdRange({
    required String speciesCode,
    required int weekNumber,
    required int speciesIndex,
    required int token,
  }) async {
    if (speciesCode.isEmpty || weekNumber <= 0) return;
    if (mounted) setState(() => _loadingRange = true);

    final raw = await SkyTrailsApiService.instance.fetchSpeciesRange(
      ebirdSpeciesCode: speciesCode,
      weekNumber: weekNumber,
    );
    if (!mounted ||
        token != _activeLoadToken ||
        _selectedIndex != speciesIndex) {
      return;
    }

    final polys = parseGeoJsonToPolygons(
      raw,
      fillColor: AppTheme.systemTeal.withValues(alpha: 0.14),
      borderColor: AppTheme.systemTeal.withValues(alpha: 0.45),
      borderStrokeWidth: 1.2,
    );

    setState(() {
      _rangePolygons = polys;
      _activeRangeWeek = polys.isNotEmpty ? weekNumber : null;
      _loadingRange = false;
    });
    _fitMapForCurrentBird();
  }

  Future<void> _resolveRouteLocationNames(
    int speciesIndex,
    List<MigrationTrajectoryPoint> sightings,
    int token,
  ) async {
    if (_routeLocationNamesCache.containsKey(speciesIndex) ||
        sightings.isEmpty) {
      return;
    }
    final first = sightings.first;
    final last = sightings.last;

    Future<String> formatName(MigrationTrajectoryPoint pt) async {
      final geocoded =
          await LocationService.instance.reverseGeocodeCity(pt.lat, pt.lon);
      if (geocoded != null && geocoded.trim().isNotEmpty) {
        return geocoded.trim();
      }
      return '${pt.lat.toStringAsFixed(2)}, ${pt.lon.toStringAsFixed(2)}';
    }

    final startName = await formatName(first);
    final samePoint = (first.lat - last.lat).abs() < 0.001 &&
        (first.lon - last.lon).abs() < 0.001;
    final endName = samePoint ? startName : await formatName(last);

    if (!mounted || token != _activeLoadToken) return;
    setState(() {
      _routeLocationNamesCache[speciesIndex] = (start: startName, end: endName);
    });
  }

  void _fitMapForCurrentBird() {
    final allLatLngs = <LatLng>[];
    for (final pt in _sightingsForIndex(_selectedIndex)) {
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
            padding: const EdgeInsets.fromLTRB(40, 110, 40, 240),
          ),
        );
        return;
      }
    } else if (allLatLngs.length == 1) {
      _mapController.move(allLatLngs.first, 6.5);
      return;
    }

    _mapController.move(
      LatLng(LocationService.instance.lat, LocationService.instance.lon),
      5.5,
    );
  }

  Future<void> _onSelectSpecies(int idx) async {
    if (idx == _selectedIndex || idx < 0 || idx >= widget.birds.length) return;
    setState(() => _selectedIndex = idx);
    await _loadCurrentBird();
  }

  Future<void> _onWeekSliderChanged(int index) async {
    if (index < 0 || index >= _currentWeeks.length) return;
    setState(() => _selectedWeekIndex = index);
    final week = _currentWeeks[index];
    final speciesIndex = _selectedIndex;
    final token = _activeLoadToken;

    var code = _cachedSpeciesCodeFor(speciesIndex);
    if (code == null && _currentBird != null) {
      code = await HomeRepository.instance.resolveSpeciesCode(
        commonName: _currentBird!.commonName,
        birdId: _currentBird!.birdId,
        existingCode: _currentBird!.ebirdSpeciesCode,
      );
      if (code != null && code.isNotEmpty) {
        _resolvedSpeciesCodes[speciesIndex] = code;
      }
    }
    if (code != null && code.isNotEmpty) {
      await _fetchAndAddBirdRange(
        speciesCode: code,
        weekNumber: week,
        speciesIndex: speciesIndex,
        token: token,
      );
    }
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

  void _openBirdInfo(BirdDateInput bird, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BirdInformationScreen(
          birdName: bird.commonName,
          speciesCode: bird.ebirdSpeciesCode ?? _cachedSpeciesCodeFor(index),
          imageName: bird.imageName,
        ),
      ),
    );
  }

  List<({LatLng position, double angleRadians})> _computeRouteChevrons(
    List<LatLng> route,
  ) {
    if (route.length < 2) return const [];
    final chevrons = <({LatLng position, double angleRadians})>[];
    for (var i = 0; i < route.length - 1; i++) {
      final a = route[i];
      final b = route[i + 1];
      final dLat = b.latitude - a.latitude;
      final dLon = b.longitude - a.longitude;
      final distDeg = math.sqrt(dLat * dLat + dLon * dLon);
      if (distDeg < 0.05) continue;
      // Screen-space angle: +x is east (+dLon), +y is south (-dLat).
      final angle = math.atan2(-dLat, dLon);
      final steps = distDeg > 4.0 ? 2 : 1;
      for (var s = 1; s <= steps; s++) {
        final f = s / (steps + 1);
        chevrons.add((
          position: LatLng(a.latitude + dLat * f, a.longitude + dLon * f),
          angleRadians: angle,
        ));
      }
    }
    return chevrons;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bird = _currentBird;
    final sightings = _sightingsForIndex(_selectedIndex);
    final latLngs = sightings.map((p) => LatLng(p.lat, p.lon)).toList();
    final hasRoute = latLngs.length >= 2;
    final hasRange = _rangePolygons.isNotEmpty;
    final chevrons = _computeRouteChevrons(latLngs);
    final routeNames = _routeLocationNamesCache[_selectedIndex];
    final showSlider = widget.isPredictFlow && _currentWeeks.length > 1;

    return Scaffold(
      appBar: AppBar(
        title: Text(bird?.commonName ?? 'Migration Routes'),
        actions: [
          IconButton(
            tooltip: 'Add to Watchlist',
            onPressed: _addToWatchlist,
            icon: const Icon(Icons.playlist_add_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: _flightController,
            builder: (context, _) {
              final easedProgress = hasRoute
                  ? RouteInterpolationHelper.easeInOutCubic(
                      _flightController.value,
                    )
                  : 0.0;
              final flightSample = hasRoute
                  ? RouteInterpolationHelper.sample(latLngs, easedProgress)
                  : null;

              return FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: LatLng(
                    LocationService.instance.lat,
                    LocationService.instance.lon,
                  ),
                  initialZoom: 5.0,
                  onTap: (_, _) {
                    if (_selectedEndpointCallout != null) {
                      setState(() => _selectedEndpointCallout = null);
                    }
                  },
                ),
                children: [
                  ColorFiltered(
                    colorFilter: ColorFilter.matrix(
                      isDark ? _darkMutedMatrix : _lightMutedMatrix,
                    ),
                    child: TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.Group20.SkyTrails',
                    ),
                  ),
                  // 1. Subtle habitat range polygons underneath route polylines
                  if (hasRange) PolygonLayer(polygons: _rangePolygons),
                  // 2. Base predicted route (white halo + blue/teal stroke) + progress trail
                  if (hasRoute)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: latLngs,
                          color: Colors.white.withValues(alpha: 0.72),
                          strokeWidth: 7.0,
                        ),
                        Polyline(
                          points: latLngs,
                          color: AppTheme.systemBlue.withValues(alpha: 0.62),
                          strokeWidth: 3.5,
                        ),
                        if (flightSample != null &&
                            flightSample.trailCoordinates.length >= 2) ...[
                          Polyline(
                            points: flightSample.trailCoordinates,
                            color: AppTheme.systemTeal.withValues(alpha: 0.28),
                            strokeWidth: 9.0,
                          ),
                          Polyline(
                            points: flightSample.trailCoordinates,
                            color: AppTheme.systemTeal,
                            strokeWidth: 4.5,
                          ),
                        ],
                      ],
                    ),
                  // 3. Directional chevrons, custom S/E rings, and animated bird beacon
                  if (latLngs.isNotEmpty)
                    MarkerLayer(
                      markers: [
                        for (final c in chevrons)
                          Marker(
                            point: c.position,
                            width: 18,
                            height: 18,
                            child: Transform.rotate(
                              angle: c.angleRadians,
                              child: CustomPaint(
                                painter: _ChevronPainter(
                                  color: Colors.white.withValues(alpha: 0.95),
                                ),
                              ),
                            ),
                          ),
                        Marker(
                          point: latLngs.first,
                          width: 28,
                          height: 28,
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _selectedEndpointCallout = (
                                title: 'Origin',
                                subtitle: routeNames?.start ??
                                    '${latLngs.first.latitude.toStringAsFixed(2)}, ${latLngs.first.longitude.toStringAsFixed(2)}',
                              );
                            }),
                            child: const _RouteEndpointBadge(
                              label: 'S',
                              color: _startMarkerColor,
                            ),
                          ),
                        ),
                        if (hasRoute)
                          Marker(
                            point: latLngs.last,
                            width: 28,
                            height: 28,
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _selectedEndpointCallout = (
                                  title: 'Destination',
                                  subtitle: routeNames?.end ??
                                      '${latLngs.last.latitude.toStringAsFixed(2)}, ${latLngs.last.longitude.toStringAsFixed(2)}',
                                );
                              }),
                              child: const _RouteEndpointBadge(
                                label: 'E',
                                color: _endMarkerColor,
                              ),
                            ),
                          ),
                        if (flightSample != null)
                          Marker(
                            point: flightSample.coordinate,
                            width: 46,
                            height: 46,
                            child: _MovingBirdBeacon(
                              pulseAnimation: _pulseController,
                              headingRadians: flightSample.headingRadians,
                            ),
                          ),
                      ],
                    ),
                ],
              );
            },
          ),

          // Top frosted Map Legend pill + optional loading/callout pills
          Positioned(
            top: 10,
            left: 16,
            right: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasRoute || hasRange)
                  _MapLegendPill(
                    isDark: isDark,
                    hasRoute: hasRoute,
                    hasRange: hasRange,
                    activeRangeWeek: _activeRangeWeek,
                  ),
                if (_loadingRange || _loadingPath)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _StatusChip(
                      isDark: isDark,
                      label: _loadingPath
                          ? 'Computing migration route...'
                          : 'Loading seasonal range...',
                    ),
                  ),
                if (_selectedEndpointCallout != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _EndpointCalloutChip(
                      isDark: isDark,
                      title: _selectedEndpointCallout!.title,
                      subtitle: _selectedEndpointCallout!.subtitle,
                      onClose: () =>
                          setState(() => _selectedEndpointCallout = null),
                    ),
                  ),
              ],
            ),
          ),

          // Collapsible Floating Species Card / Pill at Bottom (NO play/pause button)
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
                    GestureDetector(
                      onTap: () =>
                          setState(() => _cardExpanded = !_cardExpanded),
                      child: _FrostedSurface(
                        isDark: isDark,
                        borderRadius: 20,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.alt_route_rounded,
                              size: 16,
                              color: AppTheme.systemTeal,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${widget.birds.length} Species',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              _cardExpanded
                                  ? Icons.keyboard_arrow_down_rounded
                                  : Icons.keyboard_arrow_up_rounded,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_cardExpanded) ...[
                      const SizedBox(height: 10),
                      _FrostedSurface(
                        isDark: isDark,
                        borderRadius: 24,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              height: 112,
                              child: PageView.builder(
                                controller: _pageController,
                                itemCount: widget.birds.length,
                                onPageChanged: _onSelectSpecies,
                                itemBuilder: (context, index) {
                                  final b = widget.birds[index];
                                  final names = _routeLocationNamesCache[index];
                                  final pts = _sightingsForIndex(index);
                                  return AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 240),
                                    child: _SpeciesInfoCardContent(
                                      key: ValueKey(
                                        '${b.birdId}_${b.commonName}_${names?.start}_${names?.end}',
                                      ),
                                      bird: b,
                                      routeNames: names,
                                      pointCount: pts.length,
                                      onInfoTap: () => _openBirdInfo(b, index),
                                    ),
                                  );
                                },
                              ),
                            ),
                            if (showSlider)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  8,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.systemTeal
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        'Week $_activeWeek',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.systemTeal,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                    SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 3.5,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 7,
                                        ),
                                        overlayShape:
                                            const RoundSliderOverlayShape(
                                          overlayRadius: 14,
                                        ),
                                      ),
                                      child: Slider(
                                        value: _selectedWeekIndex
                                            .clamp(0, _currentWeeks.length - 1)
                                            .toDouble(),
                                        min: 0,
                                        max: (_currentWeeks.length - 1)
                                            .toDouble(),
                                        divisions: _currentWeeks.length - 1,
                                        activeColor: AppTheme.systemTeal,
                                        onChanged: (v) => setState(
                                          () => _selectedWeekIndex = v.round(),
                                        ),
                                        onChangeEnd: (v) =>
                                            _onWeekSliderChanged(v.round()),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (widget.birds.length > 1)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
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
                                            : Colors.grey
                                                .withValues(alpha: 0.4),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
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

class _FrostedSurface extends StatelessWidget {
  final bool isDark;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final Widget child;

  const _FrostedSurface({
    required this.isDark,
    required this.borderRadius,
    this.padding,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = Colors.white.withValues(alpha: isDark ? 0.14 : 0.55);
    final fillColor = (isDark ? const Color(0xFF1C1C1E) : Colors.white)
        .withValues(alpha: isDark ? 0.84 : 0.88);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: borderColor, width: 0.85),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _MapLegendPill extends StatelessWidget {
  final bool isDark;
  final bool hasRoute;
  final bool hasRange;
  final int? activeRangeWeek;

  const _MapLegendPill({
    required this.isDark,
    required this.hasRoute,
    required this.hasRange,
    this.activeRangeWeek,
  });

  @override
  Widget build(BuildContext context) {
    final rangeText = (activeRangeWeek != null && activeRangeWeek! > 0)
        ? 'Highlighted Area: Expected seasonal habitat range (Week $activeRangeWeek)'
        : 'Highlighted Area: Expected seasonal habitat range';

    return _FrostedSurface(
      isDark: isDark,
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasRoute)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 16,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.systemTeal,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                const Flexible(
                  child: Text(
                    'Path: Predicted migration route (S → E)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          if (hasRoute && hasRange) const SizedBox(height: 6),
          if (hasRange)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppTheme.systemTeal.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: AppTheme.systemTeal.withValues(alpha: 0.85),
                      width: 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    rangeText,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final bool isDark;
  final String label;

  const _StatusChip({required this.isDark, required this.label});

  @override
  Widget build(BuildContext context) {
    return _FrostedSurface(
      isDark: isDark,
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.systemTeal,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _EndpointCalloutChip extends StatelessWidget {
  final bool isDark;
  final String title;
  final String subtitle;
  final VoidCallback onClose;

  const _EndpointCalloutChip({
    required this.isDark,
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return _FrostedSurface(
      isDark: isDark,
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$title: ',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppTheme.systemTeal,
            ),
          ),
          Flexible(
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onClose,
            child: const Icon(Icons.close_rounded, size: 15),
          ),
        ],
      ),
    );
  }
}

class _SpeciesInfoCardContent extends StatelessWidget {
  final BirdDateInput bird;
  final ({String start, String end})? routeNames;
  final int pointCount;
  final VoidCallback onInfoTap;

  const _SpeciesInfoCardContent({
    super.key,
    required this.bird,
    required this.routeNames,
    required this.pointCount,
    required this.onInfoTap,
  });

  @override
  Widget build(BuildContext context) {
    final secondaryColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.14),
                width: 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: BirdNetworkImage(
              imageKeys: [
                bird.imageName,
                bird.commonName,
                bird.ebirdSpeciesCode,
              ],
              fit: BoxFit.cover,
              fallback: Container(
                color: AppTheme.systemTeal.withValues(alpha: 0.14),
                child: const Icon(
                  Icons.flutter_dash,
                  color: AppTheme.systemTeal,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bird.commonName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  HomeRepository.instance.formatDateRange(
                    bird.startDate,
                    bird.endDate,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: secondaryColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                if (routeNames != null)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: routeNames!.start,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const TextSpan(
                          text: '  →  ',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.systemTeal,
                          ),
                        ),
                        TextSpan(
                          text: routeNames!.end,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  )
                else
                  Text(
                    pointCount >= 2
                        ? 'Resolving route stops...'
                        : 'Regional Distribution',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: secondaryColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: onInfoTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppTheme.systemTeal.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: AppTheme.systemTeal,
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
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _MovingBirdBeacon extends StatelessWidget {
  final Animation<double> pulseAnimation;
  final double headingRadians;

  const _MovingBirdBeacon({
    required this.pulseAnimation,
    required this.headingRadians,
  });

  @override
  Widget build(BuildContext context) {
    // Keep bird upright even when flying westward (cos < 0).
    final flipY = math.cos(headingRadians) < 0 ? -1.0 : 1.0;

    return Stack(
      alignment: Alignment.center,
      children: [
        AnimatedBuilder(
          animation: pulseAnimation,
          builder: (_, _) {
            final t = Curves.easeOut.transform(pulseAnimation.value);
            final scale = 0.85 + (0.8 * t);
            final opacity = (1.0 - t) * 0.65;
            return Transform.scale(
              scale: scale,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.systemTeal.withValues(alpha: opacity),
                ),
              ),
            );
          },
        ),
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppTheme.systemTeal,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.26),
                blurRadius: 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Transform.rotate(
            angle: headingRadians,
            child: Transform.scale(
              scaleY: flipY,
              child: const SizedBox(
                width: 18,
                height: 18,
                child: CustomPaint(painter: _FlightBirdGlyphPainter()),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Sleek side-profile soaring bird glyph pointing east (0 radians).
class _FlightBirdGlyphPainter extends CustomPainter {
  const _FlightBirdGlyphPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;
    final path = Path()
      // Tail
      ..moveTo(w * 0.08, h * 0.56)
      ..lineTo(w * 0.28, h * 0.48)
      // Upper swept wing
      ..quadraticBezierTo(w * 0.34, h * 0.14, w * 0.60, h * 0.18)
      ..quadraticBezierTo(w * 0.52, h * 0.38, w * 0.62, h * 0.44)
      // Head & beak pointing right (+x)
      ..quadraticBezierTo(w * 0.78, h * 0.38, w * 0.94, h * 0.48)
      ..lineTo(w * 0.78, h * 0.56)
      // Belly back to tail
      ..quadraticBezierTo(w * 0.52, h * 0.76, w * 0.22, h * 0.66)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ChevronPainter extends CustomPainter {
  final Color color;

  const _ChevronPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.30, h * 0.22)
      ..lineTo(w * 0.72, h * 0.50)
      ..lineTo(w * 0.30, h * 0.78);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ChevronPainter oldDelegate) =>
      oldDelegate.color != color;
}
