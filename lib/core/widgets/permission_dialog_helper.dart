import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../services/location_service.dart';
import '../services/platform_actions_service.dart';

/// Shows actionable, non-blocking guidance when location services or permissions
/// are denied or unavailable.
Future<void> showLocationPermissionGuidance(
  BuildContext context,
  LocationPermissionStatus status,
) async {
  if (!context.mounted || status == LocationPermissionStatus.granted) return;

  final String title;
  final String message;
  final String? settingsLabel;
  final Future<bool> Function()? openSettingsAction;

  switch (status) {
    case LocationPermissionStatus.serviceDisabled:
      title = 'Location Services Off';
      message =
          'Turn on device Location Services to use your current GPS position, or search and choose a city manually.';
      settingsLabel = 'Location Settings';
      openSettingsAction = LocationService.instance.openLocationSettings;
    case LocationPermissionStatus.deniedForever:
      title = 'Location Permission Disabled';
      message =
          'Location access is turned off in Settings. You can still search and pick any city manually, or enable location in App Settings.';
      settingsLabel = 'Open Settings';
      openSettingsAction = PlatformActionsService.instance.openAppSettings;
    case LocationPermissionStatus.denied:
      title = 'Location Permission Denied';
      message =
          'SkyTrails only uses your location to show nearby bird hotspots and predictions. You can search for any city manually instead.';
      settingsLabel = 'Open Settings';
      openSettingsAction = PlatformActionsService.instance.openAppSettings;
    case LocationPermissionStatus.failed:
      title = 'Location Unavailable';
      message =
          'Unable to get your current GPS coordinates right now. You can search and select a location manually.';
      settingsLabel = null;
      openSettingsAction = null;
    case LocationPermissionStatus.granted:
      return;
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Use Manual'),
        ),
        if (settingsLabel != null && openSettingsAction != null)
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await openSettingsAction!();
            },
            child: Text(settingsLabel),
          ),
      ],
    ),
  );
}

/// Safely picks an image from [source] and handles camera/photo permission
/// denials or missing hardware gracefully without crashing.
Future<XFile?> pickImageSafely({
  required BuildContext context,
  required ImagePicker picker,
  required ImageSource source,
  double? maxWidth,
  double? maxHeight,
  int? imageQuality,
  Future<void> Function(ImageSource altSource)? onChooseAlternative,
}) async {
  try {
    return await picker.pickImage(
      source: source,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );
  } on PlatformException catch (e) {
    if (!context.mounted) return null;
    final code = e.code.toLowerCase();
    final msg = (e.message ?? '').toLowerCase();
    final isDenied = code.contains('denied') ||
        code.contains('permission') ||
        msg.contains('permission') ||
        msg.contains('denied');

    final isCamera = source == ImageSource.camera;
    final title = isDenied
        ? (isCamera ? 'Camera Access Denied' : 'Photo Access Denied')
        : (isCamera ? 'Camera Unavailable' : 'Photo Library Unavailable');
    final body = isDenied
        ? (isCamera
            ? 'Camera permission is turned off. Enable it in App Settings to take a photo, or choose one from your library.'
            : 'Photo library access is turned off. Enable it in App Settings to attach a photo.')
        : (isCamera
            ? 'Camera is not available on this device. You can choose a photo from your library instead.'
            : 'Unable to open your photo library right now.');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          if (isCamera && onChooseAlternative != null)
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await onChooseAlternative(ImageSource.gallery);
              },
              child: const Text('Photo Library'),
            ),
          if (isDenied)
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await PlatformActionsService.instance.openAppSettings();
              },
              child: const Text('Open Settings'),
            ),
        ],
      ),
    );
    return null;
  } catch (_) {
    if (!context.mounted) return null;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Media Unavailable'),
        content: const Text('Selected image source is not available.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return null;
  }
}
