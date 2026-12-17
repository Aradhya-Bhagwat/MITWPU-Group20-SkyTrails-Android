import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/supabase_config.dart';
import '../models/home_models.dart';
import 'dynamic_migration_path_builder.dart';

/// Calls Supabase Edge Functions and PostgREST tables for Home screen predictions,
/// matching iOS `SkyTrailsAPIService.swift`.
class SkyTrailsApiService {
  SkyTrailsApiService._();
  static final SkyTrailsApiService instance = SkyTrailsApiService._();

  http.Client _httpClient = http.Client();

  @visibleForTesting
  void configureForTesting({http.Client? httpClient}) {
    _httpClient = httpClient ?? http.Client();
  }

  Map<String, String> get _publicHeaders => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
      };

  /// Snaps coordinates to the 0.5-degree grid used by `grid_hotspots` and `regional_trends`.
  String gridId(double lat, double lon) {
    final gLat = (lat / 0.5).floor() * 0.5;
    final gLon = (lon / 0.5).floor() * 0.5;
    return '${gLat.toStringAsFixed(1)}_${gLon.toStringAsFixed(1)}';
  }

  /// Calls `POST /functions/v1/fetch-weekly-trends` for the "Your Area" card.
  Future<Map<String, dynamic>?> fetchWeeklyTrends({
    required double lat,
    required double lon,
    required List<int> weekNumbers,
  }) async {
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/functions/v1/fetch-weekly-trends',
      );
      final response = await _httpClient
          .post(
            uri,
            headers: _publicHeaders,
            body: jsonEncode({
              'lat': lat,
              'lng': lon,
              'weekNumbers': weekNumbers,
            }),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchWeeklyTrends error: $e');
    }
    return null;
  }

  /// Calls `POST /functions/v1/get-nearby-birds`.
  Future<Map<String, dynamic>?> fetchNearbyBirds({
    required double lat,
    required double lon,
    String? hotspotId,
  }) async {
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/functions/v1/get-nearby-birds',
      );
      final response = await _httpClient
          .post(
            uri,
            headers: _publicHeaders,
            body: jsonEncode({
              'lat': lat,
              'lng': lon,
              if (hotspotId != null && hotspotId.isNotEmpty)
                'hotspotId': hotspotId,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchNearbyBirds error: $e');
    }
    return null;
  }

  /// Fetches `GET /rest/v1/regional_trends?grid_id=eq.<gid>&week_number=eq.<week>&limit=1`.
  Future<List<Map<String, dynamic>>> fetchRegionalTrends({
    required double lat,
    required double lon,
    required int week,
  }) async {
    try {
      final gid = gridId(lat, lon);
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/rest/v1/regional_trends'
        '?select=*&grid_id=eq.$gid&week_number=eq.$week&limit=1',
      );
      final response = await _httpClient
          .get(uri, headers: _publicHeaders)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final rows = jsonDecode(response.body) as List<dynamic>;
        if (rows.isNotEmpty) {
          final first = rows.first as Map<String, dynamic>;
          final speciesData = first['species_data'];
          if (speciesData is List) {
            return speciesData.cast<Map<String, dynamic>>();
          }
        }
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchRegionalTrends error: $e');
    }
    return [];
  }

  /// Fetches `GET /rest/v1/grid_hotspots?grid_id=eq.<gid>&limit=1`.
  Future<List<Map<String, dynamic>>> fetchGridHotspots({
    required double lat,
    required double lon,
  }) async {
    try {
      final gid = gridId(lat, lon);
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/rest/v1/grid_hotspots'
        '?select=*&grid_id=eq.$gid&limit=1',
      );
      final response = await _httpClient
          .get(uri, headers: _publicHeaders)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final rows = jsonDecode(response.body) as List<dynamic>;
        if (rows.isNotEmpty) {
          final first = rows.first as Map<String, dynamic>;
          final hotspots = first['hotspots'];
          if (hotspots is List) {
            return hotspots.cast<Map<String, dynamic>>();
          }
        }
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchGridHotspots error: $e');
    }
    return [];
  }

  /// Fetches `GET /rest/v1/hotspots_geo?select=*&limit=10`.
  Future<List<Map<String, dynamic>>> fetchHotspotsGeo() async {
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/rest/v1/hotspots_geo?select=*&limit=10',
      );
      final response = await _httpClient
          .get(uri, headers: _publicHeaders)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final rows = jsonDecode(response.body) as List<dynamic>;
        return rows.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchHotspotsGeo error: $e');
    }
    return [];
  }

  /// Fetches bird image URLs from `GET /rest/v1/birds?select=common_name,species_code,scientific_name,image_url`
  /// with pagination matching iOS `SkyTrailsAPIService.fetchBirdImageUrls()`.
  Future<Map<String, String>> fetchBirdImageUrls() async {
    final map = <String, String>{};
    const pageSize = 1000;
    var offset = 0;

    try {
      while (true) {
        final uri = Uri.parse(
          '${SupabaseConfig.projectUrl}/rest/v1/birds'
          '?select=common_name,species_code,scientific_name,image_url'
          '&limit=$pageSize&offset=$offset',
        );
        final response = await http
            .get(uri, headers: _publicHeaders)
            .timeout(const Duration(seconds: 8));

        if (response.statusCode < 200 || response.statusCode >= 300) {
          break;
        }

        final rows = jsonDecode(response.body) as List<dynamic>;
        for (final row in rows) {
          if (row is Map<String, dynamic>) {
            final imageUrl = row['image_url']?.toString().trim();
            final commonName = row['common_name']?.toString().trim();
            final code = row['species_code']?.toString().trim();
            final sciName = row['scientific_name']?.toString().trim();
            if (imageUrl != null && imageUrl.isNotEmpty) {
              if (commonName != null && commonName.isNotEmpty) {
                map[commonName] = imageUrl;
              }
              if (code != null && code.isNotEmpty) {
                map[code] = imageUrl;
              }
              if (sciName != null && sciName.isNotEmpty) {
                map[sciName] = imageUrl;
              }
            }
          }
        }

        if (rows.length < pageSize) {
          break;
        }
        offset += pageSize;
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchBirdImageUrls error: $e');
    }
    return map;
  }

  /// Calls `POST /functions/v1/fetch-location-predictions` matching iOS
  /// `SkyTrailsAPIService.fetchLocationPredictions(...)`.
  Future<Map<String, dynamic>?> fetchLocationPredictions({
    required double lat,
    required double lon,
    required int radiusKm,
    required List<int> weekNumbers,
  }) async {
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/functions/v1/fetch-location-predictions',
      );
      final response = await _httpClient
          .post(
            uri,
            headers: _publicHeaders,
            body: jsonEncode({
              'lat': lat,
              'lng': lon,
              'radiusKm': radiusKm,
              'weekNumbers': weekNumbers,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchLocationPredictions error: $e');
    }
    return null;
  }

  /// Calls `POST /functions/v1/fetch-species-range` matching iOS
  /// `SkyTrailsAPIService.fetchSpeciesRange(ebirdSpeciesCode:weekNumber:)`.
  /// Returns raw GeoJSON geometry/feature map when found, or null on 202/missing.
  Future<Map<String, dynamic>?> fetchSpeciesRange({
    required String ebirdSpeciesCode,
    required int weekNumber,
  }) async {
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/functions/v1/fetch-species-range',
      );
      final response = await _httpClient
          .post(
            uri,
            headers: _publicHeaders,
            body: jsonEncode({
              'ebirdSpeciesCode': ebirdSpeciesCode,
              'weekNumber': weekNumber,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 202) return null;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['found'] == true) {
          final geo = decoded['rangeGeoJSON'];
          if (geo is Map<String, dynamic>) return geo;
        }
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchSpeciesRange error: $e');
    }
    return null;
  }

  /// Fetches 52-week sightability scores (0..99) for a species in a grid cell,
  /// matching iOS `SkyTrailsAPIService.fetchYearlyTrends(...)`.
  Future<List<int>> fetchYearlyTrends({
    required double lat,
    required double lon,
    required String speciesCode,
  }) async {
    final result = List<int>.filled(52, 0);
    if (speciesCode.isEmpty) return result;

    try {
      final gid = Uri.encodeComponent(gridId(lat, lon));
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/rest/v1/regional_trends'
        '?select=week_number,species_data'
        '&grid_id=eq.$gid&order=week_number.asc&limit=52',
      );
      final response = await _httpClient
          .get(uri, headers: _publicHeaders)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final rows = jsonDecode(response.body);
        if (rows is List) {
          for (final row in rows) {
            if (row is! Map<String, dynamic>) continue;
            final week = (row['week_number'] as num?)?.toInt();
            if (week == null || week < 1 || week > 52) continue;
            final data = row['species_data'];
            if (data is Map<String, dynamic>) {
              final rawVal = data[speciesCode];
              double? score;
              if (rawVal is num) {
                score = rawVal.toDouble();
              } else if (rawVal is Map<String, dynamic>) {
                score = (rawVal['score'] as num?)?.toDouble();
              }
              if (score != null) {
                result[week - 1] = (score * 100).floor().clamp(0, 99);
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchYearlyTrends error: $e');
    }
    return result;
  }

  /// Calls `POST /functions/v1/get-nearby-hotspots` matching iOS
  /// `SkyTrailsAPIService.fetchLiveHotspots(...)`.
  Future<List<Map<String, dynamic>>> fetchLiveHotspots({
    required double lat,
    required double lon,
    required List<String> existingIds,
    int distKm = 40,
  }) async {
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/functions/v1/get-nearby-hotspots',
      );
      final response = await _httpClient
          .post(
            uri,
            headers: _publicHeaders,
            body: jsonEncode({
              'lat': lat,
              'lng': lon,
              'existingIds': existingIds,
              'dist': distKm,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final hotspots = decoded['hotspots'];
          if (hotspots is List) {
            return hotspots.whereType<Map<String, dynamic>>().toList();
          }
        }
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchLiveHotspots error: $e');
    }
    return [];
  }

  /// Queries `GET /rest/v1/birds?select=*` for full taxonomy and field guide info.
  Future<Map<String, dynamic>?> fetchBirdReferenceInfo({
    String? speciesCode,
    String? commonName,
  }) async {
    try {
      if (speciesCode != null && speciesCode.trim().isNotEmpty) {
        final encoded = Uri.encodeComponent(speciesCode.trim());
        final uri = Uri.parse(
          '${SupabaseConfig.projectUrl}/rest/v1/birds'
          '?select=*&species_code=eq.$encoded&limit=1',
        );
        final res = await _httpClient
            .get(uri, headers: _publicHeaders)
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final rows = jsonDecode(res.body);
          if (rows is List && rows.isNotEmpty && rows.first is Map<String, dynamic>) {
            return rows.first as Map<String, dynamic>;
          }
        }
      }

      if (commonName != null && commonName.trim().isNotEmpty) {
        final encoded = Uri.encodeComponent(commonName.trim());
        final uri = Uri.parse(
          '${SupabaseConfig.projectUrl}/rest/v1/birds'
          '?select=*&common_name=ilike.$encoded&limit=1',
        );
        final res = await _httpClient
            .get(uri, headers: _publicHeaders)
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final rows = jsonDecode(res.body);
          if (rows is List && rows.isNotEmpty && rows.first is Map<String, dynamic>) {
            return rows.first as Map<String, dynamic>;
          }
        }
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchBirdReferenceInfo error: $e');
    }
    return null;
  }

  /// Resolves a species' eBird species code from Supabase `birds` when missing on local models.
  Future<String?> fetchSpeciesCode(String commonName) async {
    final trimmed = commonName.trim();
    if (trimmed.isEmpty) return null;

    try {
      final uri = Uri.parse('${SupabaseConfig.projectUrl}/rest/v1/birds').replace(
        queryParameters: {
          'select': 'species_code',
          'common_name': 'ilike.$trimmed',
          'limit': '1',
        },
      );
      final response = await _httpClient
          .get(uri, headers: _publicHeaders)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final rows = jsonDecode(response.body);
        if (rows is List && rows.isNotEmpty && rows.first is Map<String, dynamic>) {
          final code = (rows.first as Map<String, dynamic>)['species_code']
              ?.toString()
              .trim();
          if (code != null && code.isNotEmpty) return code;
        }
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchSpeciesCode error: $e');
    }
    return null;
  }

  /// Builds an abundance-weighted spatial trajectory across [weeks] from Supabase `regional_trends`.
  Future<List<MigrationTrajectoryPoint>> fetchRegionalTrendTrajectory({
    required String speciesCode,
    required List<int> weeks,
    String commonName = '',
  }) async {
    final uniqueWeeks = DynamicMigrationPathBuilder.deduplicatedWeeks(weeks);
    if (speciesCode.trim().isEmpty || uniqueWeeks.isEmpty) return const [];

    try {
      final containsPayload = jsonEncode([{'id': speciesCode}]);
      final weekFilter = 'in.(${uniqueWeeks.join(',')})';
      final uri =
          Uri.parse('${SupabaseConfig.projectUrl}/rest/v1/regional_trends')
              .replace(
        queryParameters: {
          'select': 'grid_id,week_number,species_data',
          'week_number': weekFilter,
          'species_data': 'cs.$containsPayload',
          'limit': '300',
        },
      );

      final response = await _httpClient
          .get(uri, headers: _publicHeaders)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const [];
      }

      final rows = jsonDecode(response.body);
      if (rows is! List) return const [];

      final samples = <WeeklyGridSample>[];
      for (final row in rows.whereType<Map<String, dynamic>>()) {
        final gridId = row['grid_id']?.toString();
        final weekNumber = (row['week_number'] as num?)?.toInt();
        final speciesData = row['species_data'];
        if (gridId == null || weekNumber == null) continue;

        double? score;
        if (speciesData is List) {
          for (final item in speciesData.whereType<Map<String, dynamic>>()) {
            if (item['id']?.toString() == speciesCode ||
                item['ebird_species_code']?.toString() == speciesCode) {
              score = ((item['score'] ?? item['probability']) as num?)?.toDouble();
              break;
            }
          }
        } else if (speciesData is Map<String, dynamic>) {
          final entry = speciesData[speciesCode];
          if (entry is num) {
            score = entry.toDouble();
          } else if (entry is Map<String, dynamic>) {
            score = ((entry['score'] ?? entry['probability']) as num?)?.toDouble();
          }
        }

        if (score != null) {
          samples.add(WeeklyGridSample(
            gridId: gridId,
            weekNumber: weekNumber,
            weight: math.max(score, 0.001),
          ));
        }
      }

      return DynamicMigrationPathBuilder.buildTrajectory(
        samples: samples,
        orderedWeeks: uniqueWeeks,
        species: commonName,
      );
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchRegionalTrendTrajectory error: $e');
      return const [];
    }
  }
}
