import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/services/device_session_service.dart';
import '../../home/services/home_repository.dart';
import '../../identification/services/identification_manager.dart';
import '../../watchlist/services/watchlist_repository.dart';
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

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  SkyTrailsUser? _currentUser;
  bool _testBypassAuthCheck = false;
  SkyTrailsUser? get currentUser => isAuthenticated ? _currentUser : null;

  bool get isAuthenticated =>
      _currentUser != null &&
      (_testBypassAuthCheck ||
          Supabase.instance.client.auth.currentSession != null);

  @visibleForTesting
  void setUserForTesting(SkyTrailsUser? user) {
    _currentUser = user;
    _testBypassAuthCheck = user != null;
    notifyListeners();
  }

  /// Returns the current Supabase access token from the live session or secure storage.
  Future<String?> getAccessToken() async {
    try {
      final live = Supabase.instance.client.auth.currentSession?.accessToken;
      if (live != null && live.isNotEmpty) return live;
    } catch (_) {}
    try {
      return await _secureStorage.read(key: _accessTokenKey);
    } catch (_) {
      return null;
    }
  }

  String? get currentAccessTokenSync {
    try {
      return Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  Future<void> init() async {
    String? raw;
    try {
      raw = await _secureStorage.read(key: _userKey);
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    if (raw == null || raw.isEmpty) {
      final legacyRaw = prefs.getString(_userKey);
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        raw = legacyRaw;
        try {
          await _secureStorage.write(key: _userKey, value: legacyRaw);
          await prefs.remove(_userKey);
        } catch (_) {}
      }
    } else if (prefs.containsKey(_userKey)) {
      await prefs.remove(_userKey);
    }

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
      final authDerived = AuthService.instance.userFromAuthUser(session.user);
      final cached = (_currentUser?.userId == session.user.id)
          ? _currentUser
          : null;

      final resolvedName = _firstNonEmpty([
            cached?.name,
            authDerived.name,
          ]) ??
          'User';
      final resolvedPhoto = _firstValidPhoto([
            cached?.profilePhoto,
            authDerived.profilePhoto,
          ]) ??
          'defaultProfile';

      _currentUser = SkyTrailsUser(
        userId: session.user.id,
        name: resolvedName,
        gender: cached?.gender ?? authDerived.gender,
        email: authDerived.email,
        profilePhoto: resolvedPhoto,
      );
      await saveUser(_currentUser!);
      await syncProfileWithServer();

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
    final encoded = jsonEncode(user.toJson());
    try {
      await _secureStorage.write(key: _userKey, value: encoded);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_userKey);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SecureStorage user write fallback: $e');
      }
    }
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

    try {
      await UserSyncService.instance.upsertUser(user);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('UserSession upsertUser error: $e');
      }
    }

    final allowed =
        await DeviceSessionService.instance.registerSession(user.userId);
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
      final cached = (_currentUser?.userId == userId) ? _currentUser : null;
      final resolvedPhoto = _firstValidPhoto([
            remote.profilePhoto,
            cached?.profilePhoto,
          ]) ??
          'defaultProfile';
      await saveUser(
        remote.copyWith(
          name: _firstNonEmpty([remote.name, cached?.name]) ?? remote.name,
          profilePhoto: resolvedPhoto,
        ),
      );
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
      await _secureStorage.write(
          key: _accessTokenKey, value: session.accessToken);
      if (session.refreshToken != null) {
        await _secureStorage.write(
          key: _refreshTokenKey,
          value: session.refreshToken,
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SecureStorage write error: $e');
      }
    }
  }

  Future<void> logout() async {
    await DeviceSessionService.instance.revokeCurrentSession();
    try {
      await AuthService.instance.signOut();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('AuthService.signOut error: $e');
      }
    }

    await _clearLocalCredentials();
    _currentUser = null;
    notifyListeners();
  }

  /// Deterministically clears all local credentials and cached user data
  /// after server-side account deletion succeeds (never revoking the deleted session remotely).
  Future<void> completeLocalDeletionCleanup() async {
    await DeviceSessionService.instance.clearLocalSessionReference();
    await _clearLocalCredentials();
    try {
      await AuthService.instance.signOut();
    } catch (_) {}
    _currentUser = null;
    notifyListeners();
  }

  Future<void> _clearLocalCredentials() async {
    try {
      await _secureStorage.delete(key: _accessTokenKey);
      await _secureStorage.delete(key: _refreshTokenKey);
      await _secureStorage.delete(key: _userKey);
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_userKey);
      await prefs.remove(_isNewSignUpKey);
      await prefs.remove(_hasCompletedOnboardingKey);
    } catch (_) {}

    await IdentificationManager.instance.clearLocalSessionState();
    await WatchlistRepository.instance.clearLocalUserData();
    HomeRepository.instance.invalidateCache();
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
}
