import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skytrails/core/services/theme_service.dart';
import 'package:skytrails/features/auth/models/user_model.dart';
import 'package:skytrails/features/auth/services/user_session.dart';
import 'package:skytrails/features/profile/screens/edit_profile_screen.dart';
import 'package:skytrails/features/profile/screens/migration_game_screen.dart';
import 'package:skytrails/features/profile/screens/profile_screen.dart';
import 'package:skytrails/features/profile/screens/profile_settings_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    UserSession.instance.setUserForTesting(null);
  });

  group('ThemeService', () {
    test('defaults to System Default and persists Light, Dark, and System Default', () async {
      await ThemeService.instance.init();
      expect(ThemeService.instance.colorMode, 'System Default');
      expect(ThemeService.instance.themeMode, ThemeMode.system);

      await ThemeService.instance.setColorMode('Dark');
      expect(ThemeService.instance.themeMode, ThemeMode.dark);

      await ThemeService.instance.setColorMode('Light');
      expect(ThemeService.instance.themeMode, ThemeMode.light);

      // Re-init reads persisted preference
      await ThemeService.instance.init();
      expect(ThemeService.instance.colorMode, 'Light');
      expect(ThemeService.instance.themeMode, ThemeMode.light);

      await ThemeService.instance.setColorMode('System Default');
      expect(ThemeService.instance.themeMode, ThemeMode.system);
    });
  });

  group('Profile, Edit Profile, Settings & Hidden Game UI', () {
    testWidgets('ProfileScreen renders user info, rows, and opens hidden Migration Game on email tap',
        (tester) async {
      UserSession.instance.setUserForTesting(
        const SkyTrailsUser(
          userId: 'u1',
          name: 'Aradhya Bhagwat',
          gender: 'Prefer not to say',
          email: 'aradhya@skytrails.app',
          profilePhoto: 'defaultProfile',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(home: ProfileScreen()),
      );

      expect(find.text('Aradhya Bhagwat'), findsOneWidget);
      expect(find.text('aradhya@skytrails.app'), findsOneWidget);
      expect(find.text('Edit Profile'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Share Profile'), findsOneWidget);
      expect(find.text('Logout'), findsOneWidget);
      expect(find.text('SkyTrails'), findsOneWidget);
      expect(find.text('Version 1.0'), findsOneWidget);

      // Tapping email pill opens hidden Migration Game
      await tester.tap(find.text('aradhya@skytrails.app'));
      await tester.pumpAndSettle();

      expect(find.text('Help the Birds Migrate!'), findsOneWidget);
      expect(find.text('Start Migration'), findsOneWidget);
    });

    testWidgets('MigrationGameScreen starts game and transitions cleanly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: MigrationGameScreen()),
      );

      expect(find.text('Help the Birds Migrate!'), findsOneWidget);
      await tester.tap(find.text('Start Migration'));
      await tester.pump();

      expect(find.text('Help the Birds Migrate!'), findsNothing);
      expect(find.text('SCORE'), findsOneWidget);
      expect(find.text('TIME'), findsOneWidget);
      expect(find.text('EXIT'), findsOneWidget);
    });

    testWidgets('EditProfileScreen pre-fills name and validates required first name',
        (tester) async {
      UserSession.instance.setUserForTesting(
        const SkyTrailsUser(
          userId: 'u1',
          name: 'Aradhya Bhagwat',
          gender: 'Male',
          email: 'aradhya@skytrails.app',
          profilePhoto: 'defaultProfile',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(home: EditProfileScreen()),
      );

      expect(find.text('Aradhya'), findsOneWidget);
      expect(find.text('Bhagwat'), findsOneWidget);
      expect(find.text('Male'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '');
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('First name is required.'), findsOneWidget);
    });

    testWidgets('ProfileSettingsScreen displays all settings and updates ThemeService on Save',
        (tester) async {
      await ThemeService.instance.init();

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ProfileSettingsScreen(),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('Color Mode'), findsOneWidget);
      expect(find.text('Manage Permissions'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Terms & Conditions'), findsOneWidget);
      // Select Dark mode and Save first while top rows are visible
      await tester.tap(find.text('Color Mode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Delete Account'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Delete Identification History'), findsOneWidget);
      expect(find.text('Delete Account'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(ThemeService.instance.colorMode, 'Dark');
      expect(ThemeService.instance.themeMode, ThemeMode.dark);
    });
  });
}
