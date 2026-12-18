import 'package:material_ui/material_ui.dart';
import '../services/location_service.dart';
import '../services/platform_actions_service.dart';
import 'permission_dialog_helper.dart';

/// Modal location picker matching iOS `LocationPickerViewController.swift`.
class LocationPickerSheet extends StatefulWidget {
  const LocationPickerSheet({super.key});

  @override
  State<LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<LocationPickerSheet> {
  final _searchController = TextEditingController();
  List<SavedLocation> _searchResults = [];
  bool _isSearching = false;
  bool _isFetchingGps = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _onSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() => _isSearching = true);
    final results = await LocationService.instance.searchLocations(query);
    if (mounted) {
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    }
  }

  Future<void> _selectLocation(SavedLocation loc, {bool saveToList = true}) async {
    if (saveToList) {
      await LocationService.instance.saveAddress(loc);
    }
    await LocationService.instance.setHomeLocation(
      lat: loc.lat,
      lon: loc.lon,
      name: loc.name,
      isManual: true,
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _useCurrentLocation() async {
    final loc = LocationService.instance;
    if (loc.lastStatus == LocationPermissionStatus.serviceDisabled) {
      await loc.openLocationSettings();
      return;
    }
    if (loc.shouldDivertToSettingsOnEnable) {
      await PlatformActionsService.instance.openAppSettings();
      return;
    }

    setState(() => _isFetchingGps = true);
    final status = await loc.refreshGpsLocation();
    if (!mounted) return;
    setState(() => _isFetchingGps = false);
    if (status == LocationPermissionStatus.granted) {
      Navigator.of(context).pop(true);
    } else if (status == LocationPermissionStatus.serviceDisabled) {
      await loc.openLocationSettings();
    } else if (status == LocationPermissionStatus.denied ||
        status == LocationPermissionStatus.deniedForever) {
      await PlatformActionsService.instance.openAppSettings();
    } else {
      await showLocationPermissionGuidance(context, status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = LocationService.instance.savedAddresses;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Location'),
        leading: TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        leadingWidth: 80,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search city or place',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchResults = []);
                        },
                      )
                    : null,
              ),
              onSubmitted: _onSearch,
              onChanged: (v) {
                if (v.trim().length >= 3) _onSearch(v);
              },
            ),
          ),
          if (_isSearching || _isFetchingGps)
            const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ListView(
              children: [
                if (_searchResults.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      'SEARCH RESULTS',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey),
                    ),
                  ),
                  ..._searchResults.map(
                    (loc) => ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(loc.name),
                      onTap: () => _selectLocation(loc),
                    ),
                  ),
                ],
                ListTile(
                  leading: const Icon(Icons.my_location, color: Color(0xFF007AFF)),
                  title: const Text('Current Location'),
                  subtitle: Text(
                    LocationService.instance.shouldDivertToSettingsOnEnable
                        ? 'Location denied — tap to open App Settings'
                        : (LocationService.instance.lastStatus ==
                                LocationPermissionStatus.serviceDisabled
                            ? 'Location services off — tap to open Settings'
                            : 'Use GPS coordinates'),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _isFetchingGps ? null : _useCurrentLocation,
                ),
                const Divider(),
                if (saved.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Text(
                      'SAVED LOCATIONS',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey),
                    ),
                  ),
                  ...List.generate(saved.length, (i) {
                    final loc = saved[i];
                    return Dismissible(
                      key: ValueKey('${loc.name}_${loc.lat}_${loc.lon}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (_) => LocationService.instance.removeSavedAddress(i),
                      child: ListTile(
                        leading: const Icon(Icons.bookmark_outline),
                        title: Text(loc.name),
                        onTap: () => _selectLocation(loc, saveToList: false),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
