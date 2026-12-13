import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/theme/app_theme.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/user_session.dart';
import '../services/user_sync_service.dart';
import 'login_view.dart';
import 'signup_view.dart';

/// Auth container screen matching iOS `StartViewController` (`Onboard.storyboard`).
class StartScreen extends StatefulWidget {
  final int initialSegment;
  final bool showCloseButton;

  const StartScreen({
    super.key,
    this.initialSegment = 0,
    this.showCloseButton = true,
  });

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  late int _selectedSegment;
  StreamSubscription<AuthState>? _authSub;
  OAuthProvider? _pendingOAuthProvider;
  bool _isSocialLoading = false;

  @override
  void initState() {
    super.initState();
    _selectedSegment = widget.initialSegment;
    try {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (data.event == AuthChangeEvent.signedIn &&
            data.session != null &&
            _pendingOAuthProvider != null) {
          final provider = _pendingOAuthProvider!;
          _pendingOAuthProvider = null;
          _finishSocialSignIn(data.session!, provider);
        }
      });
    } catch (_) {
      // Supabase may not be initialized in isolated widget tests.
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  void _handleAuthenticated() {
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _signInWithProvider(OAuthProvider provider) async {
    setState(() {
      _isSocialLoading = true;
      _pendingOAuthProvider = provider;
    });
    try {
      final launched = await AuthService.instance.signInWithOAuth(provider);
      if (!launched && mounted) {
        _pendingOAuthProvider = null;
        await _showAuthError('Unable to open browser for sign-in.');
      }
    } catch (e) {
      _pendingOAuthProvider = null;
      if (mounted) {
        await _showAuthError(e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isSocialLoading = false);
    }
  }

  Future<void> _finishSocialSignIn(
    Session session,
    OAuthProvider provider,
  ) async {
    final authUser = AuthService.instance.userFromAuthUser(session.user);
    final cached = UserSession.instance.currentUser;
    final sameUser = cached?.userId == authUser.userId;
    final providerFallbackPhoto =
        provider == OAuthProvider.google ? 'Google' : 'apple.logo';

    final remotePhoto = authUser.profilePhoto.trim();
    final sameUserCachedPhoto =
        (sameUser &&
                cached!.profilePhoto.trim().isNotEmpty &&
                cached.profilePhoto.trim() != 'defaultProfile')
            ? cached.profilePhoto.trim()
            : null;

    final initialUser = SkyTrailsUser(
      userId: authUser.userId,
      name: authUser.name,
      gender: authUser.gender,
      email: authUser.email,
      profilePhoto: (remotePhoto.isNotEmpty && remotePhoto != 'defaultProfile')
          ? remotePhoto
          : (sameUserCachedPhoto ?? providerFallbackPhoto),
    );

    await UserSession.instance.saveAuthenticatedUser(
      initialUser,
      session: session,
      isNewSignUp: false,
    );

    SkyTrailsUser? serverUser;
    try {
      serverUser = await UserSyncService.instance.fetchUser(authUser.userId);
    } catch (_) {}

    final serverPhoto = serverUser?.profilePhoto.trim();
    final resolvedPhoto = _firstValidPhoto([
          serverPhoto,
          remotePhoto,
          sameUserCachedPhoto,
        ]) ??
        providerFallbackPhoto;

    final resolvedName = _firstNonEmpty([
          serverUser?.name,
          authUser.name,
          sameUser ? cached?.name : null,
        ]) ??
        'User';

    final finalUser = SkyTrailsUser(
      userId: authUser.userId,
      name: resolvedName,
      gender: serverUser?.gender ?? authUser.gender,
      email: authUser.email.isEmpty ? (serverUser?.email ?? '') : authUser.email,
      profilePhoto: resolvedPhoto,
    );

    await UserSession.instance.saveAuthenticatedUser(
      finalUser,
      session: session,
      isNewSignUp: false,
    );

    if ((serverPhoto == null ||
            serverPhoto.isEmpty ||
            serverPhoto == 'defaultProfile') &&
        (remotePhoto.isEmpty || remotePhoto == 'defaultProfile')) {
      try {
        await AuthService.instance.updateUserProfilePhotoMetadata(resolvedPhoto);
      } catch (_) {}
    }

    _handleAuthenticated();
  }

  Future<void> _showAuthError(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign In Failed'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  static String? _firstNonEmpty(List<String?> values) {
    for (final v in values) {
      final t = v?.trim();
      if (t != null && t.isNotEmpty) return t;
    }
    return null;
  }

  static String? _firstValidPhoto(List<String?> values) {
    for (final v in values) {
      final t = v?.trim();
      if (t != null && t.isNotEmpty && t != 'defaultProfile') return t;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isSignup = _selectedSegment == 1;
    final googleLabel =
        isSignup ? 'Sign up with Google' : 'Continue with Google';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 10),
                      Center(
                        child: Image.asset(
                          'assets/images/brand_logo.png',
                          width: 100,
                          height: 100,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'S K Y T R A I L S',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.systemBlue,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment<int>(value: 0, label: Text('Login')),
                          ButtonSegment<int>(value: 1, label: Text('Signup')),
                        ],
                        selected: {_selectedSegment},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            setState(() => _selectedSegment = selection.first);
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      if (_selectedSegment == 0)
                        LoginView(onAuthenticated: _handleAuthenticated)
                      else
                        SignupView(onAuthenticated: _handleAuthenticated),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Divider(
                              color: Theme.of(context).dividerColor,
                              thickness: 0.8,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              'or',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.6),
                                  ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              color: Theme.of(context).dividerColor,
                              thickness: 0.8,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 50,
                        child: FilledButton.icon(
                          onPressed: _isSocialLoading
                              ? null
                              : () => _signInWithProvider(OAuthProvider.google),
                          style: FilledButton.styleFrom(
                            backgroundColor: isDark
                                ? const Color(0xFF1C1C1E)
                                : const Color(0xFFF2F2F7),
                            foregroundColor:
                                Theme.of(context).colorScheme.onSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: Theme.of(context)
                                    .dividerColor
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                          ),
                          icon: Image.asset(
                            'assets/images/google.png',
                            width: 20,
                            height: 20,
                            fit: BoxFit.contain,
                          ),
                          label: Text(
                            googleLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (widget.showCloseButton)
              Positioned(
                top: 10,
                right: 10,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: Icon(
                    Icons.cancel,
                    size: 30,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.45),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
