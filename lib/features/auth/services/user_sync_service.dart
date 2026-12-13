import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../models/user_model.dart';

/// Handles CRUD and avatar uploads on `public.users` and `photos` bucket,
/// matching iOS `UserSyncService.swift`.
class UserSyncService {
  UserSyncService._();
  static final UserSyncService instance = UserSyncService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<void> upsertUser(SkyTrailsUser user) async {
    await _client.from('users').upsert(
          user.toSupabaseRow(),
          onConflict: 'user_id',
        );
  }

  Future<SkyTrailsUser?> fetchUser(String userId) async {
    final rows = await _client
        .from('users')
        .select('user_id, name, gender, email, profile_photo')
        .eq('user_id', userId)
        .limit(1);

    if (rows.isEmpty) return null;
    return SkyTrailsUser.fromJson(rows.first);
  }

  Future<void> deleteUser(String userId) async {
    await _client.from('users').delete().eq('user_id', userId);
  }

  Future<String> uploadProfilePhoto({
    required String userId,
    required File file,
  }) async {
    final normalizedUserId = userId.toLowerCase();
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final fileName = 'profile_${normalizedUserId}_$timestamp.jpg';
    final storagePath = 'profiles/$normalizedUserId/$fileName';
    await _client.storage.from('photos').upload(
          storagePath,
          file,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );
    return SupabaseConfig.storageObjectUrl(
      bucket: 'photos',
      path: storagePath,
      authenticated: true,
    );
  }
}
