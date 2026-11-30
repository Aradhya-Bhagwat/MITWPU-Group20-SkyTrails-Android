import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../features/home/services/skytrails_api_service.dart';
import '../config/supabase_config.dart';

/// Resolves bird image keys to Supabase Storage public URLs from the `bird` bucket,
/// supporting `bird_manifest.json` (map or list), `birds.image_url` table mappings,
/// and direct bucket probing matching iOS `ImageService.swift`.
class ImageService {
  ImageService._();
  static final ImageService instance = ImageService._();

  static const Duration _failedRetryDelay = Duration(minutes: 5);
  static const int _maxProbeCandidates = 32;
  static const int _probeConcurrency = 4;
  static const List<String> _imageExtensions = ['jpg', 'jpeg', 'png', 'webp'];
  static const List<String> _folderPrefixes = ['', 'birds/', 'bird/'];

  final Map<String, String> _manifestUrlByKey = {};
  final Map<String, String> _resolvedCache = {};
  final Map<String, DateTime> _failedCache = {};
  final Map<String, Future<String?>> _inFlightLookups = {};

  bool _manifestLoaded = false;
  bool _birdIndexLoaded = false;
  Future<void>? _loadingFuture;
  Future<void>? _birdIndexFuture;

  http.Client _httpClient = http.Client();
  Future<Map<String, String>> Function()? _birdUrlFetcher;

  /// Injects a custom HTTP client and/or DB fetcher for unit tests.
  @visibleForTesting
  void configureForTesting({
    http.Client? httpClient,
    Future<Map<String, String>> Function()? birdUrlFetcher,
  }) {
    _httpClient = httpClient ?? http.Client();
    _birdUrlFetcher = birdUrlFetcher;
    _manifestUrlByKey.clear();
    _resolvedCache.clear();
    _failedCache.clear();
    _inFlightLookups.clear();
    _manifestLoaded = false;
    _birdIndexLoaded = false;
    _loadingFuture = null;
    _birdIndexFuture = null;
  }

  /// Converts a bucket-relative object path or full URL into a public `bird` bucket URL.
  String toBirdBucketPublicUrl(String pathOrUrl) {
    final trimmed = pathOrUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final cleaned = trimmed.replaceFirst(RegExp(r'^/+'), '');
    return '${SupabaseConfig.projectUrl}/storage/v1/object/public/${SupabaseConfig.birdBucket}/$cleaned';
  }

  Future<void> ensureManifestLoaded() async {
    if (_manifestLoaded) return;
    _loadingFuture ??= _loadBirdManifest();
    await _loadingFuture;
  }

  /// Ensures both `bird_manifest.json` and the `birds` table `image_url` index are loaded.
  Future<void> ensureBirdIndexLoaded() async {
    if (_birdIndexLoaded) return;
    _birdIndexFuture ??= _loadBirdIndex();
    await _birdIndexFuture;
  }

  Future<void> _loadBirdIndex() async {
    await ensureManifestLoaded();
    try {
      final fetcher = _birdUrlFetcher ?? SkyTrailsApiService.instance.fetchBirdImageUrls;
      final urls = await fetcher();
      registerBirdUrls(urls);
    } catch (_) {
      // Proceed with bucket candidate probing if table lookup fails.
    }
    _birdIndexLoaded = true;
  }

  Future<void> _loadBirdManifest() async {
    try {
      final url = Uri.parse(
        '${SupabaseConfig.projectUrl}/storage/v1/object/public/${SupabaseConfig.birdBucket}/bird_manifest.json',
      );
      final response = await _httpClient.get(url).timeout(const Duration(seconds: 8));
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
                  _manifestUrlByKey[entry.key.toLowerCase()] = toBirdBucketPublicUrl(path);
                }
              }
            }
          } else if (items is List) {
            for (final item in items.whereType<Map<String, dynamic>>()) {
              final key = item['key']?.toString();
              final path = item['path']?.toString();
              if (key != null && path != null && key.isNotEmpty && path.isNotEmpty) {
                _manifestUrlByKey[key.toLowerCase()] = toBirdBucketPublicUrl(path);
              }
            }
          }
        }
      }
    } catch (_) {
      // bird_manifest.json is optional; fall back to birds table + bucket probing.
    } finally {
      _manifestLoaded = true;
    }
  }

  void registerBirdUrls(Map<String, String> urlMap) {
    for (final entry in urlMap.entries) {
      final key = entry.key.trim().toLowerCase();
      final value = entry.value.trim();
      if (key.isEmpty || value.isEmpty) continue;
      _manifestUrlByKey[key] = toBirdBucketPublicUrl(value);
    }
  }

  static bool isPlaceholderKey(String? keyOrUrl) {
    if (keyOrUrl == null) return true;
    final trimmed = keyOrUrl.trim();
    return trimmed.isEmpty ||
        trimmed == 'placeholder_bird' ||
        trimmed == 'placeholder_image';
  }

  /// Synchronous fast-path resolution from already-verified URLs, direct HTTP(S) URLs,
  /// or manifest/DB entries.
  String? resolveImageUrl(String? keyOrUrl) {
    if (isPlaceholderKey(keyOrUrl)) return null;
    final trimmed = keyOrUrl!.trim();
    final lower = trimmed.toLowerCase();
    if (_resolvedCache.containsKey(lower)) {
      return _resolvedCache[lower];
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return _manifestUrlByKey[lower];
  }

  /// Returns a cached/verified URL or direct HTTP URL immediately without probing.
  String? resolveVerifiedSync(List<String?> keys) {
    for (final raw in keys) {
      if (isPlaceholderKey(raw)) continue;
      final trimmed = raw!.trim();
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        return trimmed;
      }
      final cached = _resolvedCache[trimmed.toLowerCase()];
      if (cached != null) return cached;
    }
    return null;
  }

  /// Resolves the first reachable Supabase Storage public URL across [keys],
  /// checking registered `birds.image_url` paths first and then probing candidate
  /// filenames in the `bird` bucket concurrently (matching iOS `loadFromBirdBucket`).
  Future<String?> resolveImageUrlAsync(List<String?> keys) {
    final normalizedKeys = <String>[];
    for (final raw in keys) {
      if (isPlaceholderKey(raw)) continue;
      final trimmed = raw!.trim();
      if (!normalizedKeys.contains(trimmed)) {
        normalizedKeys.add(trimmed);
      }
    }
    if (normalizedKeys.isEmpty) return Future.value(null);

    final syncHit = resolveVerifiedSync(normalizedKeys);
    if (syncHit != null) return Future.value(syncHit);

    if (normalizedKeys.every((k) => _isRecentlyFailed(k.toLowerCase()))) {
      return Future.value(null);
    }

    final taskKey = normalizedKeys.map((k) => k.toLowerCase()).join('|');
    final existing = _inFlightLookups[taskKey];
    if (existing != null) return existing;

    final future = _performResolve(normalizedKeys).whenComplete(() {
      _inFlightLookups.remove(taskKey);
    });
    _inFlightLookups[taskKey] = future;
    return future;
  }

  Future<String?> _performResolve(List<String> keys) async {
    await ensureBirdIndexLoaded();

    // Check again in case a parallel lookup resolved it while awaiting index load.
    final syncHit = resolveVerifiedSync(keys);
    if (syncHit != null) return syncHit;

    final candidateUrls = <String>[];
    void addUrl(String url) {
      if (url.isNotEmpty && !candidateUrls.contains(url)) {
        candidateUrls.add(url);
      }
    }

    // 1. Registered manifest / DB URLs for each key
    for (final key in keys) {
      final registered = _manifestUrlByKey[key.toLowerCase()];
      if (registered != null) addUrl(registered);
    }

    // 2. Generated bird bucket paths (exact extension, snake/kebab/space variations)
    for (final key in keys) {
      if (!_shouldTryBirdBucketFallback(key)) continue;
      for (final path in candidatePathsForKey(key)) {
        addUrl(toBirdBucketPublicUrl(path));
      }
    }

    final limited = candidateUrls.take(_maxProbeCandidates).toList();
    final winner = await _probeFirstReachableUrl(limited);
    if (winner != null) {
      for (final key in keys) {
        final lower = key.toLowerCase();
        _resolvedCache[lower] = winner;
        _failedCache.remove(lower);
      }
      return winner;
    }

    final now = DateTime.now();
    for (final key in keys) {
      _failedCache[key.toLowerCase()] = now;
    }
    return null;
  }

  Future<String?> _probeFirstReachableUrl(List<String> urls) async {
    if (urls.isEmpty) return null;

    for (var i = 0; i < urls.length; i += _probeConcurrency) {
      final batch = urls.skip(i).take(_probeConcurrency).toList();
      final results = await Future.wait(
        batch.map((url) async {
          try {
            final uri = Uri.parse(url);
            final response = await _httpClient
                .head(uri, headers: {
                  'apikey': SupabaseConfig.anonKey,
                  'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
                })
                .timeout(const Duration(seconds: 6));
            if (response.statusCode >= 200 && response.statusCode < 300) {
              return url;
            }
          } catch (_) {
            // Suppress individual candidate probe errors.
          }
          return null;
        }),
      );
      for (final hit in results) {
        if (hit != null) return hit;
      }
    }
    return null;
  }

  bool _isRecentlyFailed(String lowerKey) {
    final failedAt = _failedCache[lowerKey];
    if (failedAt == null) return false;
    if (DateTime.now().difference(failedAt) < _failedRetryDelay) {
      return true;
    }
    _failedCache.remove(lowerKey);
    return false;
  }

  static bool _shouldTryBirdBucketFallback(String key) {
    final lower = key.toLowerCase();
    return !lower.startsWith('id_') &&
        !lower.startsWith('canvas_') &&
        !lower.startsWith('shape_');
  }

  /// Generates candidate object paths in the `bird` bucket matching iOS `ImageService.swift`.
  @visibleForTesting
  static List<String> candidatePathsForKey(String rawKey) {
    final key = rawKey.trim();
    if (key.isEmpty) return const [];

    final keyCandidates = <String>[];
    void addKeyCandidate(String v) {
      if (v.isNotEmpty && !keyCandidates.contains(v)) keyCandidates.add(v);
    }

    addKeyCandidate(key);
    final noApostrophe = key.replaceAll("'", '');
    addKeyCandidate(noApostrophe);
    for (final sep in const ['-', '_', ' ']) {
      addKeyCandidate(noApostrophe.replaceAll(' ', sep));
      addKeyCandidate(noApostrophe.replaceAll('-', sep));
      addKeyCandidate(noApostrophe.replaceAll('_', sep));
    }

    final baseNames = <String>[];
    void addBaseName(String name) {
      final t = name.trim();
      if (t.isNotEmpty && !baseNames.contains(t)) baseNames.add(t);
    }

    final exactPaths = <String>[];
    void addExactPath(String p) {
      final t = p.trim().replaceAll(RegExp(r'^/+|/+$'), '');
      if (t.isNotEmpty && !exactPaths.contains(t)) exactPaths.add(t);
    }

    for (final candidate in keyCandidates) {
      final dot = candidate.lastIndexOf('.');
      if (dot > 0 && dot < candidate.length - 1) {
        final ext = candidate.substring(dot + 1).toLowerCase();
        if (_imageExtensions.contains(ext)) {
          addExactPath(candidate);
          addExactPath(candidate.toLowerCase());
          final stem = candidate.substring(0, dot);
          addBaseName(stem.toLowerCase().replaceAll(' ', '_').replaceAll('-', '_'));
          addBaseName(stem.toLowerCase());
          addBaseName(stem);
        }
      }
    }

    // Prioritize lowercase snake_case (standard bucket naming), then kebab, space, and raw variants.
    final cleanedLower = noApostrophe.toLowerCase();
    addBaseName(cleanedLower.replaceAll(' ', '_').replaceAll('-', '_'));
    addBaseName(cleanedLower.replaceAll(' ', '-').replaceAll('_', '-'));
    addBaseName(cleanedLower.replaceAll('_', ' ').replaceAll('-', ' '));
    for (final candidate in keyCandidates) {
      addBaseName(candidate.toLowerCase());
      addBaseName(candidate);
    }

    final objectPaths = <String>[];
    void addObjectPath(String p) {
      if (p.isNotEmpty && !objectPaths.contains(p)) objectPaths.add(p);
    }

    // 1. Exact paths with extensions first
    for (final exact in exactPaths) {
      addObjectPath(exact);
    }
    for (final prefix in _folderPrefixes.where((p) => p.isNotEmpty)) {
      for (final exact in exactPaths) {
        addObjectPath('$prefix$exact');
      }
    }

    // 2. Bucket root with image extensions
    for (final base in baseNames) {
      for (final ext in _imageExtensions) {
        addObjectPath('$base.$ext');
      }
    }

    // 3. Subfolder layouts (`birds/`, `bird/`)
    for (final prefix in _folderPrefixes.where((p) => p.isNotEmpty)) {
      for (final base in baseNames) {
        for (final ext in _imageExtensions) {
          addObjectPath('$prefix$base.$ext');
        }
      }
    }

    return objectPaths.take(_maxProbeCandidates).toList();
  }
}
