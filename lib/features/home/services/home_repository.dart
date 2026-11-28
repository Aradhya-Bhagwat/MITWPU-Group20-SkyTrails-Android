import 'dart:convert';
import 'package:flutter/services.dart';
import '../../../core/services/image_service.dart';
import '../../../core/services/location_service.dart';
import '../models/home_models.dart';
import 'news_service.dart';
import 'skytrails_api_service.dart';

/// Aggregates Home screen data from Supabase Edge Functions, PostgREST tables,
/// and bundled `assets/data/home_data.json` fallback, matching iOS `HomeManager.swift`.
class HomeRepository {
  HomeRepository._();
  static final HomeRepository instance = HomeRepository._();

  static const Duration _cacheTtl = Duration(minutes: 10);
  final Map<String, ({DateTime cachedAt, HomeScreenData data})> _cache = {};

  int _currentWeekOfYear() {
    final now = DateTime.now();
    final firstDayOfYear = DateTime(now.year, 1, 1);
    final days = now.difference(firstDayOfYear).inDays;
    return ((days + firstDayOfYear.weekday - 1) / 7).floor() + 1;
  }

  String _currentSeasonTag() {
    final month = DateTime.now().month;
    if (month >= 3 && month <= 5) return 'Spring';
    if (month >= 6 && month <= 8) return 'Summer';
    if (month >= 9 && month <= 11) return 'Autumn';
    return 'Winter';
  }

  String _cacheKey(double lat, double lon) =>
      '${lat.toStringAsFixed(3)},${lon.toStringAsFixed(3)}';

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
    final currentWeek = _currentWeekOfYear();

    // Pre-fetch bird image map & core Supabase data in parallel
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

    final results = await Future.wait([
      birdUrlsFuture,
      trendsFuture,
      weeklyTrendsFuture,
      nearbyFuture,
      gridHotspotsFuture,
      newsFuture,
    ]);

    final birdUrls = results[0] as Map<String, String>;
    ImageService.instance.registerBirdUrls(birdUrls);

    final regionalTrends = results[1] as List<Map<String, dynamic>>;
    final weeklyTrends = results[2] as Map<String, dynamic>?;
    final nearbyResponse = results[3] as Map<String, dynamic>?;
    final gridHotspots = results[4] as List<Map<String, dynamic>>;
    final news = results[5] as List<NewsItem>;

    // Build "This Week's Species"
    var upcomingBirds = _buildUpcomingBirds(regionalTrends, nearbyResponse);
    // Build "Top Birding Spots"
    var spots = _buildSpots(gridHotspots, nearbyResponse);
    // Build "Your Area" card
    var areaCard = await _buildAreaCard(
      lat: lat,
      lon: lon,
      locationName: locationName,
      currentWeek: currentWeek,
      weeklyTrends: weeklyTrends,
      nearbyResponse: nearbyResponse,
      upcomingBirds: upcomingBirds,
    );

    // Fallback to bundled home_data.json if offline or empty
    if (upcomingBirds.isEmpty || spots.isEmpty || areaCard == null) {
      final fallback = await _loadLocalFallback(lat: lat, lon: lon, locationName: locationName, currentWeek: currentWeek);
      if (upcomingBirds.isEmpty) upcomingBirds = fallback.upcomingBirds;
      if (spots.isEmpty) spots = fallback.spots;
      areaCard ??= fallback.areaCard;
    }

    final data = HomeScreenData(
      areaCard: areaCard,
      upcomingBirds: upcomingBirds,
      spots: spots,
      news: news,
    );
    _cache[key] = (cachedAt: DateTime.now(), data: data);
    return data;
  }

  List<UpcomingBirdUI> _buildUpcomingBirds(
    List<Map<String, dynamic>> regionalTrends,
    Map<String, dynamic>? nearbyResponse,
  ) {
    final list = <UpcomingBirdUI>[];
    final seen = <String>{};

    for (final item in regionalTrends) {
      final name = (item['common_name'] ?? item['commonName'] ?? '').toString();
      if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
      final score = ((item['score'] ?? item['probability'] ?? 0.5) as num).toDouble();
      final percent = score <= 1.0 ? (score * 100).round() : score.round();
      final tag = percent >= 70
          ? 'Common Here'
          : (percent >= 40 ? 'Look Out For' : 'Rare Find');
      final code = item['ebird_species_code']?.toString();
      list.add(UpcomingBirdUI(
        imageName: item['image_name']?.toString() ?? code ?? name,
        title: name,
        date: tag,
        ebirdSpeciesCode: code,
      ));
      if (list.length >= 12) break;
    }

    if (list.isEmpty && nearbyResponse != null) {
      final card = nearbyResponse['card'] as Map<String, dynamic>?;
      final species = card?['species'] as List<dynamic>? ?? [];
      for (final s in species.whereType<Map<String, dynamic>>()) {
        final name = (s['commonName'] ?? '').toString();
        if (name.isEmpty || !seen.add(name.toLowerCase())) continue;
        final prob = ((s['probability'] ?? 50) as num).toInt();
        final tag = prob >= 70
            ? 'Common Here'
            : (prob >= 40 ? 'Look Out For' : 'Rare Find');
        list.add(UpcomingBirdUI(
          imageName: s['imageName']?.toString() ?? s['ebird_species_code']?.toString() ?? name,
          title: name,
          date: tag,
          ebirdSpeciesCode: s['ebird_species_code']?.toString(),
        ));
      }
    }

    return list;
  }

  List<PopularSpotUI> _buildSpots(
    List<Map<String, dynamic>> gridHotspots,
    Map<String, dynamic>? nearbyResponse,
  ) {
    final list = <PopularSpotUI>[];
    for (final h in gridHotspots.take(5)) {
      list.add(PopularSpotUI(
        id: (h['hotspot_id'] ?? h['locId'] ?? h['name'] ?? '').toString(),
        imageName: (h['image_name'] ?? 'placeholder_image').toString(),
        title: (h['name'] ?? h['locName'] ?? 'Birding Spot').toString(),
        location: (h['locality'] ?? '').toString(),
        latitude: (h['lat'] as num?)?.toDouble(),
        longitude: (h['lon'] ?? h['lng'] as num?)?.toDouble(),
        speciesCount: ((h['species_count'] ?? h['numSpeciesAllTime'] ?? 0) as num).toInt(),
        radius: 5.0,
      ));
    }

    if (list.isEmpty && nearbyResponse != null) {
      final nearby = nearbyResponse['nearbyHotspots'] as List<dynamic>? ?? [];
      for (final h in nearby.whereType<Map<String, dynamic>>().take(5)) {
        final center = h['center'] as Map<String, dynamic>?;
        list.add(PopularSpotUI(
          id: (h['hotspotId'] ?? '').toString(),
          imageName: 'placeholder_image',
          title: (h['placeName'] ?? 'Birding Spot').toString(),
          location: (h['locationDetail'] ?? '').toString(),
          latitude: (center?['lat'] as num?)?.toDouble(),
          longitude: (center?['lng'] as num?)?.toDouble(),
          speciesCount: ((h['speciesCount'] ?? 0) as num).toInt(),
          radius: 5.0,
        ));
      }
    }

    return list;
  }

  Future<HotspotPrediction?> _buildAreaCard({
    required double lat,
    required double lon,
    required String locationName,
    required int currentWeek,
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
      speciesList.add(BirdSpeciesDisplay(
        birdName: name,
        birdImageName: code ?? name,
        sightabilityPercent: ((item['peakPercent'] ?? 50) as num).toInt(),
        weekNumber: 'Week ${item['peakWeek'] ?? currentWeek}',
        ebirdSpeciesCode: code,
      ));
    }

    if (speciesList.isEmpty && nearbyResponse != null) {
      final card = nearbyResponse['card'] as Map<String, dynamic>?;
      final species = card?['species'] as List<dynamic>? ?? [];
      for (final s in species.whereType<Map<String, dynamic>>().take(15)) {
        speciesList.add(BirdSpeciesDisplay(
          birdName: (s['commonName'] ?? '').toString(),
          birdImageName: (s['imageName'] ?? s['ebird_species_code'] ?? s['commonName'] ?? '').toString(),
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
          sightabilityPercent: b.date == 'Common Here' ? 75 : (b.date == 'Look Out For' ? 50 : 25),
          ebirdSpeciesCode: b.ebirdSpeciesCode,
        ));
      }
    }

    if (speciesList.isEmpty) return null;

    final cityOnly = locationName.split(',').first.trim();
    return HotspotPrediction(
      placeName: cityOnly.isEmpty ? LocationService.defaultCity : cityOnly,
      locationDetail: locationName,
      weekNumber: 'Week $currentWeek',
      speciesCount: speciesList.length,
      distanceString: 'Nearby',
      dateRange: 'Week $currentWeek',
      terrainTag: 'Natural Area',
      seasonTag: _currentSeasonTag(),
      lat: lat,
      lon: lon,
      pinRadiusKm: 5.0,
      birdSpecies: speciesList,
    );
  }

  Future<HomeScreenData> _loadLocalFallback({
    required double lat,
    required double lon,
    required String locationName,
    required int currentWeek,
  }) async {
    try {
      final raw = await rootBundle.loadString('assets/data/home_data.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;

      final hotspots = (decoded['hotspots'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .toList();

      final spots = hotspots.take(5).map((h) {
        final presence = h['speciesPresence'] as List<dynamic>? ?? [];
        return PopularSpotUI(
          id: (h['id'] ?? h['name'] ?? '').toString(),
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
        dateRange: 'Week $currentWeek',
        terrainTag: 'Natural Area',
        seasonTag: _currentSeasonTag(),
        lat: lat,
        lon: lon,
        pinRadiusKm: 5.0,
        birdSpecies: species,
      );

      return HomeScreenData(
        areaCard: areaCard,
        upcomingBirds: upcoming,
        spots: spots,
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
