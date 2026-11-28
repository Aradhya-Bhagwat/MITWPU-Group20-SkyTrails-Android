import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/supabase_config.dart';

/// Resolves bird image keys to Supabase Storage public URLs using `bird_manifest.json`
/// in the `bird` bucket, matching iOS `ImageService.swift`.
class ImageService {
  ImageService._();
  static final ImageService instance = ImageService._();

  final Map<String, String> _manifestUrlByKey = {};
  bool _manifestLoaded = false;
  Future<void>? _loadingFuture;

  Future<void> ensureManifestLoaded() async {
    if (_manifestLoaded) return;
    _loadingFuture ??= _loadBirdManifest();
    await _loadingFuture;
  }

  Future<void> _loadBirdManifest() async {
    try {
      final url = Uri.parse(
        '${SupabaseConfig.projectUrl}/storage/v1/object/public/${SupabaseConfig.birdBucket}/bird_manifest.json',
      );
      final response = await http.get(url).timeout(const Duration(seconds: 8));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final items = decoded['items'];
          if (items is List) {
            for (final item in items) {
              if (item is Map<String, dynamic>) {
                final key = item['key']?.toString();
                final path = item['path']?.toString();
                if (key != null && path != null && key.isNotEmpty && path.isNotEmpty) {
                  final cleaned = path.startsWith('/') ? path.substring(1) : path;
                  final publicUrl =
                      '${SupabaseConfig.projectUrl}/storage/v1/object/public/${SupabaseConfig.birdBucket}/$cleaned';
                  _manifestUrlByKey[key.toLowerCase()] = publicUrl;
                }
              }
            }
          }
        }
      }
      _manifestLoaded = true;
    } catch (_) {
      _manifestLoaded = true;
    }
  }

  void registerBirdUrls(Map<String, String> urlMap) {
    for (final entry in urlMap.entries) {
      if (entry.value.isNotEmpty) {
        _manifestUrlByKey[entry.key.toLowerCase()] = entry.value;
      }
    }
  }

  String? resolveImageUrl(String? keyOrUrl) {
    if (keyOrUrl == null || keyOrUrl.isEmpty) return null;
    if (keyOrUrl == 'placeholder_bird' || keyOrUrl == 'placeholder_image') {
      return null;
    }
    if (keyOrUrl.startsWith('http://') || keyOrUrl.startsWith('https://')) {
      return keyOrUrl;
    }
    return _manifestUrlByKey[keyOrUrl.toLowerCase()];
  }
}
