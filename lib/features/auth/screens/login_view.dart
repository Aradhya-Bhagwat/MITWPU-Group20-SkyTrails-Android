import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../../core/config/supabase_config.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/user_session.dart';
import '../services/user_sync_service.dart';
import '../widgets/otp_input_field.dart';

/// Email OTP Login view matching iOS `LoginViewController.swift`.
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
  final _otpKey = GlobalKey<OtpInputFieldState>();

  bool _isOtpRequired = false;
  bool _isLoading = false;
  String? _pendingEmail;
  String _otpValue = '';
  int _resendSecondsRemaining = 0;
  Timer? _resendTimer;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() {
      _resendSecondsRemaining = SupabaseConfig.otpResendCooldownSeconds;
    });
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_resendSecondsRemaining <= 1) {
          _resendSecondsRemaining = 0;
          timer.cancel();
        } else {
          _resendSecondsRemaining--;
        }
      });
    });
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
    final msg = error.toString().replaceFirst('Exception: ', '');
    final lower = msg.toLowerCase();
    if (lower.contains('rate limit') || lower.contains('too many')) {
      return 'Too many OTP requests. Please wait a minute and try again.';
    }
    return msg;
  }

  Future<void> _sendOtp() async {
    final email = _emailController.text.trim().toLowerCase();
    if (email.isEmpty) {
      await _showAlert('Please enter your email');
      return;
    }
    if (!isValidEmail(email)) {
      await _showAlert('Invalid email');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final exists = await AuthService.instance.userExists(email);
      if (!exists) {
        await _showAlert('No account found. Please sign up first.');
        return;
      }

      await AuthService.instance.sendOtp(email: email, createUser: false);
      if (!mounted) return;
      setState(() {
        _pendingEmail = email;
        _isOtpRequired = true;
        _otpValue = '';
      });
      _otpKey.currentState?.clear();
      _startResendCooldown();
      await _showAlert(
        'OTP sent. Enter the ${SupabaseConfig.otpLength}-digit OTP from your email.',
      );
    } catch (e) {
      await _showAlert(_mapLoginError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _verifyOtp() async {
    final email = _pendingEmail ?? _emailController.text.trim().toLowerCase();
    if (email.isEmpty) {
      await _showAlert('Email is required');
      return;
    }

    final token = (_otpKey.currentState?.text ?? _otpValue).trim();
    if (token.length != SupabaseConfig.otpLength) {
      await _showAlert('Please enter the ${SupabaseConfig.otpLength}-digit OTP');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final result = await AuthService.instance.verifyOtp(
        email: email,
        token: token,
      );

      SkyTrailsUser? serverProfile;
      try {
        serverProfile = await UserSyncService.instance.fetchUser(result.user.userId);
      } catch (_) {}

      final cachedUser = UserSession.instance.currentUser;
      final displayName = (cachedUser != null && cachedUser.email == email)
          ? cachedUser.name
          : (serverProfile?.name.trim().isNotEmpty == true
              ? serverProfile!.name
              : result.user.name);

      final resolvedUser = SkyTrailsUser(
        userId: result.user.userId,
        name: displayName,
        gender: serverProfile?.gender ?? result.user.gender,
        email: result.user.email,
        profilePhoto: serverProfile?.profilePhoto ?? result.user.profilePhoto,
      );

      await UserSession.instance.saveAuthenticatedUser(
        resolvedUser,
        session: result.session,
        isNewSignUp: false,
      );

      if (mounted) widget.onAuthenticated();
    } catch (e) {
      await _showAlert(_mapLoginError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resendLabel = _resendSecondsRemaining > 0
        ? "Didn't get OTP? Check spam • Resend in ${_resendSecondsRemaining}s"
        : "Didn't get OTP? Check spam • Resend OTP";

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _emailController,
          enabled: !_isOtpRequired && !_isLoading,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            hintText: 'Email',
          ),
        ),
        if (_isOtpRequired) ...[
          const SizedBox(height: 16),
          OtpInputField(
            key: _otpKey,
            digitCount: SupabaseConfig.otpLength,
            onChanged: (val) => _otpValue = val,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: (_resendSecondsRemaining == 0 && !_isLoading) ? _sendOtp : null,
              child: Text(
                resendLabel,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: _isLoading
                ? null
                : (_isOtpRequired ? _verifyOtp : _sendOtp),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    _isOtpRequired ? 'Verify OTP' : 'Send OTP',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
          ),
        ),
      ],
    );
  }
}
