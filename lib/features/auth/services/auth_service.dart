import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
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

  /// Builds a [SkyTrailsUser] from a Supabase [User], matching iOS `SupabaseUserResponse`.
  SkyTrailsUser userFromAuthUser(User authUser, {String? fallbackEmail}) {
    final meta = authUser.userMetadata ?? <String, dynamic>{};
    final resolvedEmail =
        (authUser.email != null && authUser.email!.isNotEmpty)
            ? authUser.email!
            : (fallbackEmail ?? '');

    final given = (meta['given_name'] ?? '').toString().trim();
    final family = (meta['family_name'] ?? '').toString().trim();
    final composed = [given, family].where((s) => s.isNotEmpty).join(' ');

    final fallbackPrefix = resolvedEmail.split('@').first;
    final rawName = meta['name'] ??
        meta['full_name'] ??
        (composed.isNotEmpty ? composed : null) ??
        meta['given_name'] ??
        meta['family_name'] ??
        meta['preferred_username'] ??
        (fallbackPrefix.isNotEmpty ? fallbackPrefix : 'User');

    final rawPhoto = meta['avatar_url'] ??
        meta['picture'] ??
        meta['profile_image'] ??
        meta['photo_url'] ??
        meta['profile_photo'] ??
        'defaultProfile';

    return SkyTrailsUser(
      userId: authUser.id,
      name: rawName.toString(),
      gender: (meta['gender'] ?? 'Not Specified').toString(),
      email: resolvedEmail,
      profilePhoto: rawPhoto.toString(),
    );
  }

  /// Signs up with email, password, and display name.
  Future<({SkyTrailsUser user, Session? session})> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      data: {'name': name.trim()},
    );

    final authUser = response.user ?? response.session?.user;
    if (authUser == null) {
      throw const AuthException('Unexpected response from auth server.');
    }

    return (
      user: userFromAuthUser(authUser, fallbackEmail: email.trim().toLowerCase()),
      session: response.session,
    );
  }

  /// Signs in with email and password.
  Future<({SkyTrailsUser user, Session session})> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );

    final session = response.session;
    final authUser = response.user ?? session?.user;
    if (session == null || authUser == null) {
      throw const AuthException('Unexpected response from auth server.');
    }

    return (
      user: userFromAuthUser(authUser, fallbackEmail: email.trim().toLowerCase()),
      session: session,
    );
  }

  /// Updates the current user's password (used after OTP verification in Forgot Password).
  Future<void> updateUserPassword(String newPassword) async {
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  /// Updates `avatar_url` in Supabase Auth user metadata, matching iOS `updateUserProfilePhotoMetadata`.
  Future<void> updateUserProfilePhotoMetadata(String profilePhoto) async {
    await _client.auth.updateUser(
      UserAttributes(data: {'avatar_url': profilePhoto}),
    );
  }

  /// Launches OAuth sign-in flow (Google / Apple) with PKCE redirect to `skytrails://auth/callback`.
  Future<bool> signInWithOAuth(OAuthProvider provider) async {
    return _client.auth.signInWithOAuth(
      provider,
      redirectTo: SupabaseConfig.redirectUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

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

    return (
      user: userFromAuthUser(authUser, fallbackEmail: email.trim().toLowerCase()),
      session: session,
    );
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
