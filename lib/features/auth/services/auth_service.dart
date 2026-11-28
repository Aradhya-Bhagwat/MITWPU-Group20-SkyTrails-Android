import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';

/// Email validation helper matching iOS `String.isValidEmail`.
bool isValidEmail(String email) {
  final regex = RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');
  return regex.hasMatch(email.trim());
}

/// Supabase authentication service matching iOS `SupabaseAuthService.swift`.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  SupabaseClient get _client => Supabase.instance.client;

  /// Checks whether an email is already registered via `check_user_email_exists` RPC,
  /// falling back to querying `public.users` just like iOS `SupabaseAuthService.userExists`.
  Future<bool> userExists(String email) async {
    final normalized = email.trim().toLowerCase();
    try {
      final result = await _client.rpc(
        'check_user_email_exists',
        params: {'input_email': normalized},
      );
      if (result is bool) return result;
    } catch (_) {
      // Fallback to direct table query below
    }

    final rows = await _client
        .from('users')
        .select('user_id')
        .eq('email', normalized)
        .limit(1);
    return rows.isNotEmpty;
  }

  /// Sends a 6-digit email OTP.
  Future<void> sendOtp({
    required String email,
    required bool createUser,
    Map<String, dynamic>? metadata,
  }) async {
    await _client.auth.signInWithOtp(
      email: email.trim().toLowerCase(),
      shouldCreateUser: createUser,
      data: metadata,
    );
  }

  /// Verifies the email OTP and returns the authenticated [SkyTrailsUser] + [Session].
  Future<({SkyTrailsUser user, Session session})> verifyOtp({
    required String email,
    required String token,
  }) async {
    final response = await _client.auth.verifyOTP(
      email: email.trim().toLowerCase(),
      token: token.trim(),
      type: OtpType.email,
    );

    final session = response.session;
    final authUser = response.user ?? session?.user;
    if (session == null || authUser == null) {
      throw const AuthException('Unexpected response from auth server.');
    }

    final meta = authUser.userMetadata ?? {};
    final resolvedEmail = authUser.email ?? email.trim().toLowerCase();
    final fallbackName = resolvedEmail.split('@').first;
    final displayName = (meta['name'] ??
            meta['full_name'] ??
            (fallbackName.isNotEmpty ? fallbackName : 'User'))
        .toString();

    final user = SkyTrailsUser(
      userId: authUser.id,
      name: displayName,
      gender: (meta['gender'] ?? 'Not Specified').toString(),
      email: resolvedEmail,
      profilePhoto:
          (meta['avatar_url'] ?? meta['profile_photo'] ?? 'defaultProfile')
              .toString(),
    );

    return (user: user, session: session);
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
