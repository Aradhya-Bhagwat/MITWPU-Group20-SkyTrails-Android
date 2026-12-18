import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/services/platform_actions_service.dart';
import '../../../core/widgets/location_picker_sheet.dart';
import '../../../core/widgets/permission_dialog_helper.dart';
import '../models/identification_models.dart';
import '../services/identification_manager.dart';
import '../widgets/id_flow_chrome.dart';
import 'id_field_marks_screen.dart';
import 'id_result_screen.dart';
import 'id_shape_screen.dart';
import 'id_size_screen.dart';

/// Step 1: Date & Location matching iOS `DateandLocationViewController.swift`.
class IdDateLocationScreen extends StatefulWidget {
  const IdDateLocationScreen({super.key});

  @override
  State<IdDateLocationScreen> createState() => _IdDateLocationScreenState();
}

class _IdDateLocationScreenState extends State<IdDateLocationScreen> {
  late DateTime _selectedDate;
  late String _locationName;

  @override
  void initState() {
    super.initState();
    final mgr = IdentificationManager.instance;
    _selectedDate = mgr.selectedDate;
    _locationName = mgr.selectedLocation ?? LocationService.instance.locationName;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickLocation() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const LocationPickerSheet(),
    );
    if (changed == true && mounted) {
      setState(() => _locationName = LocationService.instance.locationName);
      await IdentificationManager.instance.updateLocationCoordinates(
        LocationService.instance.lat,
        LocationService.instance.lon,
      );
    }
  }

  void _next() {
    final mgr = IdentificationManager.instance;
    mgr.selectedDate = _selectedDate;
    mgr.selectedLocation = _locationName;
    mgr.runFilter();

    final idx = mgr.flowSteps.indexOf(IdentificationStep.dateLocation);
    final nextStep = (idx >= 0 && idx + 1 < mgr.flowSteps.length)
        ? mgr.flowSteps[idx + 1]
        : IdentificationStep.result;

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => _screenFor(nextStep)),
    );
  }

  Widget _screenFor(IdentificationStep step) {
    switch (step) {
      case IdentificationStep.size:
        return const IdSizeScreen();
      case IdentificationStep.shape:
        return const IdShapeScreen();
      case IdentificationStep.fieldMarks:
        return const IdFieldMarksScreen();
      default:
        return const IdResultScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final progress = IdentificationManager.instance
        .progressFor(IdentificationStep.dateLocation);

    return Scaffold(
      backgroundColor: isDark ? Colors.black : const Color(0xFFF2F2F7),
      body: Column(
        children: [
          IdFlowHeader(
            title: 'Enter Date and Location',
            progress: progress,
            onConfirm: _next,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ListView(
                children: [
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.calendar_today),
                          title: const Text('Observation Date'),
                          trailing: Text(
                            '${_selectedDate.year}-${_selectedDate.month}-${_selectedDate.day}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          onTap: _pickDate,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.location_on_outlined),
                          title: const Text('Location'),
                          subtitle: Text(_locationName),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: _pickLocation,
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.my_location,
                            color: Color(0xFF007AFF),
                          ),
                          title: const Text('Use Current Location'),
                          onTap: () async {
                            final loc = LocationService.instance;
                            if (loc.lastStatus ==
                                LocationPermissionStatus.serviceDisabled) {
                              await loc.openLocationSettings();
                              return;
                            }
                            if (loc.shouldDivertToSettingsOnEnable) {
                              await PlatformActionsService.instance
                                  .openAppSettings();
                              return;
                            }

                            final status = await loc.refreshGpsLocation();
                            if (!context.mounted) return;
                            if (status == LocationPermissionStatus.granted) {
                              setState(
                                () => _locationName =
                                    LocationService.instance.locationName,
                              );
                              await IdentificationManager.instance
                                  .updateLocationCoordinates(
                                LocationService.instance.lat,
                                LocationService.instance.lon,
                              );
                            } else if (status ==
                                LocationPermissionStatus.serviceDisabled) {
                              await loc.openLocationSettings();
                            } else if (status ==
                                    LocationPermissionStatus.denied ||
                                status ==
                                    LocationPermissionStatus.deniedForever) {
                              await PlatformActionsService.instance
                                  .openAppSettings();
                            } else {
                              await showLocationPermissionGuidance(
                                context,
                                status,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
