import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/identification_models.dart';

/// Syncs Identification sessions, results, candidates, and marks with Supabase,
/// matching iOS `IdentificationSyncService.swift`.
class IdentificationSyncService {
  IdentificationSyncService._();
  static final IdentificationSyncService instance = IdentificationSyncService._();

  final _uuid = const Uuid();
  SupabaseClient get _client => Supabase.instance.client;

  Future<void> pushSession(IdentificationSessionModel session) async {
    final userId = session.userId;
    if (userId == null) return;

    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      await _client.from('identification_sessions').upsert({
        'identification_session_id': session.id,
        'user_id': userId,
        'status': 'completed',
        'metadata': {
          if (session.shapeId != null) 'shapeId': session.shapeId,
          if (session.locationDisplayName != null)
            'locationDisplayName': session.locationDisplayName,
          if (session.sizeCategory != null)
            'sizeCategory': session.sizeCategory.toString(),
          'filterCategories': session.selectedFilterCategories.join(','),
          'observationDate': session.observationDate.toUtc().toIso8601String(),
        },
        'created_at': session.createdAt.toUtc().toIso8601String(),
        'updated_at': nowIso,
      }, onConflict: 'identification_session_id');

      final resultId = _uuid.v4();
      await _client.from('identification_results').upsert({
        'identification_result_id': resultId,
        'identification_session_id': session.id,
        'owner_id': userId,
        'bird_id': session.winningBirdId,
        'sync_status': 'synced',
        'created_at': nowIso,
        'updated_at': nowIso,
      }, onConflict: 'identification_result_id');

      for (final mark in session.marks) {
        await _client.from('identification_session_marks').upsert({
          'identification_session_mark_id': mark.id,
          'identification_session_id': session.id,
          'field_mark_id': mark.fieldMarkId,
          'variant_id': mark.variantId,
          'area': mark.area,
          'sync_status': 'synced',
          'created_at': nowIso,
          'updated_at': nowIso,
        }, onConflict: 'identification_session_mark_id');
      }

      for (var i = 0; i < session.candidates.length && i < 20; i++) {
        final c = session.candidates[i];
        await _client.from('identification_candidates').upsert({
          'identification_candidate_id': _uuid.v4(),
          'identification_result_id': resultId,
          'bird_id': c.bird.birdId,
          'confidence': c.confidence,
          'confidence_rank': i + 1,
          'matched_features': c.matchedFeatures,
          'mismatched_features': c.mismatchedFeatures,
          'sync_status': 'synced',
          'created_at': nowIso,
          'updated_at': nowIso,
        }, onConflict: 'identification_candidate_id');
      }
    } catch (e) {
      debugPrint('IdentificationSyncService.pushSession error: $e');
    }
  }

  Future<void> deleteSession(String sessionId) async {
    try {
      await _client
          .from('identification_sessions')
          .delete()
          .eq('identification_session_id', sessionId);
    } catch (e) {
      debugPrint('IdentificationSyncService.deleteSession error: $e');
    }
  }

  Future<List<Map<String, dynamic>>> pullSessions(String userId) async {
    try {
      final sessions = await _client
          .from('identification_sessions')
          .select('*')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(30);
      return List<Map<String, dynamic>>.from(sessions);
    } catch (e) {
      debugPrint('IdentificationSyncService.pullSessions error: $e');
      return [];
    }
  }
}
