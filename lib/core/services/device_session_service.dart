import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Enforces the 2-device active session limit matching iOS `DeviceSessionService.swift`.
class DeviceSessionService {
  DeviceSessionService._();
  static final DeviceSessionService instance = DeviceSessionService._();

  static const int maxAllowedDevices = 2;
  static const String _deviceIdKey = 'skytrails_device_id';
  static const String _sessionRowIdKey = 'skytrails_device_session_row_id';

  SupabaseClient get _client => Supabase.instance.client;

  String get _platformName {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    return 'desktop';
  }

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;

    final newId = const Uuid().v4();
    await prefs.setString(_deviceIdKey, newId);
    return newId;
  }

  /// Registers the current device in `user_device_sessions` and revokes oldest sessions if > 2.
  Future<bool> registerSession(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final deviceId = await getOrCreateDeviceId();
      final nowIso = DateTime.now().toUtc().toIso8601String();

      final existing = await _client
          .from('user_device_sessions')
          .select('id')
          .eq('user_id', userId)
          .eq('device_id', deviceId)
          .isFilter('revoked_at', null)
          .limit(1);

      String rowId;
      if (existing.isNotEmpty) {
        rowId = existing.first['id'].toString();
        await _client.from('user_device_sessions').update({
          'last_seen_at': nowIso,
          'platform': _platformName,
          'app_version': '1.0.0',
        }).eq('id', rowId);
      } else {
        rowId = const Uuid().v4();
        await _client.from('user_device_sessions').insert({
          'id': rowId,
          'user_id': userId,
          'device_id': deviceId,
          'platform': _platformName,
          'app_version': '1.0.0',
          'created_at': nowIso,
          'last_seen_at': nowIso,
        });
      }

      await prefs.setString(_sessionRowIdKey, rowId);
      await _enforceDeviceLimit(userId);
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('DeviceSessionService.registerSession error: $e');
      }
      // Do not lock out the user if the device session table is unreachable.
      return true;
    }
  }

  Future<void> _enforceDeviceLimit(String userId) async {
    final activeRows = await _client
        .from('user_device_sessions')
        .select('id, created_at')
        .eq('user_id', userId)
        .isFilter('revoked_at', null)
        .order('created_at', ascending: true);

    if (activeRows.length <= maxAllowedDevices) return;

    final excess = activeRows.length - maxAllowedDevices;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (var i = 0; i < excess; i++) {
      final oldId = activeRows[i]['id'].toString();
      await _client
          .from('user_device_sessions')
          .update({'revoked_at': nowIso})
          .eq('id', oldId)
          .eq('user_id', userId);
    }
  }

  Future<bool> validateCurrentSession(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rowId = prefs.getString(_sessionRowIdKey);
      if (rowId == null || rowId.isEmpty) return true;

      final rows = await _client
          .from('user_device_sessions')
          .select('id, revoked_at')
          .eq('id', rowId)
          .eq('user_id', userId)
          .limit(1);

      if (rows.isEmpty) return false;
      final isRevoked = rows.first['revoked_at'] != null;
      if (!isRevoked) {
        await _client
            .from('user_device_sessions')
            .update({
              'last_seen_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', rowId)
            .eq('user_id', userId);
      }
      return !isRevoked;
    } catch (_) {
      return true;
    }
  }

  Future<void> revokeCurrentSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rowId = prefs.getString(_sessionRowIdKey);
      if (rowId != null && rowId.isNotEmpty) {
        await _client.from('user_device_sessions').update({
          'revoked_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', rowId);
      }
      await prefs.remove(_sessionRowIdKey);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('DeviceSessionService.revokeCurrentSession error: $e');
      }
    }
  }

  Future<void> clearLocalSessionReference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sessionRowIdKey);
    } catch (_) {}
  }
}
