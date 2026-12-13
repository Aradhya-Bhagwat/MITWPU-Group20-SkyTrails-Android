import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/user_session.dart';
import '../services/user_sync_service.dart';
import 'forgot_password_screen.dart';

/// Email & Password Login view matching iOS `LoginViewController.swift`.
class LoginView extends StatefulWidget {
  final VoidCallback onAuthenticated;

  const LoginView({
    super.key,
    required this.onAuthenticated,
  });

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _showAlert(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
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

  String _mapLoginError(Object error) {
    if (error is AuthException) return error.message;
    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _signInWithPassword() async {
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    if (!isValidEmail(email) || password.isEmpty) {
      await _showAlert('Enter a valid email and password');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final result = await AuthService.instance.signIn(
        email: email,
        password: password,
      );
      await _finishSignIn(
        authUser: result.user,
        session: result.session,
        email: email,
      );
    } catch (e) {
      await _showAlert(_mapLoginError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _finishSignIn({
    required SkyTrailsUser authUser,
    required Session session,
    required String email,
  }) async {
    SkyTrailsUser? serverProfile;
    try {
      serverProfile = await UserSyncService.instance.fetchUser(authUser.userId);
    } catch (_) {}

    final cachedUser = UserSession.instance.currentUser;
    final sameUser = cachedUser?.userId == authUser.userId;

    final resolvedName = _firstNonEmpty([
          serverProfile?.name,
          authUser.name,
          sameUser ? cachedUser?.name : null,
        ]) ??
        _fallbackName(authUser.email.isEmpty ? email : authUser.email);

    final resolvedPhoto = _firstValidPhoto([
          serverProfile?.profilePhoto,
          authUser.profilePhoto,
          sameUser ? cachedUser?.profilePhoto : null,
        ]) ??
        'defaultProfile';

    final resolvedUser = SkyTrailsUser(
      userId: authUser.userId,
      name: resolvedName,
      gender: serverProfile?.gender ??
          authUser.gender,
      email: authUser.email.isEmpty ? email : authUser.email,
      profilePhoto: resolvedPhoto,
    );

    await UserSession.instance.saveAuthenticatedUser(
      resolvedUser,
      session: session,
      isNewSignUp: false,
    );

    if (mounted) widget.onAuthenticated();
  }

  void _openForgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ForgotPasswordScreen(
          prefilledEmail: _emailController.text.trim(),
          onPasswordResetSuccess: (email, user, session) {
            _finishSignIn(authUser: user, session: session, email: email);
          },
        ),
      ),
    );
  }

  static String? _firstNonEmpty(List<String?> values) {
    for (final v in values) {
      final trimmed = v?.trim();
      if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }

  static String? _firstValidPhoto(List<String?> values) {
    for (final v in values) {
      final trimmed = v?.trim();
      if (trimmed != null &&
          trimmed.isNotEmpty &&
          trimmed != 'defaultProfile') {
        return trimmed;
      }
    }
    return null;
  }

  static String _fallbackName(String email) {
    final prefix = email.split('@').first;
    return prefix.isEmpty ? 'User' : prefix;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _emailController,
          enabled: !_isLoading,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            hintText: 'Email',
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _passwordController,
          enabled: !_isLoading,
          obscureText: true,
          autocorrect: false,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _isLoading ? null : _signInWithPassword(),
          decoration: const InputDecoration(
            hintText: 'Password',
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _isLoading ? null : _openForgotPassword,
            child: const Text(
              'Forgot Password?',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: _isLoading ? null : _signInWithPassword,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Sign In',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ],
    );
  }
}
