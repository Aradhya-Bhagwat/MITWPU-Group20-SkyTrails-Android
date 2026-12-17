import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Decodes raw GeoJSON (`FeatureCollection`, `Feature`, `Polygon`, or `MultiPolygon`)
/// returned by Supabase `fetch-species-range` into `flutter_map` `Polygon`s,
/// matching iOS `MKGeoJSONDecoder`.
List<Polygon> parseGeoJsonToPolygons(
  Map<String, dynamic>? geoJson, {
  Color? fillColor,
  Color? borderColor,
  double borderStrokeWidth = 1.2,
}) {
  if (geoJson == null) return const [];

  final resolvedFill = fillColor ?? Colors.teal.withValues(alpha: 0.14);
  final resolvedBorder = borderColor ?? Colors.teal.withValues(alpha: 0.45);
  final polygons = <Polygon>[];

  void addPolygonCoordinates(List<dynamic> rings) {
    if (rings.isEmpty) return;
    final outer = _ringToLatLngList(rings.first);
    if (outer.length < 3) return;
    final holes = <List<LatLng>>[];
    for (var i = 1; i < rings.length; i++) {
      final hole = _ringToLatLngList(rings[i]);
      if (hole.length >= 3) holes.add(hole);
    }
    polygons.add(Polygon(
      points: outer,
      holePointsList: holes.isEmpty ? null : holes,
      color: resolvedFill,
      borderColor: resolvedBorder,
      borderStrokeWidth: borderStrokeWidth,
    ));
  }

  void inspectGeometry(Map<String, dynamic> geom) {
    final type = (geom['type'] ?? '').toString();
    final coords = geom['coordinates'];
    if (type == 'Polygon' && coords is List) {
      addPolygonCoordinates(coords);
    } else if (type == 'MultiPolygon' && coords is List) {
      for (final poly in coords) {
        if (poly is List) addPolygonCoordinates(poly);
      }
    } else if (type == 'GeometryCollection') {
      final geoms = geom['geometries'] as List<dynamic>? ?? [];
      for (final g in geoms.whereType<Map<String, dynamic>>()) {
        inspectGeometry(g);
      }
    }
  }

  final rootType = (geoJson['type'] ?? '').toString();
  if (rootType == 'FeatureCollection') {
    final features = geoJson['features'] as List<dynamic>? ?? [];
    for (final f in features.whereType<Map<String, dynamic>>()) {
      final geom = f['geometry'];
      if (geom is Map<String, dynamic>) inspectGeometry(geom);
    }
  } else if (rootType == 'Feature') {
    final geom = geoJson['geometry'];
    if (geom is Map<String, dynamic>) inspectGeometry(geom);
  } else {
    inspectGeometry(geoJson);
  }

  return polygons;
}

List<LatLng> _ringToLatLngList(dynamic rawRing) {
  if (rawRing is! List) return const [];
  final points = <LatLng>[];
  for (final coord in rawRing) {
    if (coord is List && coord.length >= 2) {
      final lon = (coord[0] as num?)?.toDouble();
      final lat = (coord[1] as num?)?.toDouble();
      if (lat != null && lon != null && lat.abs() <= 90 && lon.abs() <= 180) {
        points.add(LatLng(lat, lon));
      }
    }
  }
  return points;
}

/// Computes bounding box center & zoom hint across polygons or trajectory points.
LatLngBounds? boundsForLatLngs(List<LatLng> points) {
  if (points.length < 2) return null;
  var minLat = points.first.latitude;
  var maxLat = points.first.latitude;
  var minLon = points.first.longitude;
  var maxLon = points.first.longitude;
  for (final p in points.skip(1)) {
    if (p.latitude < minLat) minLat = p.latitude;
    if (p.latitude > maxLat) maxLat = p.latitude;
    if (p.longitude < minLon) minLon = p.longitude;
    if (p.longitude > maxLon) maxLon = p.longitude;
  }
  if ((maxLat - minLat).abs() < 0.0001 && (maxLon - minLon).abs() < 0.0001) {
    return LatLngBounds(
      LatLng(minLat - 0.05, minLon - 0.05),
      LatLng(maxLat + 0.05, maxLon + 0.05),
    );
  }
  return LatLngBounds(LatLng(minLat, minLon), LatLng(maxLat, maxLon));
}

/// Computes the bounding-box centroid across all polygon/multipolygon coordinates
/// in [geoJson], matching iOS `HomeManager.centroidFromGeoJSON`.
LatLng? centroidFromGeoJson(Map<String, dynamic>? geoJson) {
  final polygons = parseGeoJsonToPolygons(geoJson);
  if (polygons.isEmpty) return null;

  final points = polygons.expand((p) => p.points).toList();
  if (points.isEmpty) return null;

  var minLat = points.first.latitude;
  var maxLat = points.first.latitude;
  var minLon = points.first.longitude;
  var maxLon = points.first.longitude;
  for (final p in points.skip(1)) {
    if (p.latitude < minLat) minLat = p.latitude;
    if (p.latitude > maxLat) maxLat = p.latitude;
    if (p.longitude < minLon) minLon = p.longitude;
    if (p.longitude > maxLon) maxLon = p.longitude;
  }
  return LatLng((minLat + maxLat) / 2.0, (minLon + maxLon) / 2.0);
}
