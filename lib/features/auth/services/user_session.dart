import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/device_session_service.dart';
import '../models/user_model.dart';
import 'auth_service.dart';
import 'user_sync_service.dart';

/// Manages authenticated user state, secure token storage, and profile syncing,
/// matching iOS `UserSession.swift`.
class UserSession extends ChangeNotifier {
  UserSession._();
  static final UserSession instance = UserSession._();

  static const String _userKey = 'loggedInUser';
  static const String _accessTokenKey = 'supabase_access_token';
  static const String _refreshTokenKey = 'supabase_refresh_token';
  static const String _isNewSignUpKey = 'isNewSignUp';
  static const String _hasCompletedOnboardingKey = 'hasCompletedOnboarding';

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  SkyTrailsUser? _currentUser;
  bool _testBypassAuthCheck = false;
  SkyTrailsUser? get currentUser => isAuthenticated ? _currentUser : null;

  bool get isAuthenticated =>
      _currentUser != null &&
      (_testBypassAuthCheck || Supabase.instance.client.auth.currentSession != null);

  @visibleForTesting
  void setUserForTesting(SkyTrailsUser? user) {
    _currentUser = user;
    _testBypassAuthCheck = user != null;
    notifyListeners();
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        _currentUser = SkyTrailsUser.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } catch (_) {
        _currentUser = null;
      }
    }

    final session = Supabase.instance.client.auth.currentSession;
    if (session != null) {
      await _persistTokens(session);
      if (_currentUser == null) {
        final serverProfile = await _tryFetchProfile(session.user.id);
        final email = session.user.email ?? '';
        final fallback = email.split('@').first;
        _currentUser = serverProfile ??
            SkyTrailsUser(
              userId: session.user.id,
              name: fallback.isNotEmpty ? fallback : 'User',
              gender: 'Not Specified',
              email: email,
              profilePhoto: 'defaultProfile',
            );
        await saveUser(_currentUser!);
      } else {
        await syncProfileWithServer();
      }
      final valid = await DeviceSessionService.instance
          .validateCurrentSession(session.user.id);
      if (!valid) {
        await logout();
        return;
      }
    }

    notifyListeners();
  }

  Future<void> saveUser(SkyTrailsUser user) async {
    _currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userKey, jsonEncode(user.toJson()));
    notifyListeners();
  }

  Future<void> saveAuthenticatedUser(
    SkyTrailsUser user, {
    Session? session,
    required bool isNewSignUp,
  }) async {
    await saveUser(user);
    if (session != null) {
      await _persistTokens(session);
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isNewSignUpKey, isNewSignUp);
    await prefs.setBool(_hasCompletedOnboardingKey, !isNewSignUp);

    notifyListeners();

    // Sync user row & register device session in background
    try {
      await UserSyncService.instance.upsertUser(user);
    } catch (e) {
      debugPrint('UserSession upsertUser error: $e');
    }

    final allowed = await DeviceSessionService.instance.registerSession(user.userId);
    if (!allowed) {
      await logout();
    }
  }

  Future<void> syncProfileWithServer() async {
    final userId = _currentUser?.userId ??
        Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    final remote = await _tryFetchProfile(userId);
    if (remote != null) {
      await saveUser(remote);
    }
  }

  Future<SkyTrailsUser?> _tryFetchProfile(String userId) async {
    try {
      return await UserSyncService.instance.fetchUser(userId);
    } catch (_) {
      return null;
    }
  }

  Future<void> _persistTokens(Session session) async {
    try {
      await _secureStorage.write(key: _accessTokenKey, value: session.accessToken);
      if (session.refreshToken != null) {
        await _secureStorage.write(
          key: _refreshTokenKey,
          value: session.refreshToken,
        );
      }
    } catch (e) {
      debugPrint('SecureStorage write error: $e');
    }
  }

  Future<void> logout() async {
    await DeviceSessionService.instance.revokeCurrentSession();
    try {
      await AuthService.instance.signOut();
    } catch (e) {
      debugPrint('AuthService.signOut error: $e');
    }

    try {
      await _secureStorage.delete(key: _accessTokenKey);
      await _secureStorage.delete(key: _refreshTokenKey);
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
    _currentUser = null;
    notifyListeners();
  }
}
