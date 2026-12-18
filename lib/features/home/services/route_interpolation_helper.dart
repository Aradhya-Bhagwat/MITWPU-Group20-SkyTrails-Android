import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

/// Result of sampling a migration route at a normalized progress `[0, 1]`.
class FlightSample {
  final LatLng coordinate;
  final List<LatLng> trailCoordinates;
  final double headingRadians;

  const FlightSample({
    required this.coordinate,
    required this.trailCoordinates,
    required this.headingRadians,
  });
}

/// Computes continuous arc-length-parameterized flight position, trail coordinates,
/// and heading angle along a route, matching iOS `RouteInterpolationHelper`.
class RouteInterpolationHelper {
  RouteInterpolationHelper._();

  static FlightSample? sample(List<LatLng> coordinates, double progress) {
    if (coordinates.isEmpty) return null;
    if (coordinates.length == 1) {
      return FlightSample(
        coordinate: coordinates.first,
        trailCoordinates: [coordinates.first],
        headingRadians: 0,
      );
    }

    final first = coordinates.first;
    final t = progress.clamp(0.0, 1.0);

    final segmentLengths = <double>[];
    var totalLength = 0.0;

    for (var i = 0; i < coordinates.length - 1; i++) {
      final a = _toMercator(coordinates[i]);
      final b = _toMercator(coordinates[i + 1]);
      final dx = b.x - a.x;
      final dy = b.y - a.y;
      final len = math.sqrt(dx * dx + dy * dy);
      segmentLengths.add(len);
      totalLength += len;
    }

    if (totalLength <= 0) {
      return FlightSample(
        coordinate: first,
        trailCoordinates: [first],
        headingRadians: 0,
      );
    }

    final targetDistance = t * totalLength;
    var accumulated = 0.0;
    final trail = <LatLng>[first];

    for (var i = 0; i < coordinates.length - 1; i++) {
      final segLen = segmentLengths[i];
      final start = coordinates[i];
      final end = coordinates[i + 1];

      if (accumulated + segLen >= targetDistance || i == coordinates.length - 2) {
        final localT = segLen > 0
            ? ((targetDistance - accumulated) / segLen).clamp(0.0, 1.0)
            : 1.0;
        final lat = start.latitude + (end.latitude - start.latitude) * localT;
        final lon = start.longitude + (end.longitude - start.longitude) * localT;
        final currentCoord = LatLng(lat, lon);
        trail.add(currentCoord);

        final p1 = _toMercator(start);
        final p2 = _toMercator(end);
        // Screen space: +x east, +y south (so north is -dy).
        final heading = math.atan2(p2.y - p1.y, p2.x - p1.x);
        return FlightSample(
          coordinate: currentCoord,
          trailCoordinates: trail,
          headingRadians: heading,
        );
      } else {
        accumulated += segLen;
        trail.add(end);
      }
    }

    return FlightSample(
      coordinate: coordinates.last,
      trailCoordinates: coordinates,
      headingRadians: 0,
    );
  }

  static double easeInOutCubic(double t) {
    final clamped = t.clamp(0.0, 1.0);
    if (clamped < 0.5) {
      return 4.0 * clamped * clamped * clamped;
    }
    return 1.0 - math.pow(-2.0 * clamped + 2.0, 3.0) / 2.0;
  }

  /// Projects WGS84 coordinates into normalized Web Mercator `(x, y)` where `+x`
  /// is east and `+y` is south (matching screen/canvas coordinates).
  static ({double x, double y}) _toMercator(LatLng point) {
    final x = (point.longitude + 180.0) / 360.0;
    final sinLat = math.sin(point.latitude.clamp(-85.0511, 85.0511) * math.pi / 180.0);
    final y = 0.5 - math.log((1.0 + sinLat) / (1.0 - sinLat)) / (4.0 * math.pi);
    return (x: x, y: y);
  }
}
