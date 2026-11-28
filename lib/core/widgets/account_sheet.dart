import 'package:material_ui/material_ui.dart';
import '../../features/auth/screens/start_screen.dart';
import '../../features/auth/services/user_session.dart';

/// Shared profile / auth modal sheet used across Home, Watchlist, and Identification.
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

    final user = UserSession.instance.currentUser!;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 34,
                backgroundImage: user.profilePhoto.startsWith('http')
                    ? NetworkImage(user.profilePhoto) as ImageProvider
                    : const AssetImage('assets/images/default_profile.png'),
              ),
              const SizedBox(height: 12),
              Text(
                user.name,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                user.email,
                style: TextStyle(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await UserSession.instance.logout();
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Logout'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
