import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/supabase_config.dart';

/// Fetches Identification asset manifests and resolves Supabase Storage URLs
/// across `identification-assets` and `identification-shapes`, matching iOS `ImageService.swift`.
class IdentificationImageService {
  IdentificationImageService._();
  static final IdentificationImageService instance = IdentificationImageService._();

  static const Set<String> _allowedFinchDefaultAreas = {
    'beak',
    'head',
    'leg',
    'tail',
  };

  final Map<String, String> _assetPaths = {};
  final Map<String, String> _categoryPaths = {};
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
        target: _assetPaths,
        storeFullUrl: false,
      ),
      _loadManifest(
        bucket: 'identification-assets',
        manifestPath: 'identification_categories_manifest.json',
        target: _categoryPaths,
        storeFullUrl: false,
      ),
      _loadManifest(
        bucket: 'identification-shapes',
        manifestPath: 'identification_shapes_manifest.json',
        target: _shapeUrls,
        storeFullUrl: true,
      ),
    ]);
    _loaded = true;
  }

  Future<void> _loadManifest({
    required String bucket,
    required String manifestPath,
    required Map<String, String> target,
    required bool storeFullUrl,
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
          if (items is Map<String, dynamic>) {
            for (final entry in items.entries) {
              final val = entry.value;
              if (val is Map<String, dynamic>) {
                final path = val['path']?.toString();
                if (entry.key.isNotEmpty && path != null && path.isNotEmpty) {
                  final cleaned = path.startsWith('/') ? path.substring(1) : path;
                  target[entry.key.toLowerCase()] = storeFullUrl
                      ? '${SupabaseConfig.projectUrl}/storage/v1/object/public/$bucket/$cleaned'
                      : cleaned;
                }
              }
            }
          } else if (items is List) {
            for (final item in items.whereType<Map<String, dynamic>>()) {
              final key = item['key']?.toString();
              final path = item['path']?.toString();
              if (key != null && path != null && key.isNotEmpty && path.isNotEmpty) {
                final cleaned = path.startsWith('/') ? path.substring(1) : path;
                target[key.toLowerCase()] = storeFullUrl
                    ? '${SupabaseConfig.projectUrl}/storage/v1/object/public/$bucket/$cleaned'
                    : cleaned;
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  String mapShapeId(String shapeId) {
    final lower = shapeId
        .trim()
        .toLowerCase()
        .replaceAll(' ', '_')
        .replaceAll('-', '_');
    if (lower == 'passeridae_fringillidae') return 'finch';
    return lower;
  }

  String _cleanToken(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(' ', '_')
      .replaceAll('-', '_');

  String _assetCanvasUrl(String objectPath, {required String mappedShapeId}) {
    var cleaned = objectPath.startsWith('/') ? objectPath.substring(1) : objectPath;
    if (mappedShapeId.isNotEmpty) {
      final prefix = 'canvas/$mappedShapeId/';
      if (!cleaned.startsWith(prefix)) {
        cleaned = '$prefix$cleaned';
      }
    }
    return '${SupabaseConfig.projectUrl}/storage/v1/object/public/identification-assets/$cleaned';
  }

  /// Resolves top-level shape card image from Supabase `identification-shapes` bucket.
  String? shapeIconUrl(String shapeIconOrId) {
    final lower = _cleanToken(shapeIconOrId);
    if (lower.isEmpty) return null;
    final candidates = [
      lower,
      if (!lower.startsWith('id_shape_')) 'id_shape_$lower',
      if (lower == 'passeridae_fringillidae') 'id_shape_passeridae',
    ];
    for (final key in candidates) {
      if (_shapeUrls.containsKey(key)) return _shapeUrls[key];
      final assetPath = _assetPaths[key];
      if (assetPath != null) {
        return '${SupabaseConfig.projectUrl}/storage/v1/object/public/identification-shapes/$assetPath';
      }
    }
    return '${SupabaseConfig.projectUrl}/storage/v1/object/public/identification-shapes/${candidates.last}.png';
  }

  /// Resolves anatomy category icon (`id_bird_<area>`) from Supabase
  /// `identification-assets/categories/id_bird_<area>.png`.
  String? categoryIconUrl(String area) {
    final cleanArea = _cleanToken(area);
    if (cleanArea.isEmpty) return null;
    final key = 'id_bird_$cleanArea';
    final catPath = _categoryPaths[key];
    if (catPath != null) {
      return '${SupabaseConfig.projectUrl}/storage/v1/object/public/identification-assets/$catPath';
    }
    return '${SupabaseConfig.projectUrl}/storage/v1/object/public/identification-assets/categories/$key.png';
  }

  /// Resolves the main bird canvas silhouette (`id_shape_<id>_base_core.png`).
  String? baseCanvasUrl(String shapeId) {
    final mapped = mapShapeId(shapeId);
    if (mapped.isEmpty) return null;
    final key = 'id_shape_${mapped}_base_core';
    final path = _assetPaths[key] ?? '$key.png';
    return _assetCanvasUrl(path, mappedShapeId: mapped);
  }

  /// Resolves thumbnail base silhouette (`id_shape_<id>_base.png`) used to compose sidebar variant previews.
  String? thumbBaseUrl(String shapeId) {
    final mapped = mapShapeId(shapeId);
    if (mapped.isEmpty) return null;
    final key = 'id_shape_${mapped}_base';
    final path = _assetPaths[key] ?? '$key.png';
    return _assetCanvasUrl(path, mappedShapeId: mapped);
  }

  /// Resolves default unmarked anatomy layer (`id_canvas_<id>_<area>_default.png`).
  /// Matches iOS `isDisallowedDefaultProfileKey`: for finch only beak/head/leg/tail have default layers.
  String? defaultLayerUrl({
    required String shapeId,
    required String area,
  }) {
    final mapped = mapShapeId(shapeId);
    final cleanArea = _cleanToken(area);
    if (mapped.isEmpty || cleanArea.isEmpty) return null;
    if (mapped == 'finch' && !_allowedFinchDefaultAreas.contains(cleanArea)) {
      return null;
    }
    final key = 'id_canvas_${mapped}_${cleanArea}_default';
    final path = _assetPaths[key];
    if (path != null) {
      return _assetCanvasUrl(path, mappedShapeId: mapped);
    }
    if (mapped == 'finch' && _allowedFinchDefaultAreas.contains(cleanArea)) {
      return _assetCanvasUrl('$key.png', mappedShapeId: mapped);
    }
    return null;
  }

  /// Resolves highlighted color overlay for "Choose Markings" (`canvas_<id>_<area>_color.png`).
  String? fieldMarkHighlightUrl({
    required String shapeId,
    required String area,
  }) {
    final mapped = mapShapeId(shapeId);
    final cleanArea = _cleanToken(area);
    if (mapped.isEmpty || cleanArea.isEmpty) return null;
    final highlightKey = 'canvas_${mapped}_${cleanArea}_color';
    final path = _assetPaths[highlightKey] ?? '$highlightKey.png';
    return _assetCanvasUrl(path, mappedShapeId: mapped);
  }

  /// Resolves variant canvas overlay (`id_canvas_<id>_<area>_<variant>.png`) in `GUIViewController`.
  String? variantLayerUrl({
    required String shapeId,
    required String area,
    required String variantName,
  }) {
    final mapped = mapShapeId(shapeId);
    final cleanArea = _cleanToken(area);
    final cleanVar = _cleanToken(variantName);
    if (mapped.isEmpty || cleanArea.isEmpty || cleanVar.isEmpty) return null;
    final candidates = [
      'id_canvas_${mapped}_${cleanArea}_$cleanVar',
      'canvas_${mapped}_${cleanArea}_$cleanVar',
      '${mapped}_${cleanArea}_$cleanVar',
      'id_shape_${mapped}_${cleanArea}_$cleanVar',
    ];
    for (final key in candidates) {
      final path = _assetPaths[key];
      if (path != null) {
        return _assetCanvasUrl(path, mappedShapeId: mapped);
      }
    }
    return _assetCanvasUrl('${candidates.first}.png', mappedShapeId: mapped);
  }
}
