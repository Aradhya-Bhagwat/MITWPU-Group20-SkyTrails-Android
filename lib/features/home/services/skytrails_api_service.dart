import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/supabase_config.dart';

/// Calls Supabase Edge Functions and PostgREST tables for Home screen predictions,
/// matching iOS `SkyTrailsAPIService.swift`.
class SkyTrailsApiService {
  SkyTrailsApiService._();
  static final SkyTrailsApiService instance = SkyTrailsApiService._();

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
      final response = await http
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
  }) async {
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/functions/v1/get-nearby-birds',
      );
      final response = await http
          .post(
            uri,
            headers: _publicHeaders,
            body: jsonEncode({'lat': lat, 'lng': lon}),
          )
          .timeout(const Duration(seconds: 8));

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
      final response = await http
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
      final response = await http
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
      final response = await http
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

  /// Fetches bird image URLs from `GET /rest/v1/birds?select=bird_id,common_name,species_code,image_url&limit=1000`.
  Future<Map<String, String>> fetchBirdImageUrls() async {
    final map = <String, String>{};
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/rest/v1/birds'
        '?select=common_name,species_code,image_url&limit=1000',
      );
      final response = await http
          .get(uri, headers: _publicHeaders)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final rows = jsonDecode(response.body) as List<dynamic>;
        for (final row in rows) {
          if (row is Map<String, dynamic>) {
            final imageUrl = row['image_url']?.toString();
            final commonName = row['common_name']?.toString();
            final code = row['species_code']?.toString();
            if (imageUrl != null && imageUrl.isNotEmpty) {
              if (commonName != null && commonName.isNotEmpty) {
                map[commonName] = imageUrl;
              }
              if (code != null && code.isNotEmpty) {
                map[code] = imageUrl;
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('SkyTrailsApiService.fetchBirdImageUrls error: $e');
    }
    return map;
  }
}
