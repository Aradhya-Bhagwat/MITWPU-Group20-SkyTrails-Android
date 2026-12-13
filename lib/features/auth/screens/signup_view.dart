import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/user_session.dart';
import 'terms_screen.dart';

/// Email & Password Sign Up view matching iOS `SignUpViewController.swift`.
class SignupView extends StatefulWidget {
  final VoidCallback onAuthenticated;

  const SignupView({
    super.key,
    required this.onAuthenticated,
  });

  @override
  State<SignupView> createState() => _SignupViewState();
}

class _SignupViewState extends State<SignupView> {
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _showAlert(String message, {VoidCallback? onOk}) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              onOk?.call();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  String _mapSignupError(Object error) {
    final msg = error is AuthException
        ? error.message
        : error.toString().replaceFirst('Exception: ', '');
    final lower = msg.toLowerCase();
    if (lower.contains('already') &&
        (lower.contains('registered') ||
            lower.contains('exists') ||
            lower.contains('signup'))) {
      return 'Account already exists. Please log in instead.';
    }
    if ((lower.contains('email') && lower.contains('already')) ||
        lower.contains('already registered') ||
        lower.contains('user already exists')) {
      return 'Account already exists. Please log in instead.';
    }
    return msg;
  }

  Future<void> _createPasswordAccount() async {
    final first = _firstNameController.text.trim();
    final last = _lastNameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (first.isEmpty ||
        last.isEmpty ||
        !isValidEmail(email) ||
        password.length < 8 ||
        confirmPassword.isEmpty) {
      await _showAlert(
        'Enter your name and a valid email, then enter a password of at least 8 characters and confirm it',
      );
      return;
    }

    if (password != confirmPassword) {
      await _showAlert('Passwords do not match');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final fullName = '$first $last';
      final result = await AuthService.instance.signUp(
        name: fullName,
        email: email,
        password: password,
      );

      final session = result.session;
      if (session == null) {
        await _showAlert(
          'Account created. Email confirmation is enabled in Supabase; configure email delivery to finish signing in.',
        );
        return;
      }

      final user = SkyTrailsUser(
        userId: result.user.userId,
        name: result.user.name.isNotEmpty ? result.user.name : fullName,
        gender: result.user.gender,
        email: result.user.email.isEmpty ? email : result.user.email,
        profilePhoto: result.user.profilePhoto,
      );

      await UserSession.instance.saveAuthenticatedUser(
        user,
        session: session,
        isNewSignUp: true,
      );

      if (mounted) widget.onAuthenticated();
    } catch (e) {
      await _showAlert(_mapSignupError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _firstNameController,
          enabled: !_isLoading,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'First Name'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _lastNameController,
          enabled: !_isLoading,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'Last Name'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _emailController,
          enabled: !_isLoading,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'Email'),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _passwordController,
          enabled: !_isLoading,
          obscureText: true,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            hintText: 'Password (8 characters minimum)',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _confirmPasswordController,
          enabled: !_isLoading,
          obscureText: true,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _isLoading ? null : _createPasswordAccount(),
          decoration: const InputDecoration(hintText: 'Confirm password'),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: _isLoading ? null : _createPasswordAccount,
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
                    'Create Account',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: TextButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TermsScreen(),
                ),
              );
            },
            child: const Text(
              'Terms and Conditions',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
