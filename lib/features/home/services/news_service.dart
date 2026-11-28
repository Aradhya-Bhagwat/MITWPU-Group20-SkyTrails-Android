import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/home_models.dart';

/// Fetches birding news from `rest/v1/news_cache?id=eq.1` with 1-hour local cache,
/// matching iOS `NewsService.swift`.
class NewsService {
  NewsService._();
  static final NewsService instance = NewsService._();

  static const int _refreshIntervalSeconds = 60 * 60;
  static const String _cacheKey = 'cached_news_items';
  static const String _lastFetchKey = 'last_news_fetch_timestamp';
  static const int _maxNewsCount = 8;

  Future<List<NewsItem>> fetchNews() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = _loadFromCache(prefs);
    final lastFetch = prefs.getDouble(_lastFetchKey) ?? 0;
    final nowSeconds = DateTime.now().millisecondsSinceEpoch / 1000.0;

    if ((nowSeconds - lastFetch) < _refreshIntervalSeconds && cached.isNotEmpty) {
      return cached.take(_maxNewsCount).toList();
    }

    try {
      final rows = await Supabase.instance.client
          .from('news_cache')
          .select('*')
          .eq('id', 1)
          .limit(1);

      if (rows.isNotEmpty) {
        final content = rows.first['content'];
        if (content is List && content.isNotEmpty) {
          final items = content
              .whereType<Map<String, dynamic>>()
              .map(NewsItem.fromJson)
              .toList();
          if (items.isNotEmpty) {
            await _saveToCache(prefs, items);
            return items.take(_maxNewsCount).toList();
          }
        }
      }
    } catch (e) {
      debugPrint('NewsService.fetchNews failed: $e');
    }

    return cached.take(_maxNewsCount).toList();
  }

  Future<void> _saveToCache(SharedPreferences prefs, List<NewsItem> items) async {
    await prefs.setString(
      _cacheKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
    await prefs.setDouble(
      _lastFetchKey,
      DateTime.now().millisecondsSinceEpoch / 1000.0,
    );
  }

  List<NewsItem> _loadFromCache(SharedPreferences prefs) {
    final raw = prefs.getString(_cacheKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(NewsItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }
}
