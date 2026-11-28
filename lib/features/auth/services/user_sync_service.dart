import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_model.dart';

/// Handles CRUD operations on the `public.users` table, matching iOS `UserSyncService.swift`.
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
}
