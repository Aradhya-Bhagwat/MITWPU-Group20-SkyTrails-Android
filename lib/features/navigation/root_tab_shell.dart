import 'package:material_ui/material_ui.dart';
import '../../core/services/device_session_service.dart';
import '../auth/screens/start_screen.dart';
import '../auth/services/user_session.dart';
import '../home/screens/home_screen.dart';
import '../identification/screens/identification_home_screen.dart';
import '../identification/services/identification_manager.dart';
import '../watchlist/screens/watchlist_home_screen.dart';
import '../watchlist/services/watchlist_repository.dart';

/// Root 3-tab navigation shell matching iOS `RootTabBarController.swift`.
/// Handles auth-gating on Tabs 1 & 2, Android Back-to-Home, logout redirect,
/// and foreground device-session validation.
class RootTabShell extends StatefulWidget {
  const RootTabShell({super.key});

  @override
  State<RootTabShell> createState() => _RootTabShellState();
}

class _RootTabShellState extends State<RootTabShell>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    UserSession.instance.addListener(_handleAuthChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    UserSession.instance.removeListener(_handleAuthChanged);
    super.dispose();
  }

  void _handleAuthChanged() {
    if (!UserSession.instance.isAuthenticated && _selectedIndex > 0 && mounted) {
      setState(() => _selectedIndex = 0);
      IdentificationManager.instance.resetFlow();
    } else if (UserSession.instance.isAuthenticated) {
      WatchlistRepository.instance.syncWithServer();
      IdentificationManager.instance.syncWithServer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        UserSession.instance.isAuthenticated) {
      final userId = UserSession.instance.currentUser?.userId;
      if (userId != null) {
        DeviceSessionService.instance
            .validateCurrentSession(userId)
            .then((valid) {
          if (!valid) {
            UserSession.instance.logout();
          }
        });
      }
    }
  }

  Future<void> _onTabSelected(int index) async {
    if (index > 0 && !UserSession.instance.isAuthenticated) {
      final authenticated = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => const StartScreen(),
      );
      if (authenticated == true && mounted) {
        setState(() => _selectedIndex = index);
      }
      return;
    }
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedIndex != 0) {
          setState(() => _selectedIndex = 0);
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _selectedIndex,
          children: const [
            HomeScreen(),
            WatchlistHomeScreen(),
            IdentificationHomeScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _onTabSelected,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.format_list_numbered),
              label: 'Watchlist',
            ),
            NavigationDestination(
              icon: Icon(Icons.manage_search),
              label: 'Identification',
            ),
          ],
        ),
      ),
    );
  }
}
