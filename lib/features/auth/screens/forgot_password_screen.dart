import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../widgets/otp_input_field.dart';

enum _ResetStep { enterEmail, verifyOtp, setNewPassword }

/// Password reset flow matching iOS `ForgotPasswordViewController.swift`.
class ForgotPasswordScreen extends StatefulWidget {
  final String? prefilledEmail;
  final void Function(String email, SkyTrailsUser user, Session session)?
      onPasswordResetSuccess;

  const ForgotPasswordScreen({
    super.key,
    this.prefilledEmail,
    this.onPasswordResetSuccess,
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _otpKey = GlobalKey<OtpInputFieldState>();

  _ResetStep _step = _ResetStep.enterEmail;
  String _verifiedEmail = '';
  String _otpValue = '';
  ({SkyTrailsUser user, Session session})? _verifiedAuthResult;

  bool _isLoading = false;
  int _resendSecondsRemaining = 0;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    final prefilled = widget.prefilledEmail?.trim();
    if (prefilled != null && prefilled.isNotEmpty) {
      _emailController.text = prefilled;
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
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

  Future<void> _showAlert(String title, String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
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

  Future<void> _sendResetOtp() async {
    final raw =
        _step == _ResetStep.enterEmail ? _emailController.text : _verifiedEmail;
    final email = raw.trim().toLowerCase();
    if (email.isEmpty || !isValidEmail(email)) {
      await _showAlert('Invalid Email', 'Please enter a valid email address.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      await AuthService.instance.sendOtp(email: email, createUser: false);
    } catch (e) {
      final msg = e.toString().toLowerCase();
      // Do not reveal whether an email is registered (prevent account enumeration).
      final isUserMissing = msg.contains('signups not allowed') ||
          msg.contains('user not found') ||
          msg.contains('not found');
      if (!isUserMissing) {
        await _showAlert(
          'Could Not Send OTP',
          'Unable to process your request right now. Please try again shortly.',
        );
        if (mounted) setState(() => _isLoading = false);
        return;
      }
    }

    if (!mounted) return;
    setState(() {
      _verifiedEmail = email;
      _step = _ResetStep.verifyOtp;
      _otpValue = '';
      _isLoading = false;
    });
    _otpKey.currentState?.clear();
    _startResendCooldown();
  }

  Future<void> _verifyResetOtp() async {
    final token = (_otpKey.currentState?.text ?? _otpValue).trim();
    if (token.length != SupabaseConfig.otpLength) {
      await _showAlert(
        'Invalid Code',
        'Please enter the ${SupabaseConfig.otpLength}-digit OTP from your email.',
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final result = await AuthService.instance.verifyOtp(
        email: _verifiedEmail,
        token: token,
      );
      _resendTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _verifiedAuthResult = result;
        _step = _ResetStep.setNewPassword;
      });
    } catch (e) {
      await _showAlert(
        'Verification Failed',
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitNewPassword() async {
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (newPassword.length < 8) {
      await _showAlert(
        'Weak Password',
        'Password must be at least 8 characters long.',
      );
      return;
    }
    if (newPassword != confirmPassword) {
      await _showAlert(
        'Passwords Do Not Match',
        'Please make sure both password fields match.',
      );
      return;
    }

    final authResult = _verifiedAuthResult;
    if (authResult == null) {
      await _showAlert('Session Expired', 'Please verify your OTP again.');
      if (mounted) setState(() => _step = _ResetStep.enterEmail);
      return;
    }

    setState(() => _isLoading = true);
    try {
      await AuthService.instance.updateUserPassword(newPassword);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Password Updated'),
          content: const Text(
            'Your password has been reset. You are now signed in.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop();
                widget.onPasswordResetSuccess?.call(
                  _verifiedEmail,
                  authResult.user,
                  authResult.session,
                );
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      );
    } catch (e) {
      await _showAlert(
        'Reset Failed',
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String titleText;
    final String subtitleText;
    final String buttonText;
    final VoidCallback onPrimary;

    switch (_step) {
      case _ResetStep.enterEmail:
        titleText = 'Forgot your password?';
        subtitleText =
            "Enter your registered email address and we'll send a ${SupabaseConfig.otpLength}-digit verification code.";
        buttonText = 'Send OTP';
        onPrimary = _sendResetOtp;
      case _ResetStep.verifyOtp:
        titleText = 'Enter verification code';
        subtitleText =
            'If an account exists for $_verifiedEmail, enter the ${SupabaseConfig.otpLength}-digit OTP sent to your inbox.';
        buttonText = 'Verify OTP';
        onPrimary = _verifyResetOtp;
      case _ResetStep.setNewPassword:
        titleText = 'Create a new password';
        subtitleText = 'Choose a strong password for $_verifiedEmail.';
        buttonText = 'Update Password';
        onPrimary = _submitNewPassword;
    }

    final resendLabel = _resendSecondsRemaining > 0
        ? 'Resend OTP in ${_resendSecondsRemaining}s'
        : 'Resend OTP';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reset Password'),
        leading: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        leadingWidth: 80,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                titleText,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitleText,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.65),
                    ),
              ),
              const SizedBox(height: 20),
              if (_step != _ResetStep.setNewPassword) ...[
                TextField(
                  controller: _emailController,
                  enabled: _step == _ResetStep.enterEmail && !_isLoading,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(hintText: 'Email'),
                ),
                const SizedBox(height: 14),
              ],
              if (_step == _ResetStep.verifyOtp) ...[
                OtpInputField(
                  key: _otpKey,
                  digitCount: SupabaseConfig.otpLength,
                  onChanged: (val) => _otpValue = val,
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: (_resendSecondsRemaining == 0 && !_isLoading)
                        ? _sendResetOtp
                        : null,
                    child: Text(resendLabel),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (_step == _ResetStep.setNewPassword) ...[
                TextField(
                  controller: _newPasswordController,
                  enabled: !_isLoading,
                  obscureText: true,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    hintText: 'New Password (min 8 characters)',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _confirmPasswordController,
                  enabled: !_isLoading,
                  obscureText: true,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    hintText: 'Confirm New Password',
                  ),
                ),
                const SizedBox(height: 20),
              ],
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _isLoading ? null : onPrimary,
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          buttonText,
                          style: const TextStyle(fontWeight: FontWeight.w600),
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
