import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import '../../../core/services/image_service.dart';
import '../../watchlist/models/watchlist_models.dart';
import '../../watchlist/services/watchlist_repository.dart';
import '../models/home_models.dart';
import 'news_service.dart';
import 'skytrails_api_service.dart';

/// Aggregates Home screen data from Supabase Edge Functions, PostgREST tables,
/// local watchlist persistence, and bundled JSON fallbacks, matching iOS `HomeManager.swift`.
class HomeRepository {
  HomeRepository._();
  static final HomeRepository instance = HomeRepository._();

  static const Duration _cacheTtl = Duration(minutes: 10);
  final Map<String, ({DateTime cachedAt, HomeScreenData data})> _cache = {};

  int currentWeekOfYear([DateTime? date]) =>
      weekOfYearFor(date ?? DateTime.now());

  int weekOfYearFor(DateTime date) {
    final firstDayOfYear = DateTime(date.year, 1, 1);
    final days = date.difference(firstDayOfYear).inDays;
    return (((days + firstDayOfYear.weekday - 1) / 7).floor() + 1).clamp(1, 52);
  }

  /// Matches iOS `NewMigrationCollectionViewCell.seasonForWeek` & `HomeManager`.
  String seasonForWeek(int week) {
    if (week >= 10 && week <= 20) return 'Spring';
    if (week >= 21 && week <= 26) return 'Summer';
    if (week >= 27 && week <= 39) return 'Rainy';
    if (week >= 40 && week <= 47) return 'Autumn';
    return 'Winter';
  }

  /// Formats the week window e.g. `Nov 23 – Nov 29`.
  String weekDateRangeString(int week) {
    final year = DateTime.now().year;
    final jan1 = DateTime(year, 1, 1);
    final startOffset = (week - 1) * 7 - (jan1.weekday % 7);
    final start = jan1.add(Duration(days: startOffset));
    final end = start.add(const Duration(days: 6));
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final s = '${months[start.month - 1]} ${start.day}';
    final e = '${months[end.month - 1]} ${end.day}';
    return '$s – $e';
  }

  String formatDateRange(DateTime start, DateTime end) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final s = '${months[start.month - 1]} ${start.day}';
    final e = '${months[end.month - 1]} ${end.day}';
    return '$s – $e';
  }

  /// Computes distinct week numbers (1..52) between `start` and `end` (up to 12 weeks).
  List<int> weekNumbersForRange(DateTime start, DateTime end) {
    final s = start.isBefore(end) ? start : end;
    final e = start.isBefore(end) ? end : start;
    final weeks = <int>{};
    var cursor = s;
    while (!cursor.isAfter(e) && weeks.length < 52) {
      weeks.add(weekOfYearFor(cursor));
      cursor = cursor.add(const Duration(days: 7));
    }
    weeks.add(weekOfYearFor(e));
    final list = weeks.toList()..sort();
    return list;
  }

  /// Matches iOS `NewMigrationCollectionViewCell.classifyTerrain`:
  /// `Urban`, `Parkland`, `Wetlands`, `Nature Reserve`, `Coastal Area`, `Remote Area`.
  Future<String> classifyTerrain({
    required double lat,
    required double lon,
    required String locationName,
  }) async {
    final tokens = <String>[locationName.toLowerCase()];
    var hasLocality = locationName.trim().isNotEmpty;
    try {
      final placemarks = await placemarkFromCoordinates(lat, lon);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        for (final piece in [
          p.name,
          p.thoroughfare,
          p.subLocality,
          p.locality,
          p.administrativeArea,
        ]) {
          if (piece != null && piece.trim().isNotEmpty) {
            tokens.add(piece.toLowerCase());
          }
        }
        if ((p.locality ?? '').isNotEmpty || (p.subLocality ?? '').isNotEmpty) {
          hasLocality = true;
        }
      }
    } catch (_) {}

    final combined = tokens.join(' ');
    if (_containsAny(combined, [
      'wetland', 'marsh', 'lake', 'river', 'reservoir', 'dam', 'pat', 'pond',
      'creek', 'estuary', 'swamp',
    ])) {
      return 'Wetlands';
    }
    if (_containsAny(combined, [
      'coast', 'beach', 'bay', 'sea', 'ocean', 'island', 'harbor', 'marine',
    ])) {
      return 'Coastal Area';
    }
    if (_containsAny(combined, [
      'reserve', 'sanctuary', 'forest', 'wilderness', 'national park', 'tekdi',
      'ghat', 'hills', 'wildlife',
    ])) {
      return 'Nature Reserve';
    }
    if (_containsAny(combined, [
      'park', 'garden', 'botanical', 'golf', 'green', 'meadow',
    ])) {
      return 'Parkland';
    }
    if (hasLocality) {
      return 'Urban';
    }
    return 'Remote Area';
  }

  bool _containsAny(String haystack, List<String> needles) {
    for (final needle in needles) {
      if (haystack.contains(needle)) return true;
    }
    return false;
  }

  String _cacheKey(double lat, double lon) =>
      '${lat.toStringAsFixed(3)},${lon.toStringAsFixed(3)}';

  void invalidateCache() => _cache.clear();

  Future<HomeScreenData> getHomeScreenData({
    required double lat,
    required double lon,
    required String locationName,
    bool forceRefresh = false,
  }) async {
    final key = _cacheKey(lat, lon);
    if (!forceRefresh) {
      final entry = _cache[key];
      if (entry != null &&
          DateTime.now().difference(entry.cachedAt) < _cacheTtl) {
        return entry.data;
      }
    } else {
      _cache.remove(key);
    }

    await ImageService.instance.ensureManifestLoaded();
    final currentWeek = weekOfYearFor(DateTime.now());

    // Fetch bird image map & core Supabase data + terrain classification in parallel
    final birdUrlsFuture = SkyTrailsApiService.instance.fetchBirdImageUrls();
    final trendsFuture = SkyTrailsApiService.instance.fetchRegionalTrends(
      lat: lat,
      lon: lon,
      week: currentWeek,
    );
    final weeklyTrendsFuture = SkyTrailsApiService.instance.fetchWeeklyTrends(
      lat: lat,
      lon: lon,
      weekNumbers: [currentWeek, currentWeek + 1, currentWeek + 2],
    );
    final nearbyFuture = SkyTrailsApiService.instance.fetchNearbyBirds(
      lat: lat,
      lon: lon,
    );
    final gridHotspotsFuture = SkyTrailsApiService.instance.fetchGridHotspots(
      lat: lat,
      lon: lon,
    );
    final newsFuture = NewsService.instance.fetchNews();
    final terrainFuture = classifyTerrain(
      lat: lat,
      lon: lon,
      locationName: locationName,
    );
    final watchlistNamesFuture = _loadWatchlistBirdAndSpotNames();

    final results = await Future.wait([
      birdUrlsFuture,
      trendsFuture,
      weeklyTrendsFuture,
      nearbyFuture,
      gridHotspotsFuture,
      newsFuture,
      terrainFuture,
      watchlistNamesFuture,
    ]);

    final birdUrls = results[0] as Map<String, String>;
    ImageService.instance.registerBirdUrls(birdUrls);

    final regionalTrends = results[1] as List<Map<String, dynamic>>;
    final weeklyTrends = results[2] as Map<String, dynamic>?;
    final nearbyResponse = results[3] as Map<String, dynamic>?;
    final gridHotspots = results[4] as List<Map<String, dynamic>>;
    final news = results[5] as List<NewsItem>;
    final terrainTag = results[6] as String;
    final watchlistMeta =
        results[7] as ({Set<String> birdNames, List<PopularSpotUI> savedSpots});

    final preliminaryPool = _regionalToFinalPredictions(
      regionalTrends: regionalTrends,
      lat: lat,
      lon: lon,
      currentWeek: currentWeek,
    );

    final builtUpcoming = _buildUpcomingAndRecommendedBirds(
      regionalTrends: regionalTrends,
      nearbyResponse: nearbyResponse,
      watchlistBirdNames: watchlistMeta.birdNames,
    );
    var upcomingBirds = builtUpcoming.all;
    var watchlistUpcomingBirds = builtUpcoming.watchlist;
    var recommendedBirds = builtUpcoming.recommended;
    var edgeSpecies = _buildEdgeSpecies(regionalTrends, currentWeek);

    var spots = _buildSpots(
      gridHotspots: gridHotspots,
      nearbyResponse: nearbyResponse,
      preliminaryPool: preliminaryPool,
    );

    var areaCard = await _buildAreaCard(
      lat: lat,
      lon: lon,
      locationName: locationName,
      currentWeek: currentWeek,
      terrainTag: terrainTag,
      weeklyTrends: weeklyTrends,
      nearbyResponse: nearbyResponse,
      upcomingBirds: upcomingBirds,
    );

    // Fallback to bundled home_data.json if offline or empty
    if (upcomingBirds.isEmpty || spots.isEmpty || areaCard == null) {
      final fallback = await _loadLocalFallback(
        lat: lat,
        lon: lon,
        locationName: locationName,
        currentWeek: currentWeek,
        terrainTag: terrainTag,
      );
      if (upcomingBirds.isEmpty) upcomingBirds = fallback.upcomingBirds;
      if (recommendedBirds.isEmpty) recommendedBirds = fallback.upcomingBirds;
      if (spots.isEmpty) spots = fallback.spots;
      areaCard ??= fallback.areaCard;
    }

    // Match watchlist spots against saved coordinates + entries
    final savedSpotTitles = watchlistMeta.savedSpots
        .map((s) => s.title.toLowerCase())
        .toSet();
    final markedSpots = spots
        .map((s) => s.copyWith(
              isWatchlist: savedSpotTitles.contains(s.title.toLowerCase()),
            ))
        .toList();

    final data = HomeScreenData(
      areaCard: areaCard,
      upcomingBirds: upcomingBirds,
      watchlistUpcomingBirds: watchlistUpcomingBirds,
      recommendedBirds: recommendedBirds.isEmpty ? upcomingBirds : recommendedBirds,
      spots: markedSpots,
      watchlistSpots: watchlistMeta.savedSpots,
      recommendedSpots: markedSpots,
      edgeSpecies: edgeSpecies,
      news: news,
    );
    _cache[key] = (cachedAt: DateTime.now(), data: data);
    return data;
  }

  Future<({Set<String> birdNames, List<PopularSpotUI> savedSpots})>
      _loadWatchlistBirdAndSpotNames() async {
    try {
      final watchlists = await WatchlistRepository.instance.fetchWatchlists();
      final birdNames = <String>{};
      final spotMap = <String, PopularSpotUI>{};
      for (final wl in watchlists) {
        final entries = await WatchlistRepository.instance
            .fetchEntriesForWatchlist(wl.watchlistId);
        for (final entry in entries) {
          final bName = entry.bird?.commonName;
          if (bName != null && bName.trim().isNotEmpty) {
            birdNames.add(bName.trim().toLowerCase());
          }
          final locName = entry.locationDisplayName?.trim();
          if (locName != null &&
              locName.isNotEmpty &&
              entry.lat != null &&
              entry.lon != null) {
            final key = locName.toLowerCase();
            final existing = spotMap[key];
            if (existing == null) {
              spotMap[key] = PopularSpotUI(
                id: 'wl_$key',
                imageName: 'placeholder_image',
                title: locName,
                location: 'Saved Watchlist Spot',
                latitude: entry.lat,
                longitude: entry.lon,
                speciesCount: 1,
                radius: 5.0,
                isWatchlist: true,
              );
            } else {
              spotMap[key] = existing.copyWith(
                speciesCount: existing.speciesCount + 1,
              );
            }
          }
        }
      }
      return (birdNames: birdNames, savedSpots: spotMap.values.toList());
    } catch (e) {
      debugPrint('HomeRepository._loadWatchlistBirdAndSpotNames error: $e');
      return (birdNames: <String>{}, savedSpots: <PopularSpotUI>[]);
    }
  }

  List<FinalPredictionResult> _regionalToFinalPredictions({
    required List<Map<String, dynamic>> regionalTrends,
    required double lat,
    required double lon,
    required int currentWeek,
    String spotName = 'Nearby',
  }) {
    final results = <FinalPredictionResult>[];
    for (final item in regionalTrends) {
      final name = (item['common_name'] ?? item['commonName'] ?? '').toString();
      if (name.isEmpty) continue;
      final score =
          ((item['score'] ?? item['probability'] ?? 0.5) as num).toDouble();
      final percent =
          (score <= 1.0 ? (score * 100).round() : score.round()).clamp(1, 99);
      final code = item['ebird_species_code']?.toString();
      results.add(FinalPredictionResult(
        birdName: name,
        imageName: item['image_name']?.toString() ?? code ?? name,
        likelySpot: spotName,
        matchedInputIndex: 0,
        lat: lat,
        lon: lon,
        spottingProbability: percent,
        weekNumber: 'Week $currentWeek',
        residencyStatus: percent >= 70
            ? 'Common Here'
            : (percent >= 40 ? 'Look Out For' : 'Rare Find'),
        ebirdSpeciesCode: code,
      ));
    }
    results.sort(
        (a, b) => b.spottingProbability.compareTo(a.spottingProbability));
    return results;
  }

  ({
    List<UpcomingBirdUI> all,
    List<UpcomingBirdUI> watchlist,
    List<UpcomingBirdUI> recommended,
  }) _buildUpcomingAndRecommendedBirds({
    required List<Map<String, dynamic>> regionalTrends,
    required Map<String, dynamic>? nearbyResponse,
    required Set<String> watchlistBirdNames,
  }) {
    final all = <UpcomingBirdUI>[];
    final watchlist = <UpcomingBirdUI>[];
    final recommended = <UpcomingBirdUI>[];
    final seen = <String>{};

    void addBird({
      required String name,
      required int percent,
      String? imageName,
      String? code,
    }) {
      if (name.isEmpty || !seen.add(name.toLowerCase())) return;
      final tag = percent >= 70
          ? 'Common Here'
          : (percent >= 40 ? 'Look Out For' : 'Rare Find');
      final isWl = watchlistBirdNames.contains(name.toLowerCase());
      final bird = UpcomingBirdUI(
        imageName: imageName ?? code ?? name,
        title: name,
        date: tag,
        ebirdSpeciesCode: code,
        isWatchlist: isWl,
      );
      all.add(bird);
      if (isWl) {
        watchlist.add(bird);
      } else {
        recommended.add(bird);
      }
    }

    for (final item in regionalTrends) {
      final name = (item['common_name'] ?? item['commonName'] ?? '').toString();
      final score =
          ((item['score'] ?? item['probability'] ?? 0.5) as num).toDouble();
      final percent = score <= 1.0 ? (score * 100).round() : score.round();
      addBird(
        name: name,
        percent: percent,
        imageName: item['image_name']?.toString(),
        code: item['ebird_species_code']?.toString(),
      );
      if (all.length >= 25) break;
    }

    if (all.isEmpty && nearbyResponse != null) {
      final card = nearbyResponse['card'] as Map<String, dynamic>?;
      final species = card?['species'] as List<dynamic>? ?? [];
      for (final s in species.whereType<Map<String, dynamic>>()) {
        addBird(
          name: (s['commonName'] ?? '').toString(),
          percent: ((s['probability'] ?? 50) as num).toInt(),
          imageName: s['imageName']?.toString(),
          code: s['ebird_species_code']?.toString(),
        );
      }
    }

    return (
      all: all.take(15).toList(),
      watchlist: watchlist,
      recommended: recommended,
    );
  }

  List<BirdSpeciesDisplay> _buildEdgeSpecies(
    List<Map<String, dynamic>> regionalTrends,
    int currentWeek,
  ) {
    final list = <BirdSpeciesDisplay>[];
    for (final item in regionalTrends) {
      final name = (item['common_name'] ?? item['commonName'] ?? '').toString();
      if (name.isEmpty) continue;
      final score =
          ((item['score'] ?? item['probability'] ?? 0.5) as num).toDouble();
      final percent =
          (score <= 1.0 ? (score * 100).round() : score.round()).clamp(1, 99);
      if (percent >= 30 && percent < 70) {
        final code = item['ebird_species_code']?.toString();
        list.add(BirdSpeciesDisplay(
          birdName: name,
          birdImageName: item['image_name']?.toString() ?? code ?? name,
          sightabilityPercent: percent,
          weekNumber: 'Week $currentWeek',
          residencyStatus: 'Look Out For',
          ebirdSpeciesCode: code,
        ));
      }
      if (list.length >= 12) break;
    }
    return list;
  }

  List<PopularSpotUI> _buildSpots({
    required List<Map<String, dynamic>> gridHotspots,
    required Map<String, dynamic>? nearbyResponse,
    required List<FinalPredictionResult> preliminaryPool,
  }) {
    final list = <PopularSpotUI>[];
    for (final h in gridHotspots.take(15)) {
      final title = (h['name'] ?? h['locName'] ?? 'Birding Spot').toString();
      final hId = (h['hotspot_id'] ?? h['locId'] ?? h['id'] ?? '').toString();
      list.add(PopularSpotUI(
        id: hId.isNotEmpty ? hId : title,
        hotspotId: hId.isNotEmpty ? hId : null,
        imageName: (h['image_name'] ?? 'placeholder_image').toString(),
        title: title,
        location: (h['locality'] ?? '').toString(),
        latitude: (h['lat'] as num?)?.toDouble(),
        longitude: (h['lon'] ?? h['lng'] as num?)?.toDouble(),
        speciesCount:
            ((h['species_count'] ?? h['numSpeciesAllTime'] ?? 0) as num).toInt(),
        radius: 5.0,
        preliminarySpecies: preliminaryPool.take(15).toList(),
      ));
    }

    if (list.isEmpty && nearbyResponse != null) {
      final nearby = nearbyResponse['nearbyHotspots'] as List<dynamic>? ?? [];
      for (final h in nearby.whereType<Map<String, dynamic>>().take(15)) {
        final center = h['center'] as Map<String, dynamic>?;
        final hId = (h['hotspotId'] ?? '').toString();
        final title = (h['placeName'] ?? 'Birding Spot').toString();
        list.add(PopularSpotUI(
          id: hId.isNotEmpty ? hId : title,
          hotspotId: hId.isNotEmpty ? hId : null,
          imageName: 'placeholder_image',
          title: title,
          location: (h['locationDetail'] ?? '').toString(),
          latitude: (center?['lat'] as num?)?.toDouble(),
          longitude: (center?['lng'] as num?)?.toDouble(),
          speciesCount: ((h['speciesCount'] ?? 0) as num).toInt(),
          radius: 5.0,
          preliminarySpecies: preliminaryPool.take(15).toList(),
        ));
      }
    }

    list.sort((a, b) => b.speciesCount.compareTo(a.speciesCount));
    return list;
  }

  Future<HotspotPrediction?> _buildAreaCard({
    required double lat,
    required double lon,
    required String locationName,
    required int currentWeek,
    required String terrainTag,
    required Map<String, dynamic>? weeklyTrends,
    required Map<String, dynamic>? nearbyResponse,
    required List<UpcomingBirdUI> upcomingBirds,
  }) async {
    final speciesList = <BirdSpeciesDisplay>[];
    final unified = weeklyTrends?['unifiedSpecies'] as List<dynamic>? ?? [];

    for (final item in unified.whereType<Map<String, dynamic>>().take(15)) {
      final name = (item['commonName'] ?? '').toString();
      if (name.isEmpty) continue;
      final code = item['ebirdSpeciesCode']?.toString();
      final peak = (item['peakWeek'] as num?)?.toInt();
      speciesList.add(BirdSpeciesDisplay(
        birdName: name,
        birdImageName: code ?? name,
        sightabilityPercent: ((item['peakPercent'] ?? 50) as num).toInt(),
        weekNumber: 'Week ${peak ?? currentWeek}',
        ebirdSpeciesCode: code,
        peakWeek: peak,
        weekScores: _parseWeekScores(item['weekScores']),
      ));
    }

    if (speciesList.isEmpty && nearbyResponse != null) {
      final card = nearbyResponse['card'] as Map<String, dynamic>?;
      final species = card?['species'] as List<dynamic>? ?? [];
      for (final s in species.whereType<Map<String, dynamic>>().take(15)) {
        speciesList.add(BirdSpeciesDisplay(
          birdName: (s['commonName'] ?? '').toString(),
          birdImageName: (s['imageName'] ??
                  s['ebird_species_code'] ??
                  s['commonName'] ??
                  '')
              .toString(),
          sightabilityPercent: ((s['probability'] ?? 50) as num).toInt(),
          weekNumber: s['weekNumber']?.toString(),
          residencyStatus: s['residencyStatus']?.toString(),
          ebirdSpeciesCode: s['ebird_species_code']?.toString(),
        ));
      }
    }

    if (speciesList.isEmpty && upcomingBirds.isNotEmpty) {
      for (final b in upcomingBirds.take(10)) {
        speciesList.add(BirdSpeciesDisplay(
          birdName: b.title,
          birdImageName: b.imageName,
          sightabilityPercent:
              b.date == 'Common Here' ? 75 : (b.date == 'Look Out For' ? 50 : 25),
          ebirdSpeciesCode: b.ebirdSpeciesCode,
        ));
      }
    }

    if (speciesList.isEmpty) return null;

    final cityOnly = locationName.split(',').first.trim();
    return HotspotPrediction(
      placeName: cityOnly.isEmpty ? 'Pune' : cityOnly,
      locationDetail: locationName,
      weekNumber: 'Week $currentWeek',
      speciesCount: speciesList.length,
      distanceString: 'Nearby',
      dateRange: weekDateRangeString(currentWeek),
      terrainTag: terrainTag,
      seasonTag: seasonForWeek(currentWeek),
      lat: lat,
      lon: lon,
      pinRadiusKm: 2.0,
      birdSpecies: speciesList,
    );
  }

  Map<String, int>? _parseWeekScores(dynamic raw) {
    if (raw is! Map) return null;
    final out = <String, int>{};
    raw.forEach((k, v) {
      if (v is num) out[k.toString()] = v.toInt();
    });
    return out.isEmpty ? null : out;
  }

  /// Calls `POST /functions/v1/get-nearby-birds` for a specific hotspot spot card
  /// and enriches with regional scores, matching iOS `HomeManager.getSpeciesForHotspot`.
  Future<List<FinalPredictionResult>> getSpeciesForHotspot({
    required PopularSpotUI spot,
    required int matchedInputIndex,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final lat = spot.latitude;
    final lon = spot.longitude;
    if (lat == null || lon == null) return spot.preliminarySpecies;

    final currentWeek = weekOfYearFor(startDate ?? DateTime.now());
    final res = await SkyTrailsApiService.instance.fetchNearbyBirds(
      lat: lat,
      lon: lon,
      hotspotId: spot.hotspotId ?? spot.id,
    );
    if (res == null) return spot.preliminarySpecies;

    final card = res['card'] as Map<String, dynamic>?;
    final rawSpecies = card?['species'] as List<dynamic>? ?? [];
    if (rawSpecies.isEmpty) return spot.preliminarySpecies;

    final results = <FinalPredictionResult>[];
    for (final item in rawSpecies.whereType<Map<String, dynamic>>()) {
      final name = (item['commonName'] ?? '').toString();
      if (name.isEmpty) continue;
      final code = item['ebird_species_code']?.toString();
      final prob = ((item['probability'] ?? 50) as num).toInt().clamp(1, 99);
      results.add(FinalPredictionResult(
        birdName: name,
        imageName: item['imageName']?.toString() ?? code ?? name,
        likelySpot: spot.title,
        matchedInputIndex: matchedInputIndex,
        lat: lat,
        lon: lon,
        spottingProbability: prob,
        weekNumber: item['weekNumber']?.toString() ?? 'Week $currentWeek',
        residencyStatus: item['residencyStatus']?.toString(),
        ebirdSpeciesCode: code,
      ));
    }

    if (results.isEmpty) return spot.preliminarySpecies;
    results.sort(
        (a, b) => b.spottingProbability.compareTo(a.spottingProbability));
    return results;
  }

  /// Runs location predictions for one or more user `PredictionInputData` cards,
  /// matching iOS `HomeManager.predictBirds`.
  Future<List<FinalPredictionResult>> predictBirdsForInputs(
    List<PredictionInputData> inputs,
  ) async {
    final futures = <Future<List<FinalPredictionResult>>>[];
    for (var i = 0; i < inputs.length; i++) {
      futures.add(_predictForSingleInput(i, inputs[i]));
    }
    final perInput = await Future.wait(futures);
    return perInput.expand((e) => e).toList();
  }

  Future<List<FinalPredictionResult>> _predictForSingleInput(
    int index,
    PredictionInputData input,
  ) async {
    final lat = input.latitude;
    final lon = input.longitude;
    if (lat == null || lon == null) return [];

    final weeks = weekNumbersForRange(input.startDate, input.endDate);
    final res = await SkyTrailsApiService.instance.fetchLocationPredictions(
      lat: lat,
      lon: lon,
      radiusKm: input.areaValueKm.clamp(1, 100),
      weekNumbers: weeks,
    );

    final out = <FinalPredictionResult>[];
    final unified = res?['unifiedSpecies'] as List<dynamic>? ?? [];
    for (final item in unified.whereType<Map<String, dynamic>>()) {
      final name = (item['commonName'] ?? '').toString();
      if (name.isEmpty) continue;
      final code = item['ebirdSpeciesCode']?.toString();
      final prob =
          ((item['peakPercent'] ?? item['probability'] ?? 50) as num)
              .toInt()
              .clamp(1, 99);
      final peakWeek = (item['peakWeek'] as num?)?.toInt();
      out.add(FinalPredictionResult(
        birdName: name,
        imageName: item['imageName']?.toString() ?? code ?? name,
        likelySpot: input.locationName,
        matchedInputIndex: index,
        lat: lat,
        lon: lon,
        spottingProbability: prob,
        weekNumber: 'Week ${peakWeek ?? weeks.first}',
        residencyStatus: prob >= 70
            ? 'Common Here'
            : (prob >= 40 ? 'Look Out For' : 'Rare Find'),
        ebirdSpeciesCode: code,
        weekScores: _parseWeekScores(item['weekScores']),
        peakWeek: peakWeek,
        allWeekNumbers: weeks,
      ));
    }

    if (out.isEmpty) {
      final trends = await SkyTrailsApiService.instance.fetchRegionalTrends(
        lat: lat,
        lon: lon,
        week: weeks.first,
      );
      final fallback = _regionalToFinalPredictions(
        regionalTrends: trends,
        lat: lat,
        lon: lon,
        currentWeek: weeks.first,
        spotName: input.locationName,
      );
      return fallback
          .map((e) => FinalPredictionResult(
                birdName: e.birdName,
                imageName: e.imageName,
                likelySpot: e.likelySpot,
                matchedInputIndex: index,
                lat: e.lat,
                lon: e.lon,
                spottingProbability: e.spottingProbability,
                weekNumber: e.weekNumber,
                residencyStatus: e.residencyStatus,
                ebirdSpeciesCode: e.ebirdSpeciesCode,
              ))
          .toList();
    }

    out.sort((a, b) => b.spottingProbability.compareTo(a.spottingProbability));
    return out;
  }

  /// Refreshes hotspots from eBird `get-nearby-hotspots` Edge Function,
  /// matching iOS `HomeManager.getLiveRecommendedSpots`.
  Future<List<PopularSpotUI>> getLiveRecommendedSpots({
    required double lat,
    required double lon,
    required List<PopularSpotUI> existingSpots,
  }) async {
    final currentWeek = weekOfYearFor(DateTime.now());
    final existingIds = existingSpots
        .map((s) => s.hotspotId ?? s.id)
        .where((id) => id.isNotEmpty)
        .toList();
    final responses = await Future.wait([
      SkyTrailsApiService.instance.fetchLiveHotspots(
        lat: lat,
        lon: lon,
        existingIds: existingIds,
      ),
      SkyTrailsApiService.instance.fetchRegionalTrends(
        lat: lat,
        lon: lon,
        week: currentWeek,
      ),
    ]);

    final live = responses[0];
    final trends = responses[1];
    final preliminaryPool = _regionalToFinalPredictions(
      regionalTrends: trends,
      lat: lat,
      lon: lon,
      currentWeek: currentWeek,
    );

    final byId = <String, PopularSpotUI>{
      for (final s in existingSpots) s.id: s,
    };
    for (final h in live) {
      final hId = (h['hotspotId'] ?? h['locId'] ?? '').toString();
      final name = (h['name'] ?? h['locName'] ?? 'Birding Spot').toString();
      final key = hId.isNotEmpty ? hId : name;
      final hLat = (h['lat'] as num?)?.toDouble();
      final hLon = ((h['lon'] ?? h['lng']) as num?)?.toDouble();
      final distKm = hLat != null && hLon != null
          ? _haversineKm(lat, lon, hLat, hLon)
          : (h['distanceKm'] as num?)?.toDouble();

      byId[key] = PopularSpotUI(
        id: key,
        hotspotId: hId.isNotEmpty ? hId : null,
        imageName: 'placeholder_image',
        title: name,
        location: (h['locality'] ?? '').toString(),
        latitude: hLat,
        longitude: hLon,
        speciesCount: ((h['speciesCount'] ?? h['checklistCount'] ?? h['numSpeciesAllTime'] ?? 0) as num).toInt(),
        radius: 5.0,
        distanceKm: distKm,
        isWatchlist: byId[key]?.isWatchlist ?? false,
        preliminarySpecies: preliminaryPool.take(15).toList(),
      );
    }

    final merged = byId.values.toList()
      ..sort((a, b) => b.speciesCount.compareTo(a.speciesCount));
    return merged;
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * pi / 180.0;
    final dLon = (lon2 - lon1) * pi / 180.0;
    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * pi / 180.0) *
            cos(lat2 * pi / 180.0) *
            sin(dLon / 2) *
            sin(dLon / 2);
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  /// Loads bird migration trajectories from `assets/data/ml_data.json`.
  Future<Map<String, List<MigrationTrajectoryPoint>>> loadMLTrajectories() async {
    final map = <String, List<MigrationTrajectoryPoint>>{};
    try {
      final raw = await rootBundle.loadString('assets/data/ml_data.json');
      final list = jsonDecode(raw) as List<dynamic>;
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final name = (item['commonName'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final paths = item['trajectoryPaths'] as List<dynamic>? ?? [];
        final points = <MigrationTrajectoryPoint>[];
        for (final pt in paths.whereType<Map<String, dynamic>>()) {
          final lat = (pt['lat'] as num?)?.toDouble();
          final lon = (pt['lon'] as num?)?.toDouble();
          final week = (pt['week'] as num?)?.toInt();
          if (lat == null || lon == null || week == null) continue;
          points.add(MigrationTrajectoryPoint(
            lat: lat,
            lon: lon,
            week: week,
            month: _monthNameForWeek(week),
            location: 'Week $week Stopover',
            species: name,
          ));
        }
        points.sort((a, b) => a.week.compareTo(b.week));
        if (points.isNotEmpty) {
          map[name.toLowerCase()] = points;
        }
      }
    } catch (e) {
      debugPrint('HomeRepository.loadMLTrajectories error: $e');
    }
    return map;
  }

  String _monthNameForWeek(int week) {
    final monthIndex = (((week - 1) * 12) / 52).floor().clamp(0, 11);
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return months[monthIndex];
  }

  /// Aggregates full field guide / taxonomy reference info from Supabase `birds`
  /// plus local seeded Watchlist DB + `bird_database.json`.
  Future<BirdReferenceInfo> getBirdReferenceInfo({
    required String commonName,
    String? speciesCode,
    String? imageName,
  }) async {
    final futures = await Future.wait([
      SkyTrailsApiService.instance.fetchBirdReferenceInfo(
        speciesCode: speciesCode,
        commonName: commonName,
      ),
      WatchlistRepository.instance.fetchAllBirds(),
    ]);

    final remote = futures[0] as Map<String, dynamic>?;
    final localBirds = futures[1] as List<BirdModel>;
    BirdModel? local;
    for (final b in localBirds) {
      if (b.commonName.toLowerCase() == commonName.toLowerCase() ||
          (speciesCode != null &&
              speciesCode.isNotEmpty &&
              b.ebirdSpeciesCode == speciesCode)) {
        local = b;
        break;
      }
    }

    final resolvedCode = remote?['species_code']?.toString() ??
        speciesCode ??
        local?.ebirdSpeciesCode;
    final wikiSlug = commonName.trim().replaceAll(' ', '_');
    return BirdReferenceInfo(
      birdId: local?.birdId ?? remote?['id']?.toString(),
      commonName: remote?['common_name']?.toString() ??
          local?.commonName ??
          commonName,
      scientificName:
          remote?['scientific_name']?.toString() ?? local?.scientificName,
      ebirdSpeciesCode: resolvedCode,
      imageName: imageName ?? resolvedCode ?? commonName,
      imageUrl: remote?['image_url']?.toString() ?? local?.imageUrl,
      family: remote?['family']?.toString() ?? local?.family,
      orderName: remote?['order_name']?.toString() ?? local?.orderName,
      conservationStatus: remote?['conservation_status']?.toString() ??
          local?.conservationStatus,
      migrationStrategy: remote?['migration_strategy']?.toString() ??
          local?.migrationStrategy,
      description: remote?['description']?.toString() ?? local?.description,
      fieldMarks: remote?['field_marks']?.toString(),
      habitat: remote?['habitat']?.toString(),
      behavior: remote?['behavior']?.toString(),
      similarSpecies: remote?['similar_species']?.toString(),
      notes: remote?['notes']?.toString(),
      sourceUrl: remote?['source_url']?.toString() ??
          remote?['wikipedia_url']?.toString() ??
          'https://en.wikipedia.org/wiki/$wikiSlug',
    );
  }

  /// Toggles a bird inside "My Watchlist" directly from Home subcards.
  Future<bool> toggleBirdInMyWatchlist({
    required String commonName,
    String? speciesCode,
    required double lat,
    required double lon,
    String? locationName,
  }) async {
    final myWlId = await WatchlistRepository.instance.ensureMyWatchlistExists();
    final entries =
        await WatchlistRepository.instance.fetchEntriesForWatchlist(myWlId);
    for (final entry in entries) {
      if ((entry.bird?.commonName ?? '').toLowerCase() ==
          commonName.toLowerCase()) {
        await WatchlistRepository.instance.deleteEntry(entry.id, myWlId);
        invalidateCache();
        return false;
      }
    }

    final bird =
        await WatchlistRepository.instance.findOrCreateBirdByName(commonName);
    await WatchlistRepository.instance.saveEntry(
      targetWatchlistId: myWlId,
      shouldUseRuleMatching: false,
      asObserved: false,
      bird: bird,
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 7)),
      lat: lat,
      lon: lon,
      locationDisplayName: locationName,
    );
    invalidateCache();
    return true;
  }

  Future<HomeScreenData> _loadLocalFallback({
    required double lat,
    required double lon,
    required String locationName,
    required int currentWeek,
    required String terrainTag,
  }) async {
    try {
      final raw = await rootBundle.loadString('assets/data/home_data.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;

      final hotspots = (decoded['hotspots'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();

      final spots = hotspots.take(5).map((h) {
        final presence = h['speciesPresence'] as List<dynamic>? ?? [];
        final hId = (h['id'] ?? h['name'] ?? '').toString();
        return PopularSpotUI(
          id: hId,
          hotspotId: hId,
          imageName: (h['imageName'] ?? 'placeholder_image').toString(),
          title: (h['name'] ?? 'Birding Spot').toString(),
          location: (h['locality'] ?? '').toString(),
          latitude: (h['lat'] as num?)?.toDouble(),
          longitude: (h['lon'] as num?)?.toDouble(),
          speciesCount: presence.length,
          radius: 5.0,
        );
      }).toList();

      final mlRaw = await rootBundle.loadString('assets/data/ml_data.json');
      final mlList = (jsonDecode(mlRaw) as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .toList();

      final upcoming = mlList.take(8).map((m) {
        final name = (m['commonName'] ?? '').toString();
        final startW = m['startWeek'] ?? currentWeek;
        final endW = m['endWeek'] ?? currentWeek + 4;
        return UpcomingBirdUI(
          imageName: name,
          title: name,
          date: 'Week $startW - Week $endW',
        );
      }).toList();

      final species = upcoming
          .map((u) => BirdSpeciesDisplay(
                birdName: u.title,
                birdImageName: u.imageName,
                sightabilityPercent: 65,
              ))
          .toList();

      final cityOnly = locationName.split(',').first.trim();
      final areaCard = HotspotPrediction(
        placeName: cityOnly.isEmpty ? 'Pune' : cityOnly,
        locationDetail: locationName,
        weekNumber: 'Week $currentWeek',
        speciesCount: species.length,
        distanceString: 'Nearby',
        dateRange: weekDateRangeString(currentWeek),
        terrainTag: terrainTag,
        seasonTag: seasonForWeek(currentWeek),
        lat: lat,
        lon: lon,
        pinRadiusKm: 2.0,
        birdSpecies: species,
      );

      return HomeScreenData(
        areaCard: areaCard,
        upcomingBirds: upcoming,
        recommendedBirds: upcoming,
        spots: spots,
        recommendedSpots: spots,
        news: const [],
      );
    } catch (_) {
      return const HomeScreenData(
        upcomingBirds: [],
        spots: [],
        news: [],
      );
    }
  }
}
