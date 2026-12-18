import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'platform_actions_service.dart';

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
  static const String enableLocationLabel = 'Enable Location';
  static const String selectLocationLabel = 'Select Location';

  static const String _homeLatKey = 'home_location_lat';
  static const String _homeLonKey = 'home_location_lon';
  static const String _homeNameKey = 'home_location_name';
  static const String _manualOverrideKey = 'home_location_manual_override';
  static const String _savedAddressesKey = 'saved_location_addresses';
  static const String _osPromptedKey = 'location_os_prompted_once';

  double? _lat;
  double? _lon;
  String? _locationName;
  bool _isManualOverride = false;
  bool _hasPromptedOsPermission = false;
  List<SavedLocation> _savedAddresses = [];
  LocationPermissionStatus _lastStatus = LocationPermissionStatus.denied;
  Future<LocationPermissionStatus>? _inFlightRefresh;

  /// Coordinates when explicitly available (manual override or authorized GPS/cached).
  /// Returns `null` when permission is denied/restricted and no manual override is set.
  double? get resolvedLat =>
      _isManualOverride ? _lat : (isDeniedOrRestricted ? null : _lat);

  double? get resolvedLon =>
      _isManualOverride ? _lon : (isDeniedOrRestricted ? null : _lon);

  String? get resolvedLocationName => _isManualOverride
      ? _locationName
      : (isDeniedOrRestricted ? null : _locationName);

  double get lat => resolvedLat ?? defaultLat;
  double get lon => resolvedLon ?? defaultLon;

  String get locationName {
    if (_isManualOverride &&
        _locationName != null &&
        _locationName!.trim().isNotEmpty) {
      return _locationName!;
    }
    if (!_isManualOverride && isDeniedOrRestricted) {
      return enableLocationLabel;
    }
    if (_locationName != null && _locationName!.trim().isNotEmpty) {
      return _locationName!;
    }
    return selectLocationLabel;
  }

  bool get isManualOverride => _isManualOverride;
  bool get hasPromptedOsPermission => _hasPromptedOsPermission;
  List<SavedLocation> get savedAddresses => List.unmodifiable(_savedAddresses);
  LocationPermissionStatus get lastStatus => _lastStatus;

  bool get isAuthorized => _lastStatus == LocationPermissionStatus.granted;

  bool get isDeniedOrRestricted =>
      _lastStatus == LocationPermissionStatus.denied ||
      _lastStatus == LocationPermissionStatus.deniedForever ||
      _lastStatus == LocationPermissionStatus.serviceDisabled;

  /// True when the Home screen should render the "Location Access Needed" card
  /// instead of fetching or falling back to cached/default coordinates.
  bool get shouldPromptLocationAccess =>
      !_isManualOverride && isDeniedOrRestricted;

  /// True when the OS prompt has already been shown once (or permanently denied),
  /// so tapping a location enable action should divert directly to Settings.
  bool get shouldDivertToSettingsOnEnable =>
      _lastStatus == LocationPermissionStatus.deniedForever ||
      (_lastStatus == LocationPermissionStatus.denied && _hasPromptedOsPermission);

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _lat = prefs.getDouble(_homeLatKey);
    _lon = prefs.getDouble(_homeLonKey);
    _locationName = prefs.getString(_homeNameKey);
    _isManualOverride = prefs.getBool(_manualOverrideKey) ?? false;
    _hasPromptedOsPermission = prefs.getBool(_osPromptedKey) ?? false;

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

    // Check current OS status silently without triggering any OS popup during startup.
    await _syncPermissionStatusOnly();
    if (!_isManualOverride && _lastStatus == LocationPermissionStatus.granted) {
      unawaited(refreshGpsLocation(requestPermission: false));
    }
  }

  Future<LocationPermissionStatus> _checkCurrentPermissionStatus() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return LocationPermissionStatus.serviceDisabled;
      }
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        return LocationPermissionStatus.denied;
      }
      if (permission == LocationPermission.deniedForever) {
        return LocationPermissionStatus.deniedForever;
      }
      return LocationPermissionStatus.granted;
    } on LocationServiceDisabledException {
      return LocationPermissionStatus.serviceDisabled;
    } on PermissionDeniedException {
      return LocationPermissionStatus.denied;
    } on MissingPluginException {
      return LocationPermissionStatus.failed;
    } catch (_) {
      return LocationPermissionStatus.failed;
    }
  }

  Future<void> _syncPermissionStatusOnly() async {
    final prev = _lastStatus;
    final next = await _checkCurrentPermissionStatus();
    _lastStatus = next;
    if (prev != next) {
      notifyListeners();
    }
  }

  Future<void> _markOsPrompted() async {
    _hasPromptedOsPermission = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_osPromptedKey, true);
    } catch (_) {}
  }

  /// Checks OS permission on app resume and automatically refreshes if granted in Settings.
  Future<void> syncPermissionOnResume() async {
    final prev = _lastStatus;
    final next = await _checkCurrentPermissionStatus();
    _lastStatus = next;

    if (next == LocationPermissionStatus.granted &&
        (prev != LocationPermissionStatus.granted ||
            (!_isManualOverride && (_lat == null || _lon == null)))) {
      if (_isManualOverride && prev != LocationPermissionStatus.granted) {
        await setManualOverrideWithoutNotification(false);
      }
      await refreshGpsLocation(requestPermission: false);
      return;
    }

    if (prev != next) {
      notifyListeners();
    }
  }

  Future<LocationPermissionStatus> refreshGpsLocation({
    bool requestPermission = true,
  }) {
    final existing = _inFlightRefresh;
    if (existing != null) return existing;

    final future = _performRefreshGpsLocation(
      requestPermission: requestPermission,
    ).whenComplete(() {
      _inFlightRefresh = null;
    });
    _inFlightRefresh = future;
    return future;
  }

  Future<LocationPermissionStatus> _performRefreshGpsLocation({
    required bool requestPermission,
  }) async {
    final prevStatus = _lastStatus;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _lastStatus = LocationPermissionStatus.serviceDisabled;
        if (prevStatus != _lastStatus) notifyListeners();
        return _lastStatus;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied &&
          requestPermission &&
          !_hasPromptedOsPermission) {
        await _markOsPrompted();
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        _lastStatus = LocationPermissionStatus.denied;
        if (prevStatus != _lastStatus) notifyListeners();
        return _lastStatus;
      }
      if (permission == LocationPermission.deniedForever) {
        await _markOsPrompted();
        _lastStatus = LocationPermissionStatus.deniedForever;
        if (prevStatus != _lastStatus) notifyListeners();
        return _lastStatus;
      }

      _lastStatus = LocationPermissionStatus.granted;
      if (_isManualOverride && prevStatus != LocationPermissionStatus.granted) {
        await setManualOverrideWithoutNotification(false);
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
        name: city ?? _locationName ?? 'Current Location',
        isManual: false,
      );
      return _lastStatus;
    } on LocationServiceDisabledException {
      _lastStatus = LocationPermissionStatus.serviceDisabled;
      if (prevStatus != _lastStatus) notifyListeners();
      return _lastStatus;
    } on PermissionDeniedException {
      _lastStatus = LocationPermissionStatus.denied;
      if (prevStatus != _lastStatus) notifyListeners();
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

  Future<bool> openAppSettings() =>
      PlatformActionsService.instance.openAppSettings();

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

  /// Atomically writes coordinates, manual override flag, and display name before
  /// emitting a single change notification.
  Future<void> setHomeLocation({
    required double lat,
    required double lon,
    String? name,
    bool? isManual,
  }) async {
    final oldLat = _lat;
    final oldLon = _lon;
    final oldName = _locationName;
    final oldManual = _isManualOverride;

    final isLocSame = oldLat == lat && oldLon == lon;
    final nextManual = isManual ?? oldManual;
    var nextName = name;
    if (nextName == null && !isLocSame) {
      nextName = await reverseGeocodeCity(lat, lon);
    }
    final resolvedName = nextName ?? oldName;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_homeLatKey, lat);
    await prefs.setDouble(_homeLonKey, lon);
    if (isManual != null) {
      await prefs.setBool(_manualOverrideKey, nextManual);
    }
    if (resolvedName != null) {
      await prefs.setString(_homeNameKey, resolvedName);
    }

    _lat = lat;
    _lon = lon;
    _isManualOverride = nextManual;
    _locationName = resolvedName;

    final changed = !isLocSame ||
        (isManual != null && nextManual != oldManual) ||
        (name != null && resolvedName != oldName);
    if (changed) {
      notifyListeners();
    }
  }

  Future<void> setManualOverrideWithoutNotification(bool isManual) async {
    _isManualOverride = isManual;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_manualOverrideKey, isManual);
  }

  @visibleForTesting
  Future<void> clearLocationForTesting() async {
    _lat = null;
    _lon = null;
    _locationName = null;
    _isManualOverride = false;
    _hasPromptedOsPermission = false;
    _savedAddresses = [];
    _lastStatus = LocationPermissionStatus.denied;
    _inFlightRefresh = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_homeLatKey);
    await prefs.remove(_homeLonKey);
    await prefs.remove(_homeNameKey);
    await prefs.remove(_manualOverrideKey);
    await prefs.remove(_savedAddressesKey);
    await prefs.remove(_osPromptedKey);
  }

  @visibleForTesting
  void setPermissionStatusForTesting(
    LocationPermissionStatus status, {
    bool notify = true,
  }) {
    _lastStatus = status;
    if (notify) {
      notifyListeners();
    }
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
