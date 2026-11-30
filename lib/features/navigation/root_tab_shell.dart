import 'package:material_ui/material_ui.dart';
import '../../core/services/device_session_service.dart';
import '../../core/widgets/account_sheet.dart';
import '../../core/widgets/profile_location_header.dart';
import '../auth/screens/start_screen.dart';
import '../auth/services/user_session.dart';
import '../home/screens/home_screen.dart';
import '../identification/screens/identification_home_screen.dart';
import '../identification/services/identification_manager.dart';
import '../watchlist/screens/watchlist_home_screen.dart';
import '../watchlist/services/watchlist_repository.dart';
import 'widgets/liquid_glass_nav_bar.dart';

/// Root 3-tab navigation shell matching iOS `RootTabBarController.swift`.
/// Adapts between iPadOS top-centered floating Liquid Glass capsule bar on
/// Android tablets (`shortestSide >= 600`) and iPhone bottom floating Liquid
/// Glass dock on Android phones, while preserving auth-gating, Android
/// back-to-Home, logout redirect, and device-session validation.
class RootTabShell extends StatefulWidget {
  final List<Widget>? pages;

  const RootTabShell({super.key, this.pages});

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
    final size = MediaQuery.sizeOf(context);
    final isTablet = size.shortestSide >= 600 && size.width >= 600;
    final bottomInset = isTablet ? 20.0 : 94.0;

    return PopScope(
      canPop: _selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedIndex != 0) {
          setState(() => _selectedIndex = 0);
        }
      },
      child: RootShellScope(
        isTabletTopNav: isTablet,
        bottomPadding: bottomInset,
        child: Scaffold(
          extendBody: true,
          body: Stack(
            children: [
              IndexedStack(
                index: _selectedIndex,
                children: widget.pages ??
                    const [
                      HomeScreen(),
                      WatchlistHomeScreen(),
                      IdentificationHomeScreen(),
                    ],
              ),
              if (isTablet)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: SizedBox(
                        height: 48,
                        child: size.width >= 760
                            ? Stack(
                                alignment: Alignment.center,
                                children: [
                                  LiquidGlassTabletTopBar(
                                    selectedIndex: _selectedIndex,
                                    onTap: _onTabSelected,
                                  ),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: ProfileLocationHeader(
                                      onProfileTap: () =>
                                          AccountSheet.show(context),
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: LiquidGlassTabletTopBar(
                                          selectedIndex: _selectedIndex,
                                          onTap: _onTabSelected,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ProfileLocationHeader(
                                    onProfileTap: () =>
                                        AccountSheet.show(context),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                )
              else
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: LiquidGlassPhoneBottomBar(
                        selectedIndex: _selectedIndex,
                        onTap: _onTabSelected,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
