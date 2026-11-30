import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists and broadcasts the user's selected color mode (`System Default`, `Light`, `Dark`),
/// matching iOS `ThemeService` & `ProfileSettingsViewController`.
class ThemeService extends ChangeNotifier {
  ThemeService._();
  static final ThemeService instance = ThemeService._();

  static const String colorModeKey = 'profile_color_mode';
  static const String visibilityKey = 'profile_visibility';

  static const List<String> colorModeOptions = [
    'System Default',
    'Light',
    'Dark',
  ];

  static const List<String> visibilityOptions = [
    'Public',
    'Private',
  ];

  String _colorMode = 'System Default';
  String get colorMode => _colorMode;

  ThemeMode get themeMode => themeModeFromName(_colorMode);

  static ThemeMode themeModeFromName(String? name) {
    switch (name) {
      case 'Light':
        return ThemeMode.light;
      case 'Dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(colorModeKey);
      if (stored != null && colorModeOptions.contains(stored)) {
        _colorMode = stored;
      } else {
        _colorMode = 'System Default';
      }
    } catch (_) {
      _colorMode = 'System Default';
    }
    notifyListeners();
  }

  Future<void> setColorMode(String mode) async {
    final normalized = colorModeOptions.contains(mode) ? mode : 'System Default';
    _colorMode = normalized;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(colorModeKey, normalized);
    } catch (_) {}
  }

  Future<String> getProfileVisibility() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(visibilityKey);
      if (stored != null && visibilityOptions.contains(stored)) {
        return stored;
      }
    } catch (_) {}
    return 'Public';
  }

  Future<void> setProfileVisibility(String visibility) async {
    final normalized = visibilityOptions.contains(visibility) ? visibility : 'Public';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(visibilityKey, normalized);
    } catch (_) {}
  }
}
