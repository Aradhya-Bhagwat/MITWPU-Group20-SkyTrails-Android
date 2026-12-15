import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../watchlist/models/watchlist_models.dart';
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

  Future<void> deleteAllHistory(String userId) async {
    final sessions = await _client
        .from('identification_sessions')
        .select('identification_session_id')
        .eq('user_id', userId);

    final sessionIds = sessions
        .map((r) => r['identification_session_id']?.toString())
        .whereType<String>()
        .toList();
    if (sessionIds.isEmpty) return;

    final results = await _client
        .from('identification_results')
        .select('identification_result_id')
        .inFilter('identification_session_id', sessionIds);

    final resultIds = results
        .map((r) => r['identification_result_id']?.toString())
        .whereType<String>()
        .toList();

    if (resultIds.isNotEmpty) {
      await _client
          .from('identification_candidates')
          .delete()
          .inFilter('identification_result_id', resultIds);
    }

    await _client
        .from('identification_session_marks')
        .delete()
        .inFilter('identification_session_id', sessionIds);

    if (resultIds.isNotEmpty) {
      await _client
          .from('identification_results')
          .delete()
          .inFilter('identification_result_id', resultIds);
    }
    await _client
        .from('identification_results')
        .delete()
        .eq('owner_id', userId);

    await _client
        .from('identification_sessions')
        .delete()
        .eq('user_id', userId);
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

  /// Pulls complete Identification history graph (`identification_sessions`,
  /// `identification_results`, `identification_candidates`, `identification_session_marks`,
  /// and `birds`) matching iOS `IdentificationSyncService.performSync`.
  Future<List<IdentificationSessionModel>> pullHydratedSessions(
    String userId, {
    required List<BirdModel> localBirds,
  }) async {
    try {
      final rawSessions = await _client
          .from('identification_sessions')
          .select('*')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);

      final sessionRows = List<Map<String, dynamic>>.from(rawSessions)
          .where((r) => r['deleted_at'] == null)
          .toList();
      if (sessionRows.isEmpty) return [];

      final sessionIds = sessionRows
          .map((r) => r['identification_session_id']?.toString())
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toList();
      if (sessionIds.isEmpty) return [];

      final futures = await Future.wait([
        _client
            .from('identification_results')
            .select('*')
            .inFilter('identification_session_id', sessionIds),
        _client
            .from('identification_session_marks')
            .select('*')
            .inFilter('identification_session_id', sessionIds),
      ]);

      final resultRows = List<Map<String, dynamic>>.from(futures[0])
          .where((r) => r['deleted_at'] == null)
          .toList();
      final markRows = List<Map<String, dynamic>>.from(futures[1])
          .where((r) => r['deleted_at'] == null)
          .toList();

      final resultIds = resultRows
          .map((r) => r['identification_result_id']?.toString())
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toList();

      List<Map<String, dynamic>> candidateRows = const [];
      if (resultIds.isNotEmpty) {
        final rawCandidates = await _client
            .from('identification_candidates')
            .select('*')
            .inFilter('identification_result_id', resultIds);
        candidateRows = List<Map<String, dynamic>>.from(rawCandidates)
            .where((r) => r['deleted_at'] == null)
            .toList();
      }

      // Build bird lookup map starting from local birds + missing bird_ids fetched from Supabase
      final birdById = <String, BirdModel>{
        for (final b in localBirds) b.birdId.toLowerCase(): b,
      };
      final neededBirdIds = <String>{};
      for (final r in resultRows) {
        final bid = r['bird_id']?.toString();
        if (bid != null && bid.isNotEmpty && !birdById.containsKey(bid.toLowerCase())) {
          neededBirdIds.add(bid);
        }
      }
      for (final c in candidateRows) {
        final bid = c['bird_id']?.toString();
        if (bid != null && bid.isNotEmpty && !birdById.containsKey(bid.toLowerCase())) {
          neededBirdIds.add(bid);
        }
      }
      if (neededBirdIds.isNotEmpty) {
        try {
          final remoteBirds = await _client
              .from('birds')
              .select('*')
              .inFilter('bird_id', neededBirdIds.toList());
          for (final b in List<Map<String, dynamic>>.from(remoteBirds)) {
            final model = BirdModel.fromMap(b);
            birdById[model.birdId.toLowerCase()] = model;
          }
        } catch (e) {
          debugPrint('IdentificationSyncService bird lookup error: $e');
        }
      }

      // Group marks, results, and candidates by session/result ID
      final marksBySession = <String, List<IdentificationSessionMarkModel>>{};
      for (final m in markRows) {
        final sid = m['identification_session_id']?.toString();
        if (sid == null) continue;
        marksBySession.putIfAbsent(sid, () => []).add(
              IdentificationSessionMarkModel(
                id: (m['identification_session_mark_id'] ?? '').toString(),
                sessionId: sid,
                fieldMarkId: (m['field_mark_id'] ?? '').toString(),
                variantId: (m['variant_id'] ?? '').toString(),
                area: (m['area'] ?? '').toString(),
                overlayColorHex: m['overlay_color_hex']?.toString(),
              ),
            );
      }

      final resultBySession = <String, Map<String, dynamic>>{};
      for (final r in resultRows) {
        final sid = r['identification_session_id']?.toString();
        if (sid != null) {
          resultBySession[sid] = r;
        }
      }

      final candidatesByResult = <String, List<Map<String, dynamic>>>{};
      for (final c in candidateRows) {
        final rid = c['identification_result_id']?.toString();
        if (rid != null) {
          candidatesByResult.putIfAbsent(rid, () => []).add(c);
        }
      }

      final hydrated = <IdentificationSessionModel>[];
      for (final row in sessionRows) {
        final sid = (row['identification_session_id'] ?? '').toString();
        if (sid.isEmpty) continue;
        final status = (row['status'] ?? 'completed').toString();
        final meta = row['metadata'] as Map<String, dynamic>? ?? {};
        final resRow = resultBySession[sid];
        final rid = resRow?['identification_result_id']?.toString();
        final resBirdId = resRow?['bird_id']?.toString();

        final rawCandList =
            (rid != null ? candidatesByResult[rid] : null) ?? const [];
        rawCandList.sort((a, b) {
          final rankA = ((a['confidence_rank'] ?? a['rank'] ?? 999) as num).toInt();
          final rankB = ((b['confidence_rank'] ?? b['rank'] ?? 999) as num).toInt();
          if (rankA != rankB) return rankA.compareTo(rankB);
          final confA = (a['confidence'] as num?)?.toDouble() ?? 0;
          final confB = (b['confidence'] as num?)?.toDouble() ?? 0;
          return confB.compareTo(confA);
        });

        final candidates = <IdentificationCandidateModel>[];
        for (final c in rawCandList) {
          final cid = c['bird_id']?.toString();
          final bird = cid != null ? birdById[cid.toLowerCase()] : null;
          if (bird == null) continue;
          candidates.add(IdentificationCandidateModel(
            bird: bird,
            confidence: ((c['confidence'] ?? 0.5) as num).toDouble(),
            matchedFeatures: (c['matched_features'] as List<dynamic>? ?? [])
                .map((e) => e.toString())
                .toList(),
            mismatchedFeatures: (c['mismatched_features'] as List<dynamic>? ?? [])
                .map((e) => e.toString())
                .toList(),
          ));
        }

        final winningBird =
            (resBirdId != null ? birdById[resBirdId.toLowerCase()] : null) ??
                (candidates.isNotEmpty ? candidates.first.bird : null);
        if (winningBird == null && candidates.isEmpty) continue;
        if (status != 'completed' && winningBird == null) continue;

        final obsDate = DateTime.tryParse(
              (meta['observationDate'] ?? row['created_at'] ?? '').toString(),
            )?.toLocal() ??
            DateTime.now();

        hydrated.add(IdentificationSessionModel(
          id: sid,
          userId: userId,
          shapeId: meta['shapeId']?.toString(),
          locationDisplayName: meta['locationDisplayName']?.toString(),
          observationDate: obsDate,
          sizeCategory: int.tryParse((meta['sizeCategory'] ?? '').toString()),
          selectedFilterCategories: (meta['filterCategories'] ?? '')
              .toString()
              .split(',')
              .where((e) => e.isNotEmpty)
              .toList(),
          winningBirdId: winningBird?.birdId ?? resBirdId,
          winningBirdName: winningBird?.commonName,
          winningBirdImage: winningBird != null
              ? (winningBird.imageUrl ?? winningBird.staticImageName)
              : null,
          marks: marksBySession[sid] ?? const [],
          candidates: candidates,
          createdAt: DateTime.tryParse((row['created_at'] ?? '').toString())
                  ?.toLocal() ??
              obsDate,
        ));
      }
      return hydrated;
    } catch (e) {
      debugPrint('IdentificationSyncService.pullHydratedSessions error: $e');
      return [];
    }
  }
}
