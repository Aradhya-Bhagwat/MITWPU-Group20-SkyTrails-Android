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
import '../widgets/sightability_graph_view.dart';
import 'bird_migration_map_screen.dart';

/// Interactive Hotspot / Multi-Spot Prediction Map + Input/Output Bottom Sheet
/// matching iOS `PredictMapViewController.swift`, `PredictInputViewController.swift`,
/// and `PredictOutputViewController.swift`.
class PredictMapScreen extends StatefulWidget {
  final bool startInInputMode;
  final List<PredictionInputData> initialInputs;
  final List<FinalPredictionResult> initialResults;
  final PopularSpotUI? initialSpot;

  const PredictMapScreen({
    super.key,
    required this.startInInputMode,
    this.initialInputs = const [],
    this.initialResults = const [],
    this.initialSpot,
  });

  @override
  State<PredictMapScreen> createState() => _PredictMapScreenState();
}

class _PredictMapScreenState extends State<PredictMapScreen> {
  final MapController _mapController = MapController();
  final _searchController = TextEditingController();

  late bool _isInputMode;
  late List<PredictionInputData> _inputs;
  late List<FinalPredictionResult> _results;
  int _activeSpotIndex = 0;

  bool _isPredicting = false;
  bool _isUpdatingLive = false;
  String _searchQuery = '';
  SpotSortOption _sortOption = SpotSortOption.findingHigh;
  String? _expandedBirdKey;
  final Map<String, List<int>> _yearlyScoresCache = {};
  List<Polygon> _rangePolygons = const [];

  @override
  void initState() {
    super.initState();
    _isInputMode = widget.startInInputMode;

    if (widget.initialInputs.isNotEmpty) {
      _inputs = List<PredictionInputData>.from(widget.initialInputs);
    } else if (widget.initialSpot != null) {
      final s = widget.initialSpot!;
      _inputs = [
        PredictionInputData(
          locationName: s.title,
          locationDetail: s.location,
          latitude: s.latitude ?? LocationService.instance.lat,
          longitude: s.longitude ?? LocationService.instance.lon,
          areaValueKm: (s.radius ?? 5.0).round().clamp(1, 50),
          startDate: DateTime.now(),
          endDate: DateTime.now().add(const Duration(days: 7)),
          hotspotId: s.hotspotId ?? s.id,
        ),
      ];
    } else {
      _inputs = [
        PredictionInputData(
          locationName: LocationService.instance.locationName,
          locationDetail: 'Current Area',
          latitude: LocationService.instance.lat,
          longitude: LocationService.instance.lon,
          areaValueKm: 5,
          startDate: DateTime.now(),
          endDate: DateTime.now().add(const Duration(days: 7)),
        ),
      ];
    }

    if (widget.initialResults.isNotEmpty) {
      _results = List<FinalPredictionResult>.from(widget.initialResults);
    } else if (widget.initialSpot != null &&
        widget.initialSpot!.preliminarySpecies.isNotEmpty) {
      _results = List<FinalPredictionResult>.from(
        widget.initialSpot!.preliminarySpecies,
      );
    } else {
      _results = [];
    }

    if (!_isInputMode) {
      if (widget.initialSpot != null) {
        _refreshSpotLiveSpecies(widget.initialSpot!);
      } else if (_results.isEmpty) {
        _runPrediction();
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  PredictionInputData get _activeInput =>
      _inputs[_activeSpotIndex.clamp(0, _inputs.length - 1)];

  void _focusMapOnInput(int idx) {
    if (idx < 0 || idx >= _inputs.length) return;
    final item = _inputs[idx];
    if (item.latitude != null && item.longitude != null) {
      _mapController.move(LatLng(item.latitude!, item.longitude!), 11.5);
    }
  }

  Future<void> _refreshSpotLiveSpecies(PopularSpotUI spot) async {
    setState(() => _isUpdatingLive = true);
    final live = await HomeRepository.instance.getSpeciesForHotspot(
      spot: spot,
      matchedInputIndex: _activeSpotIndex,
      startDate: _activeInput.startDate,
      endDate: _activeInput.endDate,
    );
    if (!mounted) return;
    setState(() {
      if (live.isNotEmpty) _results = live;
      _isUpdatingLive = false;
    });
  }

  Future<void> _runPrediction() async {
    setState(() {
      _isPredicting = true;
      _isUpdatingLive = true;
    });
    final res = await HomeRepository.instance.predictBirdsForInputs(_inputs);
    if (!mounted) return;
    setState(() {
      _results = res;
      _isInputMode = false;
      _isPredicting = false;
      _isUpdatingLive = false;
      _expandedBirdKey = null;
      _rangePolygons = const [];
    });
    _focusMapOnInput(_activeSpotIndex);
  }

  Future<void> _pickLocationForInput(int idx) async {
    final queryController = TextEditingController(
      text: _inputs[idx].locationName,
    );
    List<SavedLocation> matches = LocationService.instance.savedAddresses;
    var searching = false;

    final chosen = await showModalBottomSheet<SavedLocation>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return DraggableScrollableSheet(
            initialChildSize: 0.72,
            minChildSize: 0.5,
            maxChildSize: 0.92,
            expand: false,
            builder: (ctx, controller) => Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 14,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              ),
              child: Column(
                children: [
                  const Text(
                    'Search Prediction Location',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: queryController,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'City, wetland, reserve, or address',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: searching
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : null,
                    ),
                    onSubmitted: (q) async {
                      setSheetState(() => searching = true);
                      final res =
                          await LocationService.instance.searchLocations(q);
                      if (ctx.mounted) {
                        setSheetState(() {
                          matches = res;
                          searching = false;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      controller: controller,
                      itemCount: matches.length,
                      itemBuilder: (_, i) {
                        final loc = matches[i];
                        return ListTile(
                          leading: const Icon(
                            Icons.location_on_outlined,
                            color: AppTheme.systemTeal,
                          ),
                          title: Text(loc.name),
                          subtitle: Text(
                            '${loc.lat.toStringAsFixed(3)}, ${loc.lon.toStringAsFixed(3)}',
                          ),
                          onTap: () => Navigator.of(ctx).pop(loc),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    queryController.dispose();

    if (chosen == null || !mounted) return;
    setState(() {
      _inputs[idx] = _inputs[idx].copyWith(
        locationName: chosen.name,
        locationDetail: 'Selected Location',
        latitude: chosen.lat,
        longitude: chosen.lon,
      );
    });
    _focusMapOnInput(idx);
  }

  Future<void> _pickDate(int idx, {required bool isStart}) async {
    final item = _inputs[idx];
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? item.startDate : item.endDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2028),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        final end = item.endDate.isBefore(picked) ? picked : item.endDate;
        _inputs[idx] = item.copyWith(startDate: picked, endDate: end);
      } else {
        final start = picked.isBefore(item.startDate) ? picked : item.startDate;
        _inputs[idx] = item.copyWith(startDate: start, endDate: picked);
      }
    });
  }

  void _addSpotInput() {
    if (_inputs.length >= 5) return;
    final last = _inputs.last;
    setState(() {
      _inputs.add(PredictionInputData(
        locationName: LocationService.instance.locationName,
        locationDetail: 'New Spot ${_inputs.length + 1}',
        latitude: (last.latitude ?? LocationService.instance.lat) + 0.03,
        longitude: (last.longitude ?? LocationService.instance.lon) + 0.03,
        areaValueKm: 5,
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 7)),
      ));
      _activeSpotIndex = _inputs.length - 1;
    });
    _focusMapOnInput(_activeSpotIndex);
  }

  void _removeSpotInput(int idx) {
    if (_inputs.length <= 1) return;
    setState(() {
      _inputs.removeAt(idx);
      _activeSpotIndex = _activeSpotIndex.clamp(0, _inputs.length - 1);
    });
    _focusMapOnInput(_activeSpotIndex);
  }

  Future<void> _toggleExpandBird(FinalPredictionResult item) async {
    final key = '${item.matchedInputIndex}:${item.birdName}';
    if (_expandedBirdKey == key) {
      setState(() {
        _expandedBirdKey = null;
        _rangePolygons = const [];
      });
      return;
    }

    setState(() => _expandedBirdKey = key);

    final lat = item.lat ?? _activeInput.latitude ?? LocationService.instance.lat;
    final lon = item.lon ?? _activeInput.longitude ?? LocationService.instance.lon;
    final code = item.ebirdSpeciesCode ?? '';
    final week = HomeRepository.instance.weekOfYearFor(_activeInput.startDate);

    if (code.isNotEmpty) {
      if (!_yearlyScoresCache.containsKey(key)) {
        final scores = await SkyTrailsApiService.instance.fetchYearlyTrends(
          lat: lat,
          lon: lon,
          speciesCode: code,
        );
        if (mounted) {
          setState(() => _yearlyScoresCache[key] = scores);
        }
      }

      final geo = await SkyTrailsApiService.instance.fetchSpeciesRange(
        ebirdSpeciesCode: code,
        weekNumber: week,
      );
      final polys = parseGeoJsonToPolygons(geo);
      if (mounted) {
        setState(() => _rangePolygons = polys);
      }
    }
  }

  Future<void> _addToWatchlist(FinalPredictionResult item) async {
    final bird = await WatchlistRepository.instance.findOrCreateBirdByName(
      item.birdName,
    );
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UnobservedDetailScreen(
          bird: bird,
          shouldUseRuleMatching: true,
        ),
      ),
    );
  }

  void _openPredictSpecies(FinalPredictionResult item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BirdMigrationMapScreen(
          birds: [
            BirdDateInput(
              birdId: item.ebirdSpeciesCode ?? item.birdName,
              commonName: item.birdName,
              imageName: item.imageName,
              ebirdSpeciesCode: item.ebirdSpeciesCode,
              startDate: _activeInput.startDate,
              endDate: _activeInput.endDate,
            ),
          ],
          isPredictFlow: false,
        ),
      ),
    );
  }

  List<FinalPredictionResult> get _filteredSortedResults {
    final forSpot = _results
        .where((r) => r.matchedInputIndex == _activeSpotIndex)
        .toList();
    final pool = forSpot.isNotEmpty ? forSpot : _results;

    final q = _searchQuery.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<FinalPredictionResult>.from(pool)
        : pool
            .where((r) => r.birdName.toLowerCase().contains(q))
            .toList();

    switch (_sortOption) {
      case SpotSortOption.nameAZ:
        filtered.sort((a, b) => a.birdName.compareTo(b.birdName));
        break;
      case SpotSortOption.nameZA:
        filtered.sort((a, b) => b.birdName.compareTo(a.birdName));
        break;
      case SpotSortOption.findingHigh:
        filtered.sort(
            (a, b) => b.spottingProbability.compareTo(a.spottingProbability));
        break;
      case SpotSortOption.findingLow:
        filtered.sort(
            (a, b) => a.spottingProbability.compareTo(b.spottingProbability));
        break;
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final activeLat = _activeInput.latitude ?? LocationService.instance.lat;
    final activeLon = _activeInput.longitude ?? LocationService.instance.lon;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isInputMode ? 'Find Your Spots' : _activeInput.locationName),
        actions: [
          if (!_isInputMode)
            TextButton(
              onPressed: () => setState(() => _isInputMode = true),
              child: const Text(
                'Redo',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: LatLng(activeLat, activeLon),
              initialZoom: 11.5,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.Group20.SkyTrails',
              ),
              if (_rangePolygons.isNotEmpty) PolygonLayer(polygons: _rangePolygons),
              CircleLayer(
                circles: [
                  for (var i = 0; i < _inputs.length; i++)
                    if (_inputs[i].latitude != null && _inputs[i].longitude != null)
                      CircleMarker(
                        point: LatLng(_inputs[i].latitude!, _inputs[i].longitude!),
                        radius: _inputs[i].areaValueKm * 1000.0,
                        useRadiusInMeter: true,
                        color: (i == _activeSpotIndex
                                ? AppTheme.systemTeal
                                : AppTheme.systemBlue)
                            .withValues(alpha: 0.14),
                        borderColor: i == _activeSpotIndex
                            ? AppTheme.systemTeal
                            : AppTheme.systemBlue.withValues(alpha: 0.6),
                        borderStrokeWidth: i == _activeSpotIndex ? 2.2 : 1.2,
                      ),
                ],
              ),
              MarkerLayer(
                markers: [
                  for (var i = 0; i < _inputs.length; i++)
                    if (_inputs[i].latitude != null && _inputs[i].longitude != null)
                      Marker(
                        point: LatLng(_inputs[i].latitude!, _inputs[i].longitude!),
                        width: 34,
                        height: 34,
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _activeSpotIndex = i);
                            _focusMapOnInput(i);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: i == _activeSpotIndex
                                  ? AppTheme.systemTeal
                                  : Colors.grey.shade700,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                            ),
                            child: const Icon(
                              Icons.pin_drop,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ],
          ),

          // Draggable Bottom Sheet (Input Sheet or Output Sheet)
          DraggableScrollableSheet(
            initialChildSize: _isInputMode ? 0.56 : 0.60,
            minChildSize: 0.25,
            maxChildSize: 0.92,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: sheetBg,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      blurRadius: 16,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Expanded(
                      child: _isInputMode
                          ? _buildInputSheetContent(scrollController, isDark)
                          : _buildOutputSheetContent(scrollController, isDark),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInputSheetContent(
    ScrollController controller,
    bool isDark,
  ) {
    final active = _activeInput;
    final subBg = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);

    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            children: [
        Row(
          children: [
            const Text(
              'Spot Parameters',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            if (_inputs.length < 5)
              TextButton.icon(
                onPressed: _addSpotInput,
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Add Spot'),
              ),
          ],
        ),
        if (_inputs.length > 1) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _inputs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final selected = i == _activeSpotIndex;
                return InputChip(
                  label: Text('Spot ${i + 1}'),
                  selected: selected,
                  onSelected: (_) {
                    setState(() => _activeSpotIndex = i);
                    _focusMapOnInput(i);
                  },
                  onDeleted: _inputs.length > 1 ? () => _removeSpotInput(i) : null,
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 14),
        // Location Selector
        InkWell(
          onTap: () => _pickLocationForInput(_activeSpotIndex),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: subBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.location_on, color: AppTheme.systemTeal),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Location',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        active.locationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.grey),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Date Range
        Row(
          children: [
            Expanded(
              child: _SheetInfoTile(
                label: 'Start Date',
                value: HomeRepository.instance
                    .formatDateRange(active.startDate, active.startDate)
                    .split('–')
                    .first
                    .trim(),
                icon: Icons.calendar_today,
                bgColor: subBg,
                onTap: () => _pickDate(_activeSpotIndex, isStart: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SheetInfoTile(
                label: 'End Date',
                value: HomeRepository.instance
                    .formatDateRange(active.endDate, active.endDate)
                    .split('–')
                    .first
                    .trim(),
                icon: Icons.event,
                bgColor: subBg,
                onTap: () => _pickDate(_activeSpotIndex, isStart: false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Search Radius Slider
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          decoration: BoxDecoration(
            color: subBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Search Area Radius',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${active.areaValueKm} km',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.systemTeal,
                    ),
                  ),
                ],
              ),
              Slider(
                value: active.areaValueKm.toDouble().clamp(1, 50),
                min: 1,
                max: 50,
                divisions: 49,
                activeColor: AppTheme.systemTeal,
                onChanged: (val) {
                  setState(() {
                    _inputs[_activeSpotIndex] =
                        active.copyWith(areaValueKm: val.round());
                  });
                },
              ),
            ],
          ),
        ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.systemTeal,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _isPredicting ? null : _runPrediction,
                child: _isPredicting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Done',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOutputSheetContent(
    ScrollController controller,
    bool isDark,
  ) {
    final items = _filteredSortedResults;
    final dateText = HomeRepository.instance.formatDateRange(
      _activeInput.startDate,
      _activeInput.endDate,
    );

    return ListView.builder(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      itemCount: items.length + 1,
      itemBuilder: (context, idx) {
        if (idx == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Location header + multi-spot chevrons
              Row(
                children: [
                  if (_inputs.length > 1)
                    IconButton(
                      onPressed: _activeSpotIndex > 0
                          ? () {
                              setState(() {
                                _activeSpotIndex--;
                                _expandedBirdKey = null;
                              });
                              _focusMapOnInput(_activeSpotIndex);
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: _inputs.length > 1
                          ? CrossAxisAlignment.center
                          : CrossAxisAlignment.start,
                      children: [
                        Text(
                          _activeInput.locationName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$dateText · ${_activeInput.areaValueKm} km radius · ${items.length} species',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_inputs.length > 1)
                    IconButton(
                      onPressed: _activeSpotIndex < _inputs.length - 1
                          ? () {
                              setState(() {
                                _activeSpotIndex++;
                                _expandedBirdKey = null;
                              });
                              _focusMapOnInput(_activeSpotIndex);
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                ],
              ),

              // Live Updating Banner
              if (_isUpdatingLive) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppTheme.systemGreen.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.systemGreen,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Updating with live sightings...',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.systemGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Search & Sort Controls
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search predicted birds...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        isDense: true,
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                      ),
                      onChanged: (v) => setState(() => _searchQuery = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<SpotSortOption>(
                    initialValue: _sortOption,
                    onSelected: (opt) => setState(() => _sortOption = opt),
                    icon: const Icon(Icons.swap_vert),
                    tooltip: 'Sort',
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
              const SizedBox(height: 12),
              if (items.isEmpty && !_isUpdatingLive)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text(
                      'No species predictions found for these filters.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                ),
            ],
          );
        }

        final result = items[idx - 1];
        final key = '${result.matchedInputIndex}:${result.birdName}';
        final expanded = _expandedBirdKey == key;
        final cachedScores = _yearlyScoresCache[key];
        final currentWeek = HomeRepository.instance.weekOfYearFor(
          _activeInput.startDate,
        );

        return _OutputSpeciesCard(
          result: result,
          expanded: expanded,
          yearlyScores: cachedScores,
          currentWeek: result.peakWeek ?? currentWeek,
          isDark: isDark,
          onTap: () => _toggleExpandBird(result),
          onAddToWatchlist: () => _addToWatchlist(result),
          onPredictSpecies: () => _openPredictSpecies(result),
        );
      },
    );
  }
}

class _SheetInfoTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color bgColor;
  final VoidCallback onTap;

  const _SheetInfoTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.bgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppTheme.systemTeal),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutputSpeciesCard extends StatelessWidget {
  final FinalPredictionResult result;
  final bool expanded;
  final List<int>? yearlyScores;
  final int currentWeek;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onAddToWatchlist;
  final VoidCallback onPredictSpecies;

  const _OutputSpeciesCard({
    required this.result,
    required this.expanded,
    required this.yearlyScores,
    required this.currentWeek,
    required this.isDark,
    required this.onTap,
    required this.onAddToWatchlist,
    required this.onPredictSpecies,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF252528) : const Color(0xFFF9FAFB);
    final scores = yearlyScores ??
        List<int>.generate(
          52,
          (i) => (result.weekScores?['${i + 1}'] ??
              (i + 1 == currentWeek ? result.spottingProbability : 0)),
        );

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: expanded
                ? AppTheme.systemTeal.withValues(alpha: 0.6)
                : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 58,
                    height: 58,
                    child: BirdNetworkImage(
                      imageKeys: [
                        result.imageName,
                        result.birdName,
                        result.ebirdSpeciesCode,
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
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        result.birdName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        result.residencyStatus ?? 'Regional Migrant',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.systemTeal,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (result.weekNumber != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          result.weekNumber!,
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SightabilityRing(percent: result.spottingProbability),
              ],
            ),
            if (expanded) ...[
              const SizedBox(height: 12),
              SightabilityGraphView(
                scores: scores,
                currentWeek: currentWeek,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onAddToWatchlist,
                      icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                      label: const Text('Add to Watchlist'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.systemTeal,
                      ),
                      onPressed: onPredictSpecies,
                      icon: const Icon(Icons.route_rounded, size: 17),
                      label: const Text('Predict Species'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
