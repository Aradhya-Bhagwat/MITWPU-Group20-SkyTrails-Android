import 'package:material_ui/material_ui.dart';
import '../../features/auth/screens/start_screen.dart';
import '../../features/auth/services/user_session.dart';
import '../../features/profile/screens/profile_screen.dart';

/// Shared profile / auth entry point used across Home, Watchlist, and Identification.
class AccountSheet {
  AccountSheet._();

  static void show(BuildContext context) {
    if (!UserSession.instance.isAuthenticated) {
      showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => const StartScreen(),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const ProfileScreen(),
      ),
    );
  }
}
