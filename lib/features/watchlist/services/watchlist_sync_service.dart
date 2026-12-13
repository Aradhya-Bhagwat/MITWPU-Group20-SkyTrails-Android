import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../models/watchlist_models.dart';
import 'watchlist_database.dart';

/// Bi-directional Supabase sync for Watchlists, Entries, Rules, Shares, and Photos,
/// matching iOS `InitialSyncService.swift` and `BackgroundSyncAgent.swift`.
class WatchlistSyncService {
  WatchlistSyncService._();
  static final WatchlistSyncService instance = WatchlistSyncService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<void> pullUserWatchlists(String userId) async {
    try {
      final db = await WatchlistDatabase.instance.database;

      // 1. Owned watchlists
      final ownedRows = await _client
          .from('watchlists')
          .select('*')
          .eq('user_id', userId)
          .isFilter('deleted_at', null);

      // 2. Shared watchlist IDs
      final shareRows = await _client
          .from('watchlist_shares')
          .select('*')
          .eq('user_id', userId)
          .isFilter('deleted_at', null);

      final sharedIds = shareRows
          .map((r) => r['watchlist_id']?.toString())
          .whereType<String>()
          .toSet();

      final ownedIds = ownedRows
          .map((r) => r['watchlist_id']?.toString())
          .whereType<String>()
          .toSet();

      final missingSharedIds = sharedIds.difference(ownedIds).toList();
      List<dynamic> sharedWatchlistRows = [];
      if (missingSharedIds.isNotEmpty) {
        sharedWatchlistRows = await _client
            .from('watchlists')
            .select('*')
            .inFilter('watchlist_id', missingSharedIds)
            .isFilter('deleted_at', null);
      }

      final allWatchlists = [...ownedRows, ...sharedWatchlistRows];
      final allIds = allWatchlists
          .map((r) => r['watchlist_id']?.toString())
          .whereType<String>()
          .toList();

      final batch = db.batch();
      for (final row in allWatchlists) {
        final map = Map<String, dynamic>.from(row as Map);
        map['sync_status'] = SyncStatus.synced.rawValue;
        final model = WatchlistModel.fromMap(map);
        batch.insert(
          'watchlists',
          model.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      if (allIds.isNotEmpty) {
        final entries = await _client
            .from('watchlist_entries')
            .select('*')
            .inFilter('watchlist_id', allIds)
            .isFilter('deleted_at', null);

        final entryIds = <String>[];
        for (final row in entries) {
          final map = Map<String, dynamic>.from(row as Map);
          map['sync_status'] = SyncStatus.synced.rawValue;
          final model = WatchlistEntryModel.fromMap(map);
          entryIds.add(model.id);
          batch.insert(
            'watchlist_entries',
            model.toDbMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        final rules = await _client
            .from('watchlist_rules')
            .select('*')
            .inFilter('watchlist_id', allIds)
            .isFilter('deleted_at', null);

        for (final row in rules) {
          final map = Map<String, dynamic>.from(row as Map);
          map['sync_status'] = SyncStatus.synced.rawValue;
          final model = WatchlistRuleModel.fromMap(map);
          batch.insert(
            'watchlist_rules',
            model.toDbMap(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }

        if (entryIds.isNotEmpty) {
          final photos = await _client
              .from('observed_bird_photos')
              .select('*')
              .inFilter('watchlist_entry_id', entryIds);

          for (final row in photos) {
            final map = Map<String, dynamic>.from(row as Map);
            map['sync_status'] = SyncStatus.synced.rawValue;
            final model = ObservedBirdPhotoModel.fromMap(map);
            batch.insert(
              'observed_bird_photos',
              model.toDbMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      await batch.commit(noResult: true);
    } catch (e) {
      debugPrint('WatchlistSyncService.pullUserWatchlists error: $e');
    }
  }

  Future<void> pushWatchlist(WatchlistModel watchlist) async {
    try {
      await _client
          .from('watchlists')
          .upsert(watchlist.toSupabaseRow(), onConflict: 'watchlist_id');
      final db = await WatchlistDatabase.instance.database;
      await db.update(
        'watchlists',
        {
          'sync_status': SyncStatus.synced.rawValue,
          'last_synced_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'watchlist_id = ?',
        whereArgs: [watchlist.watchlistId],
      );
    } catch (e) {
      debugPrint('WatchlistSyncService.pushWatchlist error: $e');
    }
  }

  Future<void> deleteWatchlistRemote(String watchlistId) async {
    try {
      await _client
          .from('watchlists')
          .delete()
          .eq('watchlist_id', watchlistId);
    } catch (e) {
      debugPrint('WatchlistSyncService.deleteWatchlistRemote error: $e');
    }
  }

  Future<void> pushEntry(WatchlistEntryModel entry) async {
    try {
      await _client
          .from('watchlist_entries')
          .upsert(entry.toSupabaseRow(), onConflict: 'watchlist_entry_id');
      final db = await WatchlistDatabase.instance.database;
      await db.update(
        'watchlist_entries',
        {
          'sync_status': SyncStatus.synced.rawValue,
          'last_synced_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'watchlist_entry_id = ?',
        whereArgs: [entry.id],
      );
    } catch (e) {
      debugPrint('WatchlistSyncService.pushEntry error: $e');
    }
  }

  Future<void> deleteEntryRemote(String entryId) async {
    try {
      await _client
          .from('watchlist_entries')
          .delete()
          .eq('watchlist_entry_id', entryId);
    } catch (e) {
      debugPrint('WatchlistSyncService.deleteEntryRemote error: $e');
    }
  }

  Future<void> pushRule(WatchlistRuleModel rule) async {
    try {
      await _client
          .from('watchlist_rules')
          .upsert(rule.toSupabaseRow(), onConflict: 'watchlist_rule_id');
      final db = await WatchlistDatabase.instance.database;
      await db.update(
        'watchlist_rules',
        {
          'sync_status': SyncStatus.synced.rawValue,
          'last_synced_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'watchlist_rule_id = ?',
        whereArgs: [rule.id],
      );
    } catch (e) {
      debugPrint('WatchlistSyncService.pushRule error: $e');
    }
  }

  Future<void> uploadAndPushPhoto({
    required ObservedBirdPhotoModel photo,
    required String userId,
    required String localFilePath,
  }) async {
    try {
      final file = File(localFilePath);
      String? storageUrl = photo.storageUrl;
      if (await file.exists()) {
        final normalizedUserId = userId.toLowerCase();
        final storagePath = '$normalizedUserId/${photo.imagePath}';
        await _client.storage.from('photos').upload(
              storagePath,
              file,
              fileOptions: const FileOptions(upsert: true),
            );
        storageUrl = SupabaseConfig.storageObjectUrl(
          bucket: 'photos',
          path: storagePath,
          authenticated: true,
        );
      }

      final updated = ObservedBirdPhotoModel(
        id: photo.id,
        watchlistEntryId: photo.watchlistEntryId,
        imagePath: photo.imagePath,
        storageUrl: storageUrl,
        syncStatus: SyncStatus.synced,
        lastSyncedAt: DateTime.now().toUtc(),
        rowVersion: photo.rowVersion,
        capturedAt: photo.capturedAt,
        uploadedAt: DateTime.now().toUtc(),
        createdAt: photo.createdAt,
        updatedAt: DateTime.now().toUtc(),
      );

      await _client
          .from('observed_bird_photos')
          .upsert(updated.toSupabaseRow(), onConflict: 'observed_bird_photo_id');

      final db = await WatchlistDatabase.instance.database;
      await db.update(
        'observed_bird_photos',
        updated.toDbMap(),
        where: 'observed_bird_photo_id = ?',
        whereArgs: [photo.id],
      );
    } catch (e) {
      debugPrint('WatchlistSyncService.uploadAndPushPhoto error: $e');
    }
  }
}
