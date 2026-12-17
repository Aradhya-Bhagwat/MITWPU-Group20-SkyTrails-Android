import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../auth/services/user_session.dart';
import '../models/watchlist_models.dart';
import 'watchlist_database.dart';
import 'watchlist_rule_service.dart';
import 'watchlist_sync_service.dart';

class SaveEntryResult {
  final bool saved;
  final bool noMatchingWatchlists;
  final String? targetWatchlistId;

  const SaveEntryResult({
    this.saved = false,
    this.noMatchingWatchlists = false,
    this.targetWatchlistId,
  });
}

/// Central Watchlist repository coordinating local SQLite persistence,
/// smart rule matching, sorting/filtering, and Supabase cloud sync,
/// matching iOS `WatchlistManager.swift` & `WatchlistPersistenceService.swift`.
class WatchlistRepository extends ChangeNotifier {
  WatchlistRepository._();
  static final WatchlistRepository instance = WatchlistRepository._();

  static const String myWatchlistUuid = '00000000-0000-0000-0000-000000000000';
  final _uuid = const Uuid();

  String? get _currentUserId => UserSession.instance.currentUser?.userId;

  Future<void> syncWithServer() async {
    final uid = _currentUserId;
    if (uid == null) return;
    await WatchlistSyncService.instance.pullUserWatchlists(uid);
    notifyListeners();
  }

  Future<List<BirdModel>> fetchAllBirds() async {
    final db = await WatchlistDatabase.instance.database;
    final rows = await db.query('birds', orderBy: 'common_name ASC');
    return rows.map(BirdModel.fromMap).toList();
  }

  Future<List<BirdShapeModel>> fetchAllShapes() async {
    final db = await WatchlistDatabase.instance.database;
    final rows = await db.query('bird_shapes', orderBy: 'name ASC');
    return rows.map(BirdShapeModel.fromMap).toList();
  }

  Future<BirdModel?> findBirdById(String birdId) async {
    final db = await WatchlistDatabase.instance.database;
    final rows = await db.query(
      'birds',
      where: 'bird_id = ?',
      whereArgs: [birdId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return BirdModel.fromMap(rows.first);
  }

  Future<void> updateBirdSpeciesCode({
    required String birdId,
    required String speciesCode,
  }) async {
    final db = await WatchlistDatabase.instance.database;
    await db.update(
      'birds',
      {'ebird_species_code': speciesCode},
      where: 'bird_id = ?',
      whereArgs: [birdId],
    );
  }

  Future<BirdModel> findOrCreateBirdByName(String commonName) async {
    final db = await WatchlistDatabase.instance.database;
    final trimmed = commonName.trim();
    final rows = await db.query(
      'birds',
      where: 'LOWER(common_name) = ?',
      whereArgs: [trimmed.toLowerCase()],
      limit: 1,
    );
    if (rows.isNotEmpty) return BirdModel.fromMap(rows.first);

    final newBird = BirdModel(
      birdId: _uuid.v4(),
      commonName: trimmed,
      staticImageName: '',
    );
    await db.insert('birds', newBird.toDbMap());
    return newBird;
  }

  Future<List<WatchlistModel>> fetchWatchlists({WatchlistType? type}) async {
    final db = await WatchlistDatabase.instance.database;
    final uid = _currentUserId;
    final whereParts = <String>['deleted_at IS NULL'];
    final args = <Object?>[];

    if (uid != null) {
      whereParts.add('(user_id = ? OR type = ?)');
      args.addAll([uid, WatchlistType.shared.rawValue]);
    } else {
      whereParts.add('user_id IS NULL');
    }

    if (type != null) {
      whereParts.add('type = ?');
      args.add(type.rawValue);
    }

    final rows = await db.query(
      'watchlists',
      where: whereParts.join(' AND '),
      whereArgs: args,
      orderBy: 'created_at DESC',
    );
    return rows.map(WatchlistModel.fromMap).toList();
  }

  Future<WatchlistModel?> getWatchlistById(String watchlistId) async {
    final db = await WatchlistDatabase.instance.database;
    final rows = await db.query(
      'watchlists',
      where: 'watchlist_id = ? AND deleted_at IS NULL',
      whereArgs: [watchlistId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return WatchlistModel.fromMap(rows.first);
  }

  Future<List<WatchlistRuleModel>> fetchRulesForWatchlist(String watchlistId) async {
    final db = await WatchlistDatabase.instance.database;
    final rows = await db.query(
      'watchlist_rules',
      where: 'watchlist_id = ? AND deleted_at IS NULL',
      whereArgs: [watchlistId],
    );
    return rows.map(WatchlistRuleModel.fromMap).toList();
  }

  Future<List<WatchlistEntryModel>> fetchEntriesForWatchlist(String watchlistId) async {
    final db = await WatchlistDatabase.instance.database;
    final rows = await db.query(
      'watchlist_entries',
      where: 'watchlist_id = ? AND deleted_at IS NULL',
      whereArgs: [watchlistId],
      orderBy: 'added_date DESC',
    );
    return _hydrateEntries(db, rows);
  }

  Future<List<WatchlistEntryModel>> _hydrateEntries(
    Database db,
    List<Map<String, Object?>> rows,
  ) async {
    if (rows.isEmpty) return [];
    final allBirds = await fetchAllBirds();
    final birdById = {for (final b in allBirds) b.birdId: b};

    final entryIds = rows.map((r) => r['watchlist_entry_id'].toString()).toList();
    final placeholders = List.filled(entryIds.length, '?').join(',');
    final photoRows = await db.query(
      'observed_bird_photos',
      where: 'watchlist_entry_id IN ($placeholders)',
      whereArgs: entryIds,
    );

    final photosByEntry = <String, List<ObservedBirdPhotoModel>>{};
    for (final pRow in photoRows) {
      final photo = ObservedBirdPhotoModel.fromMap(pRow);
      photosByEntry.putIfAbsent(photo.watchlistEntryId, () => []).add(photo);
    }

    return rows.map((r) {
      final birdId = r['bird_id']?.toString();
      final entryId = r['watchlist_entry_id'].toString();
      return WatchlistEntryModel.fromMap(
        r,
        bird: birdId != null ? birdById[birdId] : null,
        photos: photosByEntry[entryId] ?? const [],
      );
    }).toList();
  }

  Future<WatchlistDashboardData> loadDashboardData() async {
    final allWatchlists = await fetchWatchlists();
    final customLists = <WatchlistSummaryDTO>[];
    final sharedLists = <WatchlistSummaryDTO>[];

    final allEntries = <WatchlistEntryModel>[];

    for (final wl in allWatchlists) {
      final entries = await fetchEntriesForWatchlist(wl.watchlistId);
      allEntries.addAll(entries);

      if (wl.type == WatchlistType.custom) {
        customLists.add(_buildSummaryDTO(wl, entries));
      } else if (wl.type == WatchlistType.shared) {
        sharedLists.add(_buildSummaryDTO(wl, entries));
      }
    }

    // Build virtual/aggregate "My Watchlist" summary deduplicated across user watchlists
    final myEntries = _deduplicateByBird(allEntries);
    final myObserved = myEntries.where((e) => e.isObserved).toList();
    final myUnobserved = myEntries.where((e) => !e.isObserved).toList();

    final unobservedPreviews = <String>[];
    for (final e in myUnobserved) {
      final img = _bestImageForEntry(e);
      if (img != null && !unobservedPreviews.contains(img)) {
        unobservedPreviews.add(img);
        if (unobservedPreviews.length >= 5) break;
      }
    }

    final observedPreviews = <String>[];
    for (final e in myObserved) {
      final img = _bestImageForEntry(e);
      if (img != null && !observedPreviews.contains(img)) {
        observedPreviews.add(img);
        if (observedPreviews.length >= 5) break;
      }
    }

    final myWatchlistModel = allWatchlists.firstWhere(
      (w) => w.type == WatchlistType.myWatchlist,
      orElse: () => WatchlistModel(
        watchlistId: myWatchlistUuid,
        userId: _currentUserId,
        type: WatchlistType.myWatchlist,
        title: 'My Watchlist',
        observedCount: myObserved.length,
        speciesCount: myEntries.length,
        createdAt: DateTime.now().toUtc(),
      ),
    );

    final mySummary = WatchlistSummaryDTO(
      watchlist: myWatchlistModel,
      observedCount: myObserved.length,
      totalCount: myEntries.length,
      unobservedPreviewImages: unobservedPreviews,
      observedPreviewImages: observedPreviews,
      subtitle: 'All Watchlists',
      dateText: '',
    );

    return WatchlistDashboardData(
      myWatchlist: mySummary,
      custom: customLists,
      shared: sharedLists,
    );
  }

  WatchlistSummaryDTO _buildSummaryDTO(
    WatchlistModel wl,
    List<WatchlistEntryModel> entries,
  ) {
    final observed = entries.where((e) => e.isObserved).toList();
    final unobserved = entries.where((e) => !e.isObserved).toList();

    final previews = <String>[];
    for (final e in [...observed, ...unobserved]) {
      final img = _bestImageForEntry(e);
      if (img != null && !previews.contains(img)) {
        previews.add(img);
        if (previews.length >= 5) break;
      }
    }

    String dateText = '';
    if (wl.startDate != null && wl.endDate != null) {
      dateText = '${_shortDate(wl.startDate!)} - ${_shortDate(wl.endDate!)}';
    }

    return WatchlistSummaryDTO(
      watchlist: wl,
      observedCount: observed.length,
      totalCount: entries.length,
      unobservedPreviewImages: previews,
      observedPreviewImages: observed
          .map(_bestImageForEntry)
          .whereType<String>()
          .take(5)
          .toList(),
      subtitle: wl.locationDisplayName ?? wl.location ?? 'Custom Watchlist',
      dateText: dateText,
    );
  }

  String? _bestImageForEntry(WatchlistEntryModel entry) {
    if (entry.photos.isNotEmpty) {
      final p = entry.photos.first;
      if (p.storageUrl != null && p.storageUrl!.isNotEmpty) return p.storageUrl;
      if (p.imagePath.isNotEmpty) return p.imagePath;
    }
    if (entry.bird?.imageUrl != null && entry.bird!.imageUrl!.isNotEmpty) {
      return entry.bird!.imageUrl;
    }
    if (entry.bird != null && entry.bird!.commonName.isNotEmpty) {
      return entry.bird!.commonName;
    }
    if (entry.bird?.staticImageName.isNotEmpty == true) {
      return entry.bird!.staticImageName;
    }
    return null;
  }

  List<WatchlistEntryModel> _deduplicateByBird(List<WatchlistEntryModel> entries) {
    final map = <String, WatchlistEntryModel>{};
    for (final e in entries) {
      final key = e.displayName.toLowerCase();
      final existing = map[key];
      if (existing == null || (!existing.isObserved && e.isObserved)) {
        map[key] = e;
      }
    }
    return map.values.toList();
  }

  Future<String> ensureMyWatchlistExists() async {
    final existing = await fetchWatchlists(type: WatchlistType.myWatchlist);
    if (existing.isNotEmpty) return existing.first.watchlistId;

    final now = DateTime.now().toUtc();
    final created = WatchlistModel(
      watchlistId: _uuid.v4(),
      userId: _currentUserId,
      type: WatchlistType.myWatchlist,
      title: 'My Watchlist',
      syncStatus: SyncStatus.pendingCreate,
      createdAt: now,
      updatedAt: now,
    );
    final db = await WatchlistDatabase.instance.database;
    await db.insert('watchlists', created.toDbMap());
    unawaited(WatchlistSyncService.instance.pushWatchlist(created));
    notifyListeners();
    return created.watchlistId;
  }

  Future<WatchlistModel> createOrUpdateWatchlist({
    String? watchlistId,
    required WatchlistType type,
    required String title,
    String? locationDisplayName,
    double? lat,
    double? lon,
    double? radiusKm,
    DateTime? startDate,
    DateTime? endDate,
    String? shapeId,
    required bool dateRuleEnabled,
    required bool locationRuleEnabled,
    required bool shapeRuleEnabled,
  }) async {
    final db = await WatchlistDatabase.instance.database;
    final now = DateTime.now().toUtc();
    final id = watchlistId ?? _uuid.v4();
    final existing = watchlistId != null ? await getWatchlistById(watchlistId) : null;

    final rules = <WatchlistRuleModel>[];
    if (dateRuleEnabled && startDate != null && endDate != null) {
      final rule = WatchlistRuleModel(
        id: _uuid.v4(),
        watchlistId: id,
        ruleType: WatchlistRuleType.dateRange,
        startDate: startDate,
        endDate: endDate,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      final err = WatchlistRuleService.instance.validateRule(rule);
      if (err != null) throw Exception(err);
      rules.add(rule);
    }

    if (locationRuleEnabled && lat != null && lon != null) {
      final rule = WatchlistRuleModel(
        id: _uuid.v4(),
        watchlistId: id,
        ruleType: WatchlistRuleType.location,
        lat: lat,
        lon: lon,
        radiusKm: radiusKm ?? 25.0,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      final err = WatchlistRuleService.instance.validateRule(rule);
      if (err != null) throw Exception(err);
      rules.add(rule);
    }

    if (shapeRuleEnabled && shapeId != null && shapeId.isNotEmpty) {
      final rule = WatchlistRuleModel(
        id: _uuid.v4(),
        watchlistId: id,
        ruleType: WatchlistRuleType.speciesFamily,
        shapeId: shapeId,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      );
      final err = WatchlistRuleService.instance.validateRule(rule);
      if (err != null) throw Exception(err);
      rules.add(rule);
    }

    final model = WatchlistModel(
      watchlistId: id,
      userId: existing?.userId ?? _currentUserId,
      type: type,
      title: title.trim(),
      location: locationDisplayName,
      locationDisplayName: locationDisplayName,
      startDate: startDate,
      endDate: endDate,
      observedCount: existing?.observedCount ?? 0,
      speciesCount: existing?.speciesCount ?? 0,
      coverImagePath: existing?.coverImagePath,
      syncStatus: existing == null ? SyncStatus.pendingCreate : SyncStatus.pendingUpdate,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    await db.insert(
      'watchlists',
      model.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    // Replace active rules
    await db.update(
      'watchlist_rules',
      {'deleted_at': now.toIso8601String(), 'sync_status': SyncStatus.pendingDelete.rawValue},
      where: 'watchlist_id = ?',
      whereArgs: [id],
    );
    for (final rule in rules) {
      await db.insert('watchlist_rules', rule.toDbMap());
      unawaited(WatchlistSyncService.instance.pushRule(rule));
    }

    unawaited(WatchlistSyncService.instance.pushWatchlist(model));
    await _applyRulesToWatchlist(id, rules);
    await _recalculateWatchlistStats(id);
    notifyListeners();
    return model;
  }

  Future<void> _applyRulesToWatchlist(
    String watchlistId,
    List<WatchlistRuleModel> rules,
  ) async {
    if (rules.isEmpty) return;
    final allBirds = await fetchAllBirds();
    final existingEntries = await fetchEntriesForWatchlist(watchlistId);
    final existingBirdIds = existingEntries
        .map((e) => e.birdId)
        .whereType<String>()
        .toSet();

    final db = await WatchlistDatabase.instance.database;
    final now = DateTime.now().toUtc();

    var added = 0;
    for (final bird in allBirds) {
      if (existingBirdIds.contains(bird.birdId)) continue;
      if (WatchlistRuleService.instance.matchesAnyRule(bird: bird, rules: rules)) {
        final entry = WatchlistEntryModel(
          id: _uuid.v4(),
          watchlistId: watchlistId,
          birdId: bird.birdId,
          bird: bird,
          status: WatchlistEntryStatus.toObserve,
          addedDate: now,
          createdAt: now,
          updatedAt: now,
        );
        await db.insert('watchlist_entries', entry.toDbMap());
        unawaited(WatchlistSyncService.instance.pushEntry(entry));
        added++;
        if (added >= 30) break;
      }
    }
  }

  Future<void> deleteWatchlist(String watchlistId) async {
    final db = await WatchlistDatabase.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'watchlists',
      {'deleted_at': now, 'sync_status': SyncStatus.pendingDelete.rawValue},
      where: 'watchlist_id = ?',
      whereArgs: [watchlistId],
    );
    await db.update(
      'watchlist_entries',
      {'deleted_at': now, 'sync_status': SyncStatus.pendingDelete.rawValue},
      where: 'watchlist_id = ?',
      whereArgs: [watchlistId],
    );
    unawaited(WatchlistSyncService.instance.deleteWatchlistRemote(watchlistId));
    notifyListeners();
  }

  Future<void> clearWatchlist(String watchlistId) async {
    final db = await WatchlistDatabase.instance.database;
    final entries = await fetchEntriesForWatchlist(watchlistId);
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'watchlist_entries',
      {'deleted_at': now, 'sync_status': SyncStatus.pendingDelete.rawValue},
      where: 'watchlist_id = ?',
      whereArgs: [watchlistId],
    );
    for (final e in entries) {
      unawaited(WatchlistSyncService.instance.deleteEntryRemote(e.id));
    }
    await _recalculateWatchlistStats(watchlistId);
    notifyListeners();
  }

  Future<int> clearAllPersonalWatchlists() async {
    final allWatchlists = await fetchWatchlists();
    final personal =
        allWatchlists.where((w) => w.type != WatchlistType.shared).toList();
    for (final wl in personal) {
      await clearWatchlist(wl.watchlistId);
    }
    return personal.length;
  }

  Future<int> deleteAllCustomWatchlists() async {
    final custom = await fetchWatchlists(type: WatchlistType.custom);
    for (final wl in custom) {
      await deleteWatchlist(wl.watchlistId);
    }
    return custom.length;
  }

  Future<SaveEntryResult> saveEntry({
    String? entryId,
    String? targetWatchlistId,
    required bool shouldUseRuleMatching,
    required bool asObserved,
    BirdModel? bird,
    String? customBirdName,
    DateTime? observationDate,
    DateTime? startDate,
    DateTime? endDate,
    double? lat,
    double? lon,
    String? locationDisplayName,
    String? notes,
    String? localPhotoPath,
  }) async {
    final db = await WatchlistDatabase.instance.database;
    final now = DateTime.now().toUtc();

    final resolvedBird = bird ??
        (customBirdName != null && customBirdName.trim().isNotEmpty
            ? await findOrCreateBirdByName(customBirdName)
            : null);
    if (resolvedBird == null) {
      throw Exception('Bird selection is required.');
    }

    // Updating an existing entry
    if (entryId != null) {
      final rows = await db.query(
        'watchlist_entries',
        where: 'watchlist_entry_id = ?',
        whereArgs: [entryId],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final existing = WatchlistEntryModel.fromMap(rows.first, bird: resolvedBird);
        final updated = WatchlistEntryModel(
          id: existing.id,
          watchlistId: existing.watchlistId,
          birdId: resolvedBird.birdId,
          bird: resolvedBird,
          nickname: existing.nickname,
          status: asObserved
              ? WatchlistEntryStatus.observed
              : WatchlistEntryStatus.toObserve,
          notes: notes,
          addedDate: existing.addedDate,
          observationDate: asObserved ? (observationDate ?? now) : existing.observationDate,
          toObserveStartDate: !asObserved ? startDate : existing.toObserveStartDate,
          toObserveEndDate: !asObserved ? endDate : existing.toObserveEndDate,
          observedBy: asObserved
              ? (UserSession.instance.currentUser?.name ?? existing.observedBy)
              : existing.observedBy,
          observedByUserId: asObserved ? _currentUserId : existing.observedByUserId,
          lat: lat ?? existing.lat,
          lon: lon ?? existing.lon,
          locationDisplayName: locationDisplayName ?? existing.locationDisplayName,
          priority: existing.priority,
          notifyUpcoming: existing.notifyUpcoming,
          syncStatus: SyncStatus.pendingUpdate,
          createdAt: existing.createdAt,
          updatedAt: now,
        );
        await db.insert(
          'watchlist_entries',
          updated.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        await _attachPhotoIfPresent(db, updated.id, localPhotoPath);
        unawaited(WatchlistSyncService.instance.pushEntry(updated));
        await _recalculateWatchlistStats(updated.watchlistId);
        notifyListeners();
        return SaveEntryResult(saved: true, targetWatchlistId: updated.watchlistId);
      }
    }

    // Determine target watchlists
    final destinationIds = <String>[];
    if (shouldUseRuleMatching) {
      final customLists = await fetchWatchlists(type: WatchlistType.custom);
      for (final wl in customLists) {
        final rules = await fetchRulesForWatchlist(wl.watchlistId);
        if (WatchlistRuleService.instance.matchesAnyRule(
          bird: resolvedBird,
          rules: rules,
          lat: lat,
          lon: lon,
          observationDate: asObserved ? observationDate : startDate,
        )) {
          destinationIds.add(wl.watchlistId);
        }
      }
      if (destinationIds.isEmpty) {
        return const SaveEntryResult(saved: false, noMatchingWatchlists: true);
      }
    } else {
      final wlId = targetWatchlistId ?? await ensureMyWatchlistExists();
      destinationIds.add(wlId);
    }

    for (final wlId in destinationIds) {
      final entry = WatchlistEntryModel(
        id: _uuid.v4(),
        watchlistId: wlId,
        birdId: resolvedBird.birdId,
        bird: resolvedBird,
        status: asObserved
            ? WatchlistEntryStatus.observed
            : WatchlistEntryStatus.toObserve,
        notes: notes,
        addedDate: now,
        observationDate: asObserved ? (observationDate ?? now) : null,
        toObserveStartDate: !asObserved ? startDate : null,
        toObserveEndDate: !asObserved ? endDate : null,
        observedBy: asObserved ? UserSession.instance.currentUser?.name : null,
        observedByUserId: asObserved ? _currentUserId : null,
        lat: lat,
        lon: lon,
        locationDisplayName: locationDisplayName,
        syncStatus: SyncStatus.pendingCreate,
        createdAt: now,
        updatedAt: now,
      );
      await db.insert('watchlist_entries', entry.toDbMap());
      await _attachPhotoIfPresent(db, entry.id, localPhotoPath);
      unawaited(WatchlistSyncService.instance.pushEntry(entry));
      await _recalculateWatchlistStats(wlId);
    }

    notifyListeners();
    return SaveEntryResult(saved: true, targetWatchlistId: destinationIds.first);
  }

  Future<void> _attachPhotoIfPresent(
    Database db,
    String entryId,
    String? localFilePath,
  ) async {
    if (localFilePath == null || localFilePath.isEmpty) return;
    final now = DateTime.now().toUtc();
    final filename = 'bird_photo_${_uuid.v4()}.jpg';
    final photo = ObservedBirdPhotoModel(
      id: _uuid.v4(),
      watchlistEntryId: entryId,
      imagePath: localFilePath,
      syncStatus: SyncStatus.pendingCreate,
      capturedAt: now,
      uploadedAt: now,
      createdAt: now,
      updatedAt: now,
    );
    await db.insert('observed_bird_photos', photo.toDbMap());
    final uid = _currentUserId;
    if (uid != null) {
      final remotePhoto = ObservedBirdPhotoModel(
        id: photo.id,
        watchlistEntryId: entryId,
        imagePath: filename,
        syncStatus: SyncStatus.pendingCreate,
        capturedAt: now,
        uploadedAt: now,
        createdAt: now,
        updatedAt: now,
      );
      unawaited(WatchlistSyncService.instance.uploadAndPushPhoto(
        photo: remotePhoto,
        userId: uid,
        localFilePath: localFilePath,
      ));
    }
  }

  Future<void> deleteEntry(String entryId, String watchlistId) async {
    final db = await WatchlistDatabase.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'watchlist_entries',
      {'deleted_at': now, 'sync_status': SyncStatus.pendingDelete.rawValue},
      where: 'watchlist_entry_id = ?',
      whereArgs: [entryId],
    );
    unawaited(WatchlistSyncService.instance.deleteEntryRemote(entryId));
    await _recalculateWatchlistStats(watchlistId);
    notifyListeners();
  }

  Future<void> toggleNotifyUpcoming(WatchlistEntryModel entry) async {
    final db = await WatchlistDatabase.instance.database;
    final next = !entry.notifyUpcoming;
    await db.update(
      'watchlist_entries',
      {
        'notify_upcoming': next ? 1 : 0,
        'sync_status': SyncStatus.pendingUpdate.rawValue,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'watchlist_entry_id = ?',
      whereArgs: [entry.id],
    );
    notifyListeners();
  }

  Future<void> _recalculateWatchlistStats(String watchlistId) async {
    final db = await WatchlistDatabase.instance.database;
    final entries = await fetchEntriesForWatchlist(watchlistId);
    final observedCount = entries.where((e) => e.isObserved).length;
    await db.update(
      'watchlists',
      {
        'observed_count': observedCount,
        'species_count': entries.length,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'watchlist_id = ?',
      whereArgs: [watchlistId],
    );
  }

  Future<({List<WatchlistEntryModel> entries, List<BirdModel> recommendations})>
      fetchSmartWatchlistData({
    required SmartWatchlistPresentationMode mode,
    String? watchlistId,
    int filterSegment = 0, // 0: All, 1: Observed, 2: To observe
    String searchQuery = '',
    SmartWatchlistSortOption sortOption = SmartWatchlistSortOption.nameAZ,
  }) async {
    List<WatchlistEntryModel> entries;
    if (mode == SmartWatchlistPresentationMode.myWatchlist) {
      final allLists = await fetchWatchlists();
      final combined = <WatchlistEntryModel>[];
      for (final wl in allLists) {
        combined.addAll(await fetchEntriesForWatchlist(wl.watchlistId));
      }
      entries = _deduplicateByBird(combined);
      if (entries.isEmpty) {
        final birds = await fetchAllBirds();
        return (entries: <WatchlistEntryModel>[], recommendations: birds.take(10).toList());
      }
    } else if (watchlistId != null) {
      entries = await fetchEntriesForWatchlist(watchlistId);
    } else {
      entries = [];
    }

    if (filterSegment == 1) {
      entries = entries.where((e) => e.isObserved).toList();
    } else if (filterSegment == 2) {
      entries = entries.where((e) => !e.isObserved).toList();
    }

    if (searchQuery.trim().isNotEmpty) {
      final q = searchQuery.trim().toLowerCase();
      entries = entries
          .where((e) => e.displayName.toLowerCase().contains(q))
          .toList();
    }

    entries = WatchlistRuleService.instance.sortEntries(entries, sortOption);
    return (entries: entries, recommendations: <BirdModel>[]);
  }

  /// Clears all user-owned local SQLite rows on logout or account deletion while
  /// preserving the bundled `birds` and `bird_shapes` reference tables.
  Future<void> clearLocalUserData() async {
    try {
      final db = await WatchlistDatabase.instance.database;
      final batch = db.batch();
      batch.delete('observed_bird_photos');
      batch.delete('watchlist_shares');
      batch.delete('watchlist_rules');
      batch.delete('watchlist_entries');
      batch.delete('watchlists');
      await batch.commit(noResult: true);
    } catch (_) {}
    notifyListeners();
  }

  String _shortDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}';
  }
}
