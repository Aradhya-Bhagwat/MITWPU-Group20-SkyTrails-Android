import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/supabase_config.dart';
import 'core/services/location_service.dart';
import 'core/services/theme_service.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/services/user_session.dart';
import 'features/navigation/root_tab_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: SupabaseConfig.projectUrl,
    publishableKey: SupabaseConfig.anonKey,
  );

  await Future.wait([
    UserSession.instance.init(),
    LocationService.instance.init(),
    ThemeService.instance.init(),
  ]);

  runApp(const SkyTrailsApp());
}

class SkyTrailsApp extends StatelessWidget {
  const SkyTrailsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeService.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'SkyTrails',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: ThemeService.instance.themeMode,
          home: const RootTabShell(),
        );
      },
    );
  }
}
