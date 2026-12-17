import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LocationPermissionStatus {
  granted,
  serviceDisabled,
  denied,
  deniedForever,
  failed,
}

class SavedLocation {
  final String name;
  final double lat;
  final double lon;

  const SavedLocation({
    required this.name,
    required this.lat,
    required this.lon,
  });

  factory SavedLocation.fromJson(Map<String, dynamic> json) => SavedLocation(
        name: (json['name'] ?? '').toString(),
        lat: (json['lat'] as num).toDouble(),
        lon: (json['lon'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'lat': lat,
        'lon': lon,
      };
}

/// Manages GPS location, reverse geocoding, and saved location preferences,
/// matching iOS `LocationService` and `LocationPreferences`.
class LocationService extends ChangeNotifier {
  LocationService._();
  static final LocationService instance = LocationService._();

  static const double defaultLat = 18.5204;
  static const double defaultLon = 73.8567;
  static const String defaultCity = 'Pune, India';

  static const String _homeLatKey = 'home_location_lat';
  static const String _homeLonKey = 'home_location_lon';
  static const String _homeNameKey = 'home_location_name';
  static const String _manualOverrideKey = 'home_location_manual_override';
  static const String _savedAddressesKey = 'saved_location_addresses';

  double _lat = defaultLat;
  double _lon = defaultLon;
  String _locationName = defaultCity;
  bool _isManualOverride = false;
  List<SavedLocation> _savedAddresses = [];
  LocationPermissionStatus _lastStatus = LocationPermissionStatus.granted;

  double get lat => _lat;
  double get lon => _lon;
  String get locationName => _locationName;
  bool get isManualOverride => _isManualOverride;
  List<SavedLocation> get savedAddresses => List.unmodifiable(_savedAddresses);
  LocationPermissionStatus get lastStatus => _lastStatus;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _lat = prefs.getDouble(_homeLatKey) ?? defaultLat;
    _lon = prefs.getDouble(_homeLonKey) ?? defaultLon;
    _locationName = prefs.getString(_homeNameKey) ?? defaultCity;
    _isManualOverride = prefs.getBool(_manualOverrideKey) ?? false;

    final savedRaw = prefs.getString(_savedAddressesKey);
    if (savedRaw != null && savedRaw.isNotEmpty) {
      try {
        final list = jsonDecode(savedRaw) as List<dynamic>;
        _savedAddresses = list
            .map((e) => SavedLocation.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        _savedAddresses = [];
      }
    }

    if (!_isManualOverride) {
      // Refresh in background so app startup never blocks on GPS or permission prompts.
      unawaited(refreshGpsLocation());
    }
  }

  Future<LocationPermissionStatus> refreshGpsLocation({
    bool requestPermission = true,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _lastStatus = LocationPermissionStatus.serviceDisabled;
        return _lastStatus;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestPermission) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        _lastStatus = LocationPermissionStatus.denied;
        return _lastStatus;
      }
      if (permission == LocationPermission.deniedForever) {
        _lastStatus = LocationPermissionStatus.deniedForever;
        return _lastStatus;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 6),
        ),
      );
      final city = await reverseGeocodeCity(pos.latitude, pos.longitude);
      await setHomeLocation(
        lat: pos.latitude,
        lon: pos.longitude,
        name: city ?? _locationName,
        isManual: false,
      );
      _lastStatus = LocationPermissionStatus.granted;
      return _lastStatus;
    } on LocationServiceDisabledException {
      _lastStatus = LocationPermissionStatus.serviceDisabled;
      return _lastStatus;
    } on PermissionDeniedException {
      _lastStatus = LocationPermissionStatus.denied;
      return _lastStatus;
    } on MissingPluginException {
      _lastStatus = LocationPermissionStatus.failed;
      return _lastStatus;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('LocationService.refreshGpsLocation fallback: $e');
      }
      _lastStatus = LocationPermissionStatus.failed;
      return _lastStatus;
    }
  }

  Future<bool> openLocationSettings() async {
    try {
      return await Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  Future<String?> reverseGeocodeCity(double lat, double lon) async {
    try {
      final placemarks = await placemarkFromCoordinates(lat, lon);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = <String>[
          if (p.locality != null && p.locality!.isNotEmpty) p.locality!,
          if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty)
            p.administrativeArea!,
        ];
        if (parts.isNotEmpty) return parts.join(', ');
        if (p.country != null && p.country!.isNotEmpty) return p.country!;
      }
    } catch (_) {}
    return null;
  }

  Future<void> setHomeLocation({
    required double lat,
    required double lon,
    required String name,
    required bool isManual,
  }) async {
    _lat = lat;
    _lon = lon;
    _locationName = name;
    _isManualOverride = isManual;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_homeLatKey, lat);
    await prefs.setDouble(_homeLonKey, lon);
    await prefs.setString(_homeNameKey, name);
    await prefs.setBool(_manualOverrideKey, isManual);
    notifyListeners();
  }

  Future<void> saveAddress(SavedLocation location) async {
    _savedAddresses.removeWhere(
      (e) => e.name.toLowerCase() == location.name.toLowerCase(),
    );
    _savedAddresses.insert(0, location);
    if (_savedAddresses.length > 10) {
      _savedAddresses = _savedAddresses.sublist(0, 10);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _savedAddressesKey,
      jsonEncode(_savedAddresses.map((e) => e.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> removeSavedAddress(int index) async {
    if (index < 0 || index >= _savedAddresses.length) return;
    _savedAddresses.removeAt(index);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _savedAddressesKey,
      jsonEncode(_savedAddresses.map((e) => e.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<List<SavedLocation>> searchLocations(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    try {
      final locations = await locationFromAddress(trimmed);
      final results = <SavedLocation>[];
      for (final loc in locations.take(5)) {
        final name = await reverseGeocodeCity(loc.latitude, loc.longitude);
        results.add(
          SavedLocation(
            name: name ?? trimmed,
            lat: loc.latitude,
            lon: loc.longitude,
          ),
        );
      }
      return results;
    } catch (_) {
      return [];
    }
  }
}
