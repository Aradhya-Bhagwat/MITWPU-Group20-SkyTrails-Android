import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../../core/config/supabase_config.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/user_session.dart';
import '../widgets/otp_input_field.dart';
import 'terms_screen.dart';

/// Email OTP Sign Up view matching iOS `SignUpViewController.swift`.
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
    _firstNameController.dispose();
    _lastNameController.dispose();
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

  Future<void> _sendOtp() async {
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();

    if (firstName.isEmpty || lastName.isEmpty || email.isEmpty) {
      await _showAlert('Please enter first name, last name and email');
      return;
    }
    if (!isValidEmail(email)) {
      await _showAlert('Invalid email address');
      return;
    }

    final fullName = '$firstName $lastName';
    setState(() => _isLoading = true);

    try {
      final exists = await AuthService.instance.userExists(email);
      if (exists) {
        await _showAlert('Account already exists. Please log in instead.');
        return;
      }

      await AuthService.instance.sendOtp(
        email: email,
        createUser: true,
        metadata: {
          'name': fullName,
          'first_name': firstName,
          'last_name': lastName,
        },
      );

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
      await _showAlert(e.toString().replaceFirst('Exception: ', ''));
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

    final fullName = [
      _firstNameController.text.trim(),
      _lastNameController.text.trim(),
    ].where((s) => s.isNotEmpty).join(' ');

    setState(() => _isLoading = true);
    try {
      final result = await AuthService.instance.verifyOtp(
        email: email,
        token: token,
      );

      final user = SkyTrailsUser(
        userId: result.user.userId,
        name: fullName.isNotEmpty ? fullName : result.user.name,
        gender: result.user.gender,
        email: result.user.email,
        profilePhoto: result.user.profilePhoto,
      );

      await UserSession.instance.saveAuthenticatedUser(
        user,
        session: result.session,
        isNewSignUp: true,
      );

      if (!mounted) return;
      await _showAlert(
        'Account created successfully!',
        onOk: widget.onAuthenticated,
      );
    } catch (e) {
      await _showAlert(e.toString().replaceFirst('Exception: ', ''));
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
          controller: _firstNameController,
          enabled: !_isOtpRequired && !_isLoading,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'First Name'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _lastNameController,
          enabled: !_isOtpRequired && !_isLoading,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'Last Name'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _emailController,
          enabled: !_isOtpRequired && !_isLoading,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(hintText: 'Email'),
        ),
        if (_isOtpRequired) ...[
          const SizedBox(height: 16),
          OtpInputField(
            key: _otpKey,
            digitCount: SupabaseConfig.otpLength,
            onChanged: (val) => _otpValue = val,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: (_resendSecondsRemaining == 0 && !_isLoading) ? _sendOtp : null,
            child: Text(resendLabel, style: const TextStyle(fontSize: 12)),
          ),
        ],
        const SizedBox(height: 18),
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
        const SizedBox(height: 8),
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
