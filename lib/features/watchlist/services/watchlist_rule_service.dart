import 'dart:math' as math;
import '../models/watchlist_models.dart';

/// Rule validation, matching, and entry sorting matching iOS `RuleMatchingService.swift`,
/// `WatchlistRuleService.swift`, and `WatchlistSortingService.swift`.
class WatchlistRuleService {
  WatchlistRuleService._();
  static final WatchlistRuleService instance = WatchlistRuleService._();

  String? validateRule(WatchlistRuleModel rule) {
    switch (rule.ruleType) {
      case WatchlistRuleType.location:
        final radius = rule.radiusKm ?? 0;
        if (radius <= 0 || radius > 500) {
          return 'Location radius must be between 1 and 500 km.';
        }
        if (rule.lat == null || rule.lon == null) {
          return 'Location coordinates are required.';
        }
        return null;
      case WatchlistRuleType.dateRange:
        if (rule.startDate == null || rule.endDate == null) {
          return 'Start and end dates are required.';
        }
        if (!rule.endDate!.isAfter(rule.startDate!) &&
            !_isSameDay(rule.endDate!, rule.startDate!)) {
          return 'End date must be on or after start date.';
        }
        return null;
      case WatchlistRuleType.speciesFamily:
        if (rule.shapeId == null || rule.shapeId!.isEmpty) {
          return 'Bird shape selection is required.';
        }
        return null;
      case WatchlistRuleType.migrationPattern:
        if (rule.patternKey == null || rule.patternKey!.isEmpty) {
          return 'Migration pattern key is required.';
        }
        return null;
    }
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool matchesRule({
    required BirdModel bird,
    required WatchlistRuleModel rule,
    double? lat,
    double? lon,
    DateTime? observationDate,
  }) {
    if (!rule.isActive || rule.deletedAt != null) return false;
    switch (rule.ruleType) {
      case WatchlistRuleType.speciesFamily:
        return bird.shapeId != null && bird.shapeId == rule.shapeId;
      case WatchlistRuleType.location:
        if (lat == null || lon == null || rule.lat == null || rule.lon == null) {
          return false;
        }
        final distKm = _haversineKm(rule.lat!, rule.lon!, lat, lon);
        return distKm <= (rule.radiusKm ?? 25.0);
      case WatchlistRuleType.dateRange:
        if (rule.startDate == null || rule.endDate == null) return false;
        if (observationDate != null) {
          return !observationDate.isBefore(rule.startDate!) &&
              !observationDate.isAfter(rule.endDate!);
        }
        // Fallback: check validMonths overlap
        if (bird.validMonths.isEmpty) return false;
        final startM = rule.startDate!.month;
        final endM = rule.endDate!.month;
        return bird.validMonths.any((m) {
          if (startM <= endM) return m >= startM && m <= endM;
          return m >= startM || m <= endM;
        });
      case WatchlistRuleType.migrationPattern:
        return bird.migrationStrategy == rule.patternKey;
    }
  }

  bool matchesAnyRule({
    required BirdModel bird,
    required List<WatchlistRuleModel> rules,
    double? lat,
    double? lon,
    DateTime? observationDate,
  }) {
    for (final rule in rules) {
      if (matchesRule(
        bird: bird,
        rule: rule,
        lat: lat,
        lon: lon,
        observationDate: observationDate,
      )) {
        return true;
      }
    }
    return false;
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  double _deg2rad(double deg) => deg * (math.pi / 180.0);

  List<WatchlistEntryModel> sortEntries(
    List<WatchlistEntryModel> entries,
    SmartWatchlistSortOption option,
  ) {
    final copy = List<WatchlistEntryModel>.from(entries);
    switch (option) {
      case SmartWatchlistSortOption.nameAZ:
        copy.sort((a, b) => a.displayName
            .toLowerCase()
            .compareTo(b.displayName.toLowerCase()));
        break;
      case SmartWatchlistSortOption.nameZA:
        copy.sort((a, b) => b.displayName
            .toLowerCase()
            .compareTo(a.displayName.toLowerCase()));
        break;
      case SmartWatchlistSortOption.newestFirst:
        copy.sort((a, b) => b.addedDate.compareTo(a.addedDate));
        break;
      case SmartWatchlistSortOption.month:
        copy.sort((a, b) => _monthValue(a).compareTo(_monthValue(b)));
        break;
      case SmartWatchlistSortOption.startDate:
        final future = DateTime.utc(2999);
        copy.sort((a, b) => (a.toObserveStartDate ?? a.observationDate ?? future)
            .compareTo(b.toObserveStartDate ?? b.observationDate ?? future));
        break;
      case SmartWatchlistSortOption.endDate:
        final future = DateTime.utc(2999);
        copy.sort((a, b) => (a.toObserveEndDate ?? a.observationDate ?? future)
            .compareTo(b.toObserveEndDate ?? b.observationDate ?? future));
        break;
      case SmartWatchlistSortOption.rarity:
        copy.sort((a, b) => _rarityRank(a).compareTo(_rarityRank(b)));
        break;
    }
    return copy;
  }

  int _monthValue(WatchlistEntryModel entry) {
    if (entry.observationDate != null) return entry.observationDate!.month;
    if (entry.toObserveStartDate != null) return entry.toObserveStartDate!.month;
    final months = entry.bird?.validMonths ?? [];
    if (months.isNotEmpty) {
      final sorted = List<int>.from(months)..sort();
      return sorted.first;
    }
    return 13;
  }

  int _rarityRank(WatchlistEntryModel entry) {
    final status = entry.bird?.conservationStatus?.toLowerCase() ?? '';
    switch (status) {
      case 'critically endangered':
        return 0;
      case 'endangered':
        return 1;
      case 'vulnerable':
        return 2;
      case 'near threatened':
        return 3;
      case 'least concern':
        return 4;
      default:
        return 5;
    }
  }
}
