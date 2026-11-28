// Domain & persistence models for the Watchlist module, matching iOS
// `WatchlistModel.swift`, `WatchlistDomainModels.swift`, and `SyncModels.swift`.

enum WatchlistType {
  custom('custom'),
  shared('shared'),
  myWatchlist('my_watchlist');

  final String rawValue;
  const WatchlistType(this.rawValue);

  static WatchlistType fromRaw(String? raw) {
    switch (raw) {
      case 'shared':
        return WatchlistType.shared;
      case 'my_watchlist':
        return WatchlistType.myWatchlist;
      default:
        return WatchlistType.custom;
    }
  }
}

enum WatchlistEntryStatus {
  toObserve('to_observe'),
  observed('observed');

  final String rawValue;
  const WatchlistEntryStatus(this.rawValue);

  static WatchlistEntryStatus fromRaw(String? raw) {
    return raw == 'observed'
        ? WatchlistEntryStatus.observed
        : WatchlistEntryStatus.toObserve;
  }
}

enum WatchlistRuleType {
  location('location'),
  dateRange('date_range'),
  speciesFamily('species_family'),
  migrationPattern('migration_pattern');

  final String rawValue;
  const WatchlistRuleType(this.rawValue);

  static WatchlistRuleType fromRaw(String? raw) {
    switch (raw) {
      case 'location':
        return WatchlistRuleType.location;
      case 'date_range':
        return WatchlistRuleType.dateRange;
      case 'migration_pattern':
        return WatchlistRuleType.migrationPattern;
      default:
        return WatchlistRuleType.speciesFamily;
    }
  }
}

enum SyncStatus {
  pendingOwner('pendingOwner'),
  pendingCreate('pendingCreate'),
  pendingUpdate('pendingUpdate'),
  pendingDelete('pendingDelete'),
  synced('synced'),
  failed('failed');

  final String rawValue;
  const SyncStatus(this.rawValue);

  static SyncStatus fromRaw(String? raw) {
    for (final val in SyncStatus.values) {
      if (val.rawValue == raw) return val;
    }
    return SyncStatus.pendingCreate;
  }
}

enum SmartWatchlistPresentationMode { myWatchlist, custom, shared, allSpecies }

enum SmartWatchlistSortOption {
  nameAZ('Name (A-Z)'),
  nameZA('Name (Z-A)'),
  newestFirst('Newest First'),
  month('Month'),
  startDate('Start Date'),
  endDate('End Date'),
  rarity('Rarity');

  final String label;
  const SmartWatchlistSortOption(this.label);
}

class BirdModel {
  final String birdId;
  final String commonName;
  final String? scientificName;
  final String staticImageName;
  final String? imageUrl;
  final String? family;
  final String? orderName;
  final String? description;
  final String? conservationStatus;
  final String? migrationStrategy;
  final String? shapeId;
  final int? sizeCategory;
  final List<int> validMonths;
  final String? ebirdSpeciesCode;

  const BirdModel({
    required this.birdId,
    required this.commonName,
    this.scientificName,
    required this.staticImageName,
    this.imageUrl,
    this.family,
    this.orderName,
    this.description,
    this.conservationStatus,
    this.migrationStrategy,
    this.shapeId,
    this.sizeCategory,
    this.validMonths = const [],
    this.ebirdSpeciesCode,
  });

  factory BirdModel.fromMap(Map<String, dynamic> map) {
    final monthsRaw = map['valid_months'];
    final months = <int>[];
    if (monthsRaw is List) {
      for (final m in monthsRaw) {
        if (m is num) months.add(m.toInt());
      }
    } else if (monthsRaw is String && monthsRaw.isNotEmpty) {
      for (final part in monthsRaw.replaceAll('[', '').replaceAll(']', '').split(',')) {
        final parsed = int.tryParse(part.trim());
        if (parsed != null) months.add(parsed);
      }
    }

    return BirdModel(
      birdId: (map['bird_id'] ?? map['id'] ?? '').toString(),
      commonName: (map['common_name'] ?? map['commonName'] ?? 'Unknown').toString(),
      scientificName: (map['scientific_name'] ?? map['scientificName'])?.toString(),
      staticImageName: (map['static_image_name'] ?? map['staticImageName'] ?? '').toString(),
      imageUrl: (map['image_url'] ?? map['imageUrl'])?.toString(),
      family: map['family']?.toString(),
      orderName: (map['order_name'] ?? map['orderName'])?.toString(),
      description: (map['description'] ?? map['descriptionText'])?.toString(),
      conservationStatus: (map['conservation_status'] ?? map['conservationStatus'])?.toString(),
      migrationStrategy: (map['migration_strategy'] ?? map['migrationStrategy'])?.toString(),
      shapeId: (map['shape_id'] ?? map['shapeId'])?.toString(),
      sizeCategory: (map['size_category'] as num?)?.toInt(),
      validMonths: months,
      ebirdSpeciesCode: (map['species_code'] ?? map['ebird_species_code'])?.toString(),
    );
  }

  Map<String, dynamic> toDbMap() => {
        'bird_id': birdId,
        'common_name': commonName,
        'scientific_name': scientificName,
        'static_image_name': staticImageName,
        'image_url': imageUrl,
        'family': family,
        'order_name': orderName,
        'description': description,
        'conservation_status': conservationStatus,
        'migration_strategy': migrationStrategy,
        'shape_id': shapeId,
        'size_category': sizeCategory,
        'valid_months': validMonths.join(','),
        'ebird_species_code': ebirdSpeciesCode,
      };
}

class BirdShapeModel {
  final String birdShapeId;
  final String name;
  final String? icon;

  const BirdShapeModel({
    required this.birdShapeId,
    required this.name,
    this.icon,
  });

  factory BirdShapeModel.fromMap(Map<String, dynamic> map) => BirdShapeModel(
        birdShapeId: (map['bird_shape_id'] ?? map['id'] ?? '').toString(),
        name: (map['name'] ?? '').toString(),
        icon: (map['icon'] ?? map['icon_url'])?.toString(),
      );

  Map<String, dynamic> toDbMap() => {
        'bird_shape_id': birdShapeId,
        'name': name,
        'icon': icon,
      };
}

class WatchlistModel {
  final String watchlistId;
  final String? userId;
  final WatchlistType type;
  final String title;
  final String? location;
  final String? locationDisplayName;
  final DateTime? startDate;
  final DateTime? endDate;
  final int observedCount;
  final int speciesCount;
  final String? coverImagePath;
  final SyncStatus syncStatus;
  final DateTime? lastSyncedAt;
  final int rowVersion;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const WatchlistModel({
    required this.watchlistId,
    this.userId,
    required this.type,
    required this.title,
    this.location,
    this.locationDisplayName,
    this.startDate,
    this.endDate,
    this.observedCount = 0,
    this.speciesCount = 0,
    this.coverImagePath,
    this.syncStatus = SyncStatus.pendingCreate,
    this.lastSyncedAt,
    this.rowVersion = 0,
    required this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  factory WatchlistModel.fromMap(Map<String, dynamic> map) => WatchlistModel(
        watchlistId: (map['watchlist_id'] ?? '').toString(),
        userId: map['user_id']?.toString(),
        type: WatchlistType.fromRaw(map['type']?.toString()),
        title: (map['title'] ?? 'Watchlist').toString(),
        location: map['location']?.toString(),
        locationDisplayName: map['location_display_name']?.toString(),
        startDate: _parseDate(map['start_date']),
        endDate: _parseDate(map['end_date']),
        observedCount: (map['observed_count'] as num?)?.toInt() ?? 0,
        speciesCount: (map['species_count'] as num?)?.toInt() ?? 0,
        coverImagePath: map['cover_image_path']?.toString(),
        syncStatus: SyncStatus.fromRaw(map['sync_status']?.toString()),
        lastSyncedAt: _parseDate(map['last_synced_at']),
        rowVersion: (map['row_version'] as num?)?.toInt() ?? 0,
        createdAt: _parseDate(map['created_at']) ?? DateTime.now().toUtc(),
        updatedAt: _parseDate(map['updated_at']),
        deletedAt: _parseDate(map['deleted_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'watchlist_id': watchlistId,
        'user_id': userId,
        'type': type.rawValue,
        'title': title,
        'location': location,
        'location_display_name': locationDisplayName,
        'start_date': startDate?.toUtc().toIso8601String(),
        'end_date': endDate?.toUtc().toIso8601String(),
        'observed_count': observedCount,
        'species_count': speciesCount,
        'cover_image_path': coverImagePath,
        'sync_status': syncStatus.rawValue,
        'last_synced_at': lastSyncedAt?.toUtc().toIso8601String(),
        'row_version': rowVersion,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt?.toUtc().toIso8601String(),
        'deleted_at': deletedAt?.toUtc().toIso8601String(),
      };

  Map<String, dynamic> toSupabaseRow() => {
        'watchlist_id': watchlistId,
        'user_id': userId,
        'type': type.rawValue,
        'title': title,
        'location': location,
        'location_display_name': locationDisplayName,
        'start_date': startDate?.toUtc().toIso8601String(),
        'end_date': endDate?.toUtc().toIso8601String(),
        'observed_count': observedCount,
        'species_count': speciesCount,
        'cover_image_path': coverImagePath,
        'row_version': rowVersion,
        'last_synced_at': lastSyncedAt?.toUtc().toIso8601String(),
        'deleted_at': deletedAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
      };
}

class WatchlistEntryModel {
  final String id;
  final String watchlistId;
  final String? birdId;
  final BirdModel? bird;
  final String? nickname;
  final WatchlistEntryStatus status;
  final String? notes;
  final DateTime addedDate;
  final DateTime? observationDate;
  final DateTime? toObserveStartDate;
  final DateTime? toObserveEndDate;
  final String? observedBy;
  final String? observedByUserId;
  final double? lat;
  final double? lon;
  final String? locationDisplayName;
  final int priority;
  final bool notifyUpcoming;
  final SyncStatus syncStatus;
  final DateTime? lastSyncedAt;
  final int rowVersion;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final List<ObservedBirdPhotoModel> photos;

  const WatchlistEntryModel({
    required this.id,
    required this.watchlistId,
    this.birdId,
    this.bird,
    this.nickname,
    required this.status,
    this.notes,
    required this.addedDate,
    this.observationDate,
    this.toObserveStartDate,
    this.toObserveEndDate,
    this.observedBy,
    this.observedByUserId,
    this.lat,
    this.lon,
    this.locationDisplayName,
    this.priority = 0,
    this.notifyUpcoming = false,
    this.syncStatus = SyncStatus.pendingCreate,
    this.lastSyncedAt,
    this.rowVersion = 0,
    required this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.photos = const [],
  });

  bool get isObserved => status == WatchlistEntryStatus.observed;

  String get displayName => nickname?.isNotEmpty == true
      ? nickname!
      : (bird?.commonName ?? 'Unknown Bird');

  factory WatchlistEntryModel.fromMap(
    Map<String, dynamic> map, {
    BirdModel? bird,
    List<ObservedBirdPhotoModel> photos = const [],
  }) {
    final added = _parseDate(map['added_date']) ??
        _parseDate(map['created_at']) ??
        DateTime.now().toUtc();
    return WatchlistEntryModel(
      id: (map['watchlist_entry_id'] ?? map['id'] ?? '').toString(),
      watchlistId: (map['watchlist_id'] ?? '').toString(),
      birdId: map['bird_id']?.toString(),
      bird: bird,
      nickname: map['nickname']?.toString(),
      status: WatchlistEntryStatus.fromRaw(map['status']?.toString()),
      notes: map['notes']?.toString(),
      addedDate: added,
      observationDate: _parseDate(map['observation_date']),
      toObserveStartDate: _parseDate(map['to_observe_start_date']),
      toObserveEndDate: _parseDate(map['to_observe_end_date']),
      observedBy: map['observed_by']?.toString(),
      observedByUserId: map['observed_by_user_id']?.toString(),
      lat: (map['lat'] as num?)?.toDouble(),
      lon: (map['lon'] as num?)?.toDouble(),
      locationDisplayName: map['location_display_name']?.toString(),
      priority: (map['priority'] as num?)?.toInt() ?? 0,
      notifyUpcoming: map['notify_upcoming'] == true || map['notify_upcoming'] == 1,
      syncStatus: SyncStatus.fromRaw(map['sync_status']?.toString()),
      lastSyncedAt: _parseDate(map['last_synced_at']),
      rowVersion: (map['row_version'] as num?)?.toInt() ?? 0,
      createdAt: _parseDate(map['created_at']) ?? added,
      updatedAt: _parseDate(map['updated_at']),
      deletedAt: _parseDate(map['deleted_at']),
      photos: photos,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'watchlist_entry_id': id,
        'watchlist_id': watchlistId,
        'bird_id': birdId,
        'nickname': nickname,
        'status': status.rawValue,
        'notes': notes,
        'added_date': addedDate.toUtc().toIso8601String(),
        'observation_date': observationDate?.toUtc().toIso8601String(),
        'to_observe_start_date': toObserveStartDate?.toUtc().toIso8601String(),
        'to_observe_end_date': toObserveEndDate?.toUtc().toIso8601String(),
        'observed_by': observedBy,
        'observed_by_user_id': observedByUserId,
        'lat': lat,
        'lon': lon,
        'location_display_name': locationDisplayName,
        'priority': priority,
        'notify_upcoming': notifyUpcoming ? 1 : 0,
        'sync_status': syncStatus.rawValue,
        'last_synced_at': lastSyncedAt?.toUtc().toIso8601String(),
        'row_version': rowVersion,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt?.toUtc().toIso8601String(),
        'deleted_at': deletedAt?.toUtc().toIso8601String(),
      };

  Map<String, dynamic> toSupabaseRow() => {
        'watchlist_entry_id': id,
        'watchlist_id': watchlistId,
        'bird_id': birdId,
        'nickname': nickname,
        'status': status.rawValue,
        'notes': notes,
        'added_date': addedDate.toUtc().toIso8601String(),
        'observation_date': observationDate?.toUtc().toIso8601String(),
        'to_observe_start_date': toObserveStartDate?.toUtc().toIso8601String(),
        'to_observe_end_date': toObserveEndDate?.toUtc().toIso8601String(),
        'observed_by': observedBy,
        'observed_by_user_id': observedByUserId,
        'lat': lat,
        'lon': lon,
        'location_display_name': locationDisplayName,
        'priority': priority,
        'notify_upcoming': notifyUpcoming,
        'row_version': rowVersion,
        'last_synced_at': lastSyncedAt?.toUtc().toIso8601String(),
        'deleted_at': deletedAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
      };
}

class WatchlistRuleModel {
  final String id;
  final String watchlistId;
  final WatchlistRuleType ruleType;
  final double? lat;
  final double? lon;
  final double? radiusKm;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? shapeId;
  final String? patternKey;
  final bool isActive;
  final int priority;
  final SyncStatus syncStatus;
  final DateTime? lastSyncedAt;
  final int rowVersion;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  const WatchlistRuleModel({
    required this.id,
    required this.watchlistId,
    required this.ruleType,
    this.lat,
    this.lon,
    this.radiusKm,
    this.startDate,
    this.endDate,
    this.shapeId,
    this.patternKey,
    this.isActive = true,
    this.priority = 0,
    this.syncStatus = SyncStatus.pendingCreate,
    this.lastSyncedAt,
    this.rowVersion = 0,
    required this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  factory WatchlistRuleModel.fromMap(Map<String, dynamic> map) =>
      WatchlistRuleModel(
        id: (map['watchlist_rule_id'] ?? map['id'] ?? '').toString(),
        watchlistId: (map['watchlist_id'] ?? '').toString(),
        ruleType: WatchlistRuleType.fromRaw(map['rule_type']?.toString()),
        lat: (map['lat'] as num?)?.toDouble(),
        lon: (map['lon'] as num?)?.toDouble(),
        radiusKm: (map['radius_km'] as num?)?.toDouble(),
        startDate: _parseDate(map['start_date']),
        endDate: _parseDate(map['end_date']),
        shapeId: map['shape_id']?.toString(),
        patternKey: map['pattern_key']?.toString(),
        isActive: map['is_active'] == null
            ? true
            : (map['is_active'] == true || map['is_active'] == 1),
        priority: (map['priority'] as num?)?.toInt() ?? 0,
        syncStatus: SyncStatus.fromRaw(map['sync_status']?.toString()),
        lastSyncedAt: _parseDate(map['last_synced_at']),
        rowVersion: (map['row_version'] as num?)?.toInt() ?? 0,
        createdAt: _parseDate(map['created_at']) ?? DateTime.now().toUtc(),
        updatedAt: _parseDate(map['updated_at']),
        deletedAt: _parseDate(map['deleted_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'watchlist_rule_id': id,
        'watchlist_id': watchlistId,
        'rule_type': ruleType.rawValue,
        'lat': lat,
        'lon': lon,
        'radius_km': radiusKm,
        'start_date': startDate?.toUtc().toIso8601String(),
        'end_date': endDate?.toUtc().toIso8601String(),
        'shape_id': shapeId,
        'pattern_key': patternKey,
        'is_active': isActive ? 1 : 0,
        'priority': priority,
        'sync_status': syncStatus.rawValue,
        'last_synced_at': lastSyncedAt?.toUtc().toIso8601String(),
        'row_version': rowVersion,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt?.toUtc().toIso8601String(),
        'deleted_at': deletedAt?.toUtc().toIso8601String(),
      };

  Map<String, dynamic> toSupabaseRow() => {
        'watchlist_rule_id': id,
        'watchlist_id': watchlistId,
        'rule_type': ruleType.rawValue,
        'lat': lat,
        'lon': lon,
        'radius_km': radiusKm,
        'start_date': startDate?.toUtc().toIso8601String(),
        'end_date': endDate?.toUtc().toIso8601String(),
        'shape_id': shapeId,
        'pattern_key': patternKey,
        'is_active': isActive,
        'priority': priority,
        'row_version': rowVersion,
        'last_synced_at': lastSyncedAt?.toUtc().toIso8601String(),
        'deleted_at': deletedAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
      };
}

class ObservedBirdPhotoModel {
  final String id;
  final String watchlistEntryId;
  final String imagePath;
  final String? storageUrl;
  final SyncStatus syncStatus;
  final DateTime? lastSyncedAt;
  final int rowVersion;
  final DateTime? capturedAt;
  final DateTime uploadedAt;
  final DateTime createdAt;
  final DateTime? updatedAt;

  const ObservedBirdPhotoModel({
    required this.id,
    required this.watchlistEntryId,
    required this.imagePath,
    this.storageUrl,
    this.syncStatus = SyncStatus.pendingCreate,
    this.lastSyncedAt,
    this.rowVersion = 0,
    this.capturedAt,
    required this.uploadedAt,
    required this.createdAt,
    this.updatedAt,
  });

  factory ObservedBirdPhotoModel.fromMap(Map<String, dynamic> map) =>
      ObservedBirdPhotoModel(
        id: (map['observed_bird_photo_id'] ?? map['id'] ?? '').toString(),
        watchlistEntryId: (map['watchlist_entry_id'] ?? '').toString(),
        imagePath: (map['image_path'] ?? '').toString(),
        storageUrl: map['storage_url']?.toString(),
        syncStatus: SyncStatus.fromRaw(map['sync_status']?.toString()),
        lastSyncedAt: _parseDate(map['last_synced_at']),
        rowVersion: (map['row_version'] as num?)?.toInt() ?? 0,
        capturedAt: _parseDate(map['captured_at']),
        uploadedAt: _parseDate(map['uploaded_at']) ?? DateTime.now().toUtc(),
        createdAt: _parseDate(map['created_at']) ?? DateTime.now().toUtc(),
        updatedAt: _parseDate(map['updated_at']),
      );

  Map<String, dynamic> toDbMap() => {
        'observed_bird_photo_id': id,
        'watchlist_entry_id': watchlistEntryId,
        'image_path': imagePath,
        'storage_url': storageUrl,
        'sync_status': syncStatus.rawValue,
        'last_synced_at': lastSyncedAt?.toUtc().toIso8601String(),
        'row_version': rowVersion,
        'captured_at': capturedAt?.toUtc().toIso8601String(),
        'uploaded_at': uploadedAt.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt?.toUtc().toIso8601String(),
      };

  Map<String, dynamic> toSupabaseRow() => {
        'observed_bird_photo_id': id,
        'watchlist_entry_id': watchlistEntryId,
        'image_path': imagePath,
        'storage_url': storageUrl,
        'row_version': rowVersion,
        'last_synced_at': lastSyncedAt?.toUtc().toIso8601String(),
        'captured_at': capturedAt?.toUtc().toIso8601String(),
        'uploaded_at': uploadedAt.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': (updatedAt ?? DateTime.now()).toUtc().toIso8601String(),
      };
}

class WatchlistSummaryDTO {
  final WatchlistModel watchlist;
  final int observedCount;
  final int totalCount;
  final List<String> unobservedPreviewImages;
  final List<String> observedPreviewImages;
  final String subtitle;
  final String dateText;

  const WatchlistSummaryDTO({
    required this.watchlist,
    required this.observedCount,
    required this.totalCount,
    required this.unobservedPreviewImages,
    required this.observedPreviewImages,
    required this.subtitle,
    required this.dateText,
  });

  String get id => watchlist.watchlistId;
  String get title => watchlist.title;
  WatchlistType get type => watchlist.type;
  int get unobservedCount => (totalCount - observedCount).clamp(0, totalCount);
  String? get coverImage =>
      unobservedPreviewImages.isNotEmpty
          ? unobservedPreviewImages.first
          : (observedPreviewImages.isNotEmpty
              ? observedPreviewImages.first
              : watchlist.coverImagePath);
}

class WatchlistDashboardData {
  final WatchlistSummaryDTO? myWatchlist;
  final List<WatchlistSummaryDTO> custom;
  final List<WatchlistSummaryDTO> shared;

  const WatchlistDashboardData({
    required this.myWatchlist,
    required this.custom,
    required this.shared,
  });

  bool get hasAnyCustomOrShared => custom.isNotEmpty || shared.isNotEmpty;

  bool get isMyWatchlistEmptyState {
    if (myWatchlist == null) return !hasAnyCustomOrShared;
    return myWatchlist!.totalCount == 0 && !hasAnyCustomOrShared;
  }
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}
