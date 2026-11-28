import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/supabase_config.dart';

/// Fetches Identification asset manifests from Supabase Storage buckets
/// (`identification-assets` and `identification-shapes`), matching iOS `ImageService.swift`.
class IdentificationImageService {
  IdentificationImageService._();
  static final IdentificationImageService instance = IdentificationImageService._();

  final Map<String, String> _assetUrls = {};
  final Map<String, String> _shapeUrls = {};
  bool _loaded = false;
  Future<void>? _loadFuture;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loadFuture ??= _loadAllManifests();
    await _loadFuture;
  }

  Future<void> _loadAllManifests() async {
    await Future.wait([
      _loadManifest(
        bucket: 'identification-assets',
        manifestPath: 'identification_manifest.json',
        target: _assetUrls,
      ),
      _loadManifest(
        bucket: 'identification-assets',
        manifestPath: 'identification_categories_manifest.json',
        target: _assetUrls,
      ),
      _loadManifest(
        bucket: 'identification-shapes',
        manifestPath: 'identification_shapes_manifest.json',
        target: _shapeUrls,
      ),
    ]);
    _loaded = true;
  }

  Future<void> _loadManifest({
    required String bucket,
    required String manifestPath,
    required Map<String, String> target,
  }) async {
    try {
      final uri = Uri.parse(
        '${SupabaseConfig.projectUrl}/storage/v1/object/public/$bucket/$manifestPath',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final items = decoded['items'];
          if (items is List) {
            for (final item in items.whereType<Map<String, dynamic>>()) {
              final key = item['key']?.toString();
              final path = item['path']?.toString();
              if (key != null && path != null && key.isNotEmpty && path.isNotEmpty) {
                final cleaned = path.startsWith('/') ? path.substring(1) : path;
                target[key.toLowerCase()] =
                    '${SupabaseConfig.projectUrl}/storage/v1/object/public/$bucket/$cleaned';
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  String? shapeIconUrl(String shapeIconOrId) {
    return _shapeUrls[shapeIconOrId.toLowerCase()] ??
        _assetUrls[shapeIconOrId.toLowerCase()];
  }

  String? baseCanvasUrl(String shapeId) {
    final key = 'id_shape_${shapeId.toLowerCase()}_base_core';
    return _assetUrls[key] ??
        '${SupabaseConfig.projectUrl}/storage/v1/object/public/identification-assets/canvas/$shapeId/base.png';
  }

  String? variantLayerUrl({
    required String shapeId,
    required String area,
    required String variantName,
  }) {
    final normalizedArea = area.toLowerCase().replaceAll(' ', '_');
    final normalizedVar = variantName.toLowerCase().replaceAll(' ', '_');
    final key1 = '${shapeId.toLowerCase()}_${normalizedArea}_$normalizedVar';
    final key2 = 'id_shape_${shapeId.toLowerCase()}_${normalizedArea}_$normalizedVar';
    return _assetUrls[key1] ?? _assetUrls[key2];
  }
}
