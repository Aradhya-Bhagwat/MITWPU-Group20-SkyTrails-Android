import '../models/home_models.dart';

/// A single `(gridId, weekNumber, weight)` row sampled from Supabase `regional_trends`.
class WeeklyGridSample {
  final String gridId;
  final int weekNumber;
  final double weight;

  const WeeklyGridSample({
    required this.gridId,
    required this.weekNumber,
    required this.weight,
  });
}

/// Pure coordinate/path helpers for synthesizing species trajectories from ML
/// abundance grids and week ranges, matching iOS `DynamicMigrationPathBuilder`.
class DynamicMigrationPathBuilder {
  DynamicMigrationPathBuilder._();

  /// Parses a `"<latSW>_<lonSW>"` 0.5-degree grid ID to its cell center `(latSW + 0.25, lonSW + 0.25)`.
  static ({double lat, double lon})? parseGridCenter(String gridId) {
    final parts = gridId.split('_');
    if (parts.length != 2) return null;
    final latSW = double.tryParse(parts[0].trim());
    final lonSW = double.tryParse(parts[1].trim());
    if (latSW == null || lonSW == null || !latSW.isFinite || !lonSW.isFinite) {
      return null;
    }
    return (lat: latSW + 0.25, lon: lonSW + 0.25);
  }

  /// Preserves order, deduplicates, and retains valid week numbers `1..53`.
  static List<int> deduplicatedWeeks(List<int> weeks) {
    final seen = <int>{};
    final result = <int>[];
    for (final week in weeks) {
      if (week >= 1 && week <= 53 && seen.add(week)) {
        result.add(week);
      }
    }
    return result;
  }

  /// Computes abundance-weighted weekly centroids ordered chronologically along [orderedWeeks].
  static List<MigrationTrajectoryPoint> buildTrajectory({
    required List<WeeklyGridSample> samples,
    required List<int> orderedWeeks,
    String species = '',
  }) {
    final targetWeeks = deduplicatedWeeks(orderedWeeks);
    if (samples.isEmpty || targetWeeks.isEmpty) return const [];

    final groupedByWeek =
        <int, List<({double lat, double lon, double weight})>>{};
    for (final sample in samples) {
      final center = parseGridCenter(sample.gridId);
      if (center == null || sample.weight <= 0) continue;
      groupedByWeek
          .putIfAbsent(sample.weekNumber, () => [])
          .add((lat: center.lat, lon: center.lon, weight: sample.weight));
    }

    final sightings = <MigrationTrajectoryPoint>[];
    for (final week in targetWeeks) {
      final entries = groupedByWeek[week];
      if (entries == null || entries.isEmpty) continue;

      var totalWeight = 0.0;
      var weightedLat = 0.0;
      var weightedLon = 0.0;
      for (final entry in entries) {
        totalWeight += entry.weight;
        weightedLat += entry.lat * entry.weight;
        weightedLon += entry.lon * entry.weight;
      }
      if (totalWeight <= 0) continue;

      sightings.add(
        MigrationTrajectoryPoint(
          lat: weightedLat / totalWeight,
          lon: weightedLon / totalWeight,
          week: week,
          month: monthNameForWeek(week),
          location: 'Week $week Centroid',
          species: species,
        ),
      );
    }
    return sightings;
  }

  /// Expands sparse week selections (`< 4` weeks) into evenly spaced seasonal
  /// anchor weeks starting from [startWeek], preserving chronological start order.
  static List<int> seasonalSampleWeeks({
    required int startWeek,
    required List<int> selectedWeeks,
    int maxCount = 8,
  }) {
    final cleanSelected = deduplicatedWeeks(selectedWeeks);
    if (cleanSelected.length >= 4) {
      if (cleanSelected.length <= maxCount) {
        return cleanSelected;
      }
      final step = (cleanSelected.length - 1) / (maxCount - 1);
      return deduplicatedWeeks(
        List.generate(
          maxCount,
          (i) => cleanSelected[(i * step).round()],
        ),
      );
    }

    final safeStart = (startWeek >= 1 && startWeek <= 52) ? startWeek : 1;
    final anchors = List.generate(maxCount, (index) {
      final offset = (index * (52.0 / maxCount)).floor();
      return ((safeStart - 1 + offset) % 52) + 1;
    });
    return deduplicatedWeeks([...cleanSelected, ...anchors]);
  }

  /// Returns true when [sightings] contains at least 2 distinct coordinates.
  static bool hasDistinctRoute(List<MigrationTrajectoryPoint> sightings) {
    if (sightings.length < 2) return false;
    final first = sightings.first;
    return sightings.skip(1).any(
          (pt) =>
              (pt.lat - first.lat).abs() > 0.001 ||
              (pt.lon - first.lon).abs() > 0.001,
        );
  }

  static String monthNameForWeek(int week) {
    final monthIndex = (((week - 1) * 12) / 52).floor().clamp(0, 11);
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return months[monthIndex];
  }
}
