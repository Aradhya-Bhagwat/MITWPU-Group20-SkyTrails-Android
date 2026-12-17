import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skytrails/core/config/supabase_config.dart';
import 'package:skytrails/core/services/location_service.dart';
import 'package:skytrails/core/widgets/in_app_browser_screen.dart';
import 'package:skytrails/core/widgets/permission_dialog_helper.dart';

class _DeniedCameraPicker extends ImagePicker {
  final String errorCode;
  final String errorMessage;

  _DeniedCameraPicker({
    required this.errorCode,
    required this.errorMessage,
  });

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    throw PlatformException(code: errorCode, message: errorMessage);
  }
}

void main() {
  group('URL & Storage Security Guards', () {
    test('isSafeHttpsUrl permits only valid HTTPS URLs', () {
      expect(
        SupabaseConfig.isSafeHttpsUrl('https://skytrails-chi.vercel.app/privacy'),
        isTrue,
      );
      expect(
        SupabaseConfig.isSafeHttpsUrl('http://skytrails-chi.vercel.app/privacy'),
        isFalse,
      );
      expect(SupabaseConfig.isSafeHttpsUrl('javascript:alert(1)'), isFalse);
      expect(SupabaseConfig.isSafeHttpsUrl('file:///etc/passwd'), isFalse);
      expect(SupabaseConfig.isSafeHttpsUrl('content://media/1'), isFalse);
      expect(SupabaseConfig.isSafeHttpsUrl(''), isFalse);
    });

    test('authenticatedStorageHeaders rejects cleartext HTTP and external hosts', () {
      final httpsHeaders = SupabaseConfig.authenticatedStorageHeaders(
        '${SupabaseConfig.projectUrl}/storage/v1/object/authenticated/photos/a.jpg',
        accessToken: 'tok123',
      );
      expect(httpsHeaders, isNotNull);
      expect(httpsHeaders!['Authorization'], 'Bearer tok123');

      final httpUrl = '${SupabaseConfig.projectUrl.replaceFirst('https://', 'http://')}/storage/v1/object/authenticated/photos/a.jpg';
      expect(
        SupabaseConfig.authenticatedStorageHeaders(httpUrl, accessToken: 'tok123'),
        isNull,
      );

      expect(
        SupabaseConfig.authenticatedStorageHeaders(
          'https://evil.example.com/storage/v1/object/authenticated/photos/a.jpg',
          accessToken: 'tok123',
        ),
        isNull,
      );
    });
  });

  group('WebView & Permission Denial Handling', () {
    testWidgets('InAppBrowserScreen blocks non-HTTPS URLs safely', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: InAppBrowserScreen(
            url: 'javascript:alert(1)',
            title: 'Blocked',
          ),
        ),
      );
      await tester.pump();
      expect(
        find.text('Only secure HTTPS links can be opened in the browser.'),
        findsOneWidget,
      );
    });

    test('LocationService.refreshGpsLocation fails gracefully without platform plugin', () async {
      final status = await LocationService.instance.refreshGpsLocation();
      expect(status, LocationPermissionStatus.failed);
    });

    testWidgets('showLocationPermissionGuidance shows actionable dialog for deniedForever',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showLocationPermissionGuidance(
                  context,
                  LocationPermissionStatus.deniedForever,
                ),
                child: const Text('Trigger'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();

      expect(find.text('Location Permission Disabled'), findsOneWidget);
      expect(find.text('Use Manual'), findsOneWidget);
      expect(find.text('Open Settings'), findsOneWidget);
    });

    testWidgets('pickImageSafely handles camera permission denial gracefully',
        (tester) async {
      XFile? result;
      var switchedToLibrary = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await pickImageSafely(
                    context: context,
                    picker: _DeniedCameraPicker(
                      errorCode: 'camera_access_denied',
                      errorMessage: 'The user did not allow camera access.',
                    ),
                    source: ImageSource.camera,
                    onChooseAlternative: (_) async {
                      switchedToLibrary = true;
                    },
                  );
                },
                child: const Text('Pick'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      expect(result, isNull);
      expect(find.text('Camera Access Denied'), findsOneWidget);
      expect(find.text('Open Settings'), findsOneWidget);
      expect(find.text('Photo Library'), findsOneWidget);

      await tester.tap(find.text('Photo Library'));
      await tester.pumpAndSettle();
      expect(switchedToLibrary, isTrue);
    });
  });
}
