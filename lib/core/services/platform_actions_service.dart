import 'package:flutter/services.dart';

/// Bridges native share sheet and OS app-permissions settings, with graceful fallbacks.
class PlatformActionsService {
  PlatformActionsService._();
  static final PlatformActionsService instance = PlatformActionsService._();

  static const MethodChannel _channel =
      MethodChannel('com.skytrails/platform_actions');

  /// Opens the native OS share sheet for [text]. Returns `false` if unavailable
  /// (caller can copy to clipboard and inform the user).
  Future<bool> shareText(String text, {String? subject}) async {
    try {
      final result = await _channel.invokeMethod<bool>('shareText', {
        'text': text,
        'subject': ?subject,
      });
      if (result == true) return true;
    } on MissingPluginException {
      // Fall back to clipboard on desktop/tests.
    } catch (_) {}
    await Clipboard.setData(ClipboardData(text: text));
    return false;
  }

  /// Opens OS application settings (Manage Permissions). Returns `false` if unavailable.
  Future<bool> openAppSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>('openAppSettings');
      return result == true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
