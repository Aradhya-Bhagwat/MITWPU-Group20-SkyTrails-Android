import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../auth/services/user_session.dart';
import '../../watchlist/models/watchlist_models.dart';
import '../models/identification_models.dart';
import 'color_family_matcher.dart';
import 'identification_image_service.dart';
import 'identification_sync_service.dart';

/// Core Identification state, scoring engine, and history manager,
/// matching iOS `IdentificationManager.swift`.
class IdentificationManager extends ChangeNotifier {
  IdentificationManager._();
  static final IdentificationManager instance = IdentificationManager._();

  static const String _historyStorageKey = 'identification_history_sessions_v1';
  final _uuid = const Uuid();

  bool _loaded = false;
  List<BirdShapeModel> allShapes = [];
  List<FieldMarkModel> allFieldMarks = [];
  List<FieldMarkVariantModel> allVariants = [];
  List<BirdModel> allBirds = [];
  final Map<String, List<BirdFieldMarkLinkModel>> _linksByBirdId = {};

  // Active wizard state
  List<FilterCategory> selectedCategories = [];
  List<IdentificationStep> flowSteps = [];
  int currentStepIndex = 0;

  DateTime selectedDate = DateTime.now();
  String? selectedLocation;
  int? selectedSizeCategory;
  BirdShapeModel? selectedShape;
  List<String> tempSelectedAreas = [];
  final Map<String, FieldMarkVariantModel> selectedFieldMarks = {}; // fieldMarkId -> variant
  final Map<String, Color> selectedOverlayColors = {}; // fieldMarkId -> color
  final Set<String> _mlPredictedBirdIds = {};
  List<Map<String, dynamic>> _cachedHotspots = [];

  List<IdentificationCandidateModel> results = [];
  List<IdentificationSessionModel> historySessions = [];
  IdentificationSessionModel? currentSession;
  bool isReloadFlowActive = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    await Future.wait([
      _loadDatabaseJson(),
      _loadHistory(),
      IdentificationImageService.instance.ensureLoaded(),
    ]);
    _loaded = true;
    await syncWithServer();
    notifyListeners();
  }

  Future<void> syncWithServer() async {
    final userId = UserSession.instance.currentUser?.userId;
    if (userId == null) return;
    if (allBirds.isEmpty) {
      await _loadDatabaseJson();
    }

    final remoteSessions = await IdentificationSyncService.instance
        .pullHydratedSessions(userId, localBirds: allBirds);
    if (remoteSessions.isEmpty) return;

    final byId = <String, IdentificationSessionModel>{
      for (final s in historySessions) s.id: s,
    };
    for (final remote in remoteSessions) {
      final existing = byId[remote.id];
      // Repair cached sessions that were missing resolved bird/candidates/marks
      if (existing == null ||
          remote.winningBirdName != null ||
          (existing.candidates.isEmpty && remote.candidates.isNotEmpty)) {
        byId[remote.id] = remote;
      }
    }

    historySessions = byId.values.toList()
      ..sort((a, b) => b.observationDate.compareTo(a.observationDate));
    await _persistHistory();
    notifyListeners();
  }

  Future<void> _loadDatabaseJson() async {
    try {
      final raw = await rootBundle.loadString('assets/data/bird_database.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final ref = decoded['reference_data'] as Map<String, dynamic>? ?? {};

      final shapesRaw = ref['shapes'] as List<dynamic>? ?? [];
      allShapes = shapesRaw
          .whereType<Map<String, dynamic>>()
          .map((s) => BirdShapeModel.fromMap({
                'bird_shape_id': s['id'],
                'name': s['name'],
                'icon': s['icon'],
              }))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

      final marksRaw = ref['fieldMarks'] as List<dynamic>? ?? [];
      allFieldMarks = marksRaw
          .whereType<Map<String, dynamic>>()
          .map((m) => FieldMarkModel(
                id: (m['id'] ?? '').toString(),
                shapeId: (m['shapeId'] ?? m['shape_id'] ?? '').toString(),
                area: (m['area'] ?? '').toString(),
              ))
          .toList();

      final variantsRaw = ref['variants'] as List<dynamic>? ?? [];
      allVariants = variantsRaw
          .whereType<Map<String, dynamic>>()
          .map((v) => FieldMarkVariantModel(
                id: (v['id'] ?? '').toString(),
                fieldMarkId: (v['fieldMarkId'] ?? v['fieldMark_id'] ?? '').toString(),
                name: (v['name'] ?? '').toString(),
              ))
          .toList();

      final birdsRaw = decoded['birds'] as List<dynamic>? ?? [];
      allBirds = [];
      _linksByBirdId.clear();

      for (final b in birdsRaw.whereType<Map<String, dynamic>>()) {
        final bird = BirdModel.fromMap({
          'bird_id': b['bird_id'] ?? b['id'],
          'common_name': b['commonName'],
          'scientific_name': b['scientificName'],
          'static_image_name': b['staticImageName'] ?? '',
          'family': b['family'],
          'order_name': b['order_name'],
          'conservation_status': b['rarityLevel'],
          'shape_id': b['shape_id'] ?? b['shapeId'],
          'size_category': b['size_category'] ?? b['sizeCategory'],
          'valid_months': b['validMonths'] ?? b['valid_months'],
          'ebird_species_code': b['ebird_species_code'] ?? b['species_code'],
        });
        allBirds.add(bird);

        final fmData = b['fieldMarkData'];
        final links = <BirdFieldMarkLinkModel>[];
        if (fmData is List) {
          for (final item in fmData.whereType<Map<String, dynamic>>()) {
            links.add(BirdFieldMarkLinkModel(
              birdId: bird.birdId,
              area: (item['area'] ?? '').toString(),
              variantId: (item['variantId'] ?? item['variant_id'] ?? '').toString(),
              colorHex: (item['colorHex'] ?? item['color_hex'])?.toString(),
            ));
          }
        } else if (fmData is Map<String, dynamic>) {
          fmData.forEach((area, val) {
            if (val is Map<String, dynamic>) {
              links.add(BirdFieldMarkLinkModel(
                birdId: bird.birdId,
                area: area,
                variantId: (val['variantId'] ?? val['variant_id'] ?? '').toString(),
                colorHex: (val['colorHex'] ?? val['color_hex'])?.toString(),
              ));
            }
          });
        }
        if (links.isNotEmpty) {
          _linksByBirdId[bird.birdId] = links;
        }
      }
    } catch (_) {}
  }

  /// Exposed for unit testing with synthetic bird datasets.
  void setTestCatalog({
    required List<BirdShapeModel> shapes,
    required List<FieldMarkModel> fieldMarks,
    required List<FieldMarkVariantModel> variants,
    required List<BirdModel> birds,
    Map<String, List<BirdFieldMarkLinkModel>>? linksByBirdId,
  }) {
    allShapes = shapes;
    allFieldMarks = fieldMarks;
    allVariants = variants;
    allBirds = birds;
    _linksByBirdId
      ..clear()
      ..addAll(linksByBirdId ?? {});
    _loaded = true;
  }

  void resetFlow() {
    currentSession = null;
    isReloadFlowActive = false;
    selectedDate = DateTime.now();
    selectedLocation = null;
    selectedSizeCategory = null;
    selectedShape = null;
    tempSelectedAreas = [];
    selectedFieldMarks.clear();
    selectedOverlayColors.clear();
    _mlPredictedBirdIds.clear();
    results = [];
    currentStepIndex = 0;
  }

  /// Computes nearby ML predicted species within 50km for current week,
  /// matching iOS `IdentificationManager.fetchMLPredictedBirds()`.
  Future<void> updateLocationCoordinates(double? lat, double? lon) async {
    _mlPredictedBirdIds.clear();
    if (lat == null || lon == null) {
      runFilter();
      return;
    }
    try {
      if (_cachedHotspots.isEmpty) {
        final raw = await rootBundle.loadString('assets/data/home_data.json');
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        _cachedHotspots = (decoded['hotspots'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .toList();
      }
      final firstDayOfYear = DateTime(selectedDate.year, 1, 1);
      final week = (((selectedDate.difference(firstDayOfYear).inDays +
                  firstDayOfYear.weekday -
                  1) /
              7)
          .floor() +
          1)
          .clamp(1, 52);

      for (final h in _cachedHotspots) {
        final hLat = (h['lat'] as num?)?.toDouble();
        final hLon = (h['lon'] as num?)?.toDouble();
        if (hLat == null || hLon == null) continue;
        if (_haversineKm(lat, lon, hLat, hLon) <= 50.0) {
          final speciesList = h['speciesList'] as List<dynamic>? ?? [];
          for (final s in speciesList.whereType<Map<String, dynamic>>()) {
            final weeks = (s['validWeeks'] as List<dynamic>? ?? [])
                .whereType<num>()
                .map((n) => n.toInt());
            if (weeks.isEmpty || weeks.contains(week)) {
              final id = s['birdId']?.toString();
              if (id != null && id.isNotEmpty) _mlPredictedBirdIds.add(id);
            }
          }
        }
      }
      runFilter();
      notifyListeners();
    } catch (_) {}
  }

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLon = (lon2 - lon1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  void buildFlow(List<FilterCategory> categories) {
    selectedCategories = List<FilterCategory>.from(categories);
    flowSteps = [];
    for (final cat in FilterCategory.values) {
      if (!categories.contains(cat)) continue;
      switch (cat) {
        case FilterCategory.dateLocation:
          flowSteps.add(IdentificationStep.dateLocation);
          break;
        case FilterCategory.size:
          flowSteps.add(IdentificationStep.size);
          break;
        case FilterCategory.shape:
          flowSteps.add(IdentificationStep.shape);
          break;
        case FilterCategory.fieldMarks:
          flowSteps.add(IdentificationStep.fieldMarks);
          break;
      }
    }
    if (categories.contains(FilterCategory.fieldMarks)) {
      flowSteps.add(IdentificationStep.gui);
    }
    flowSteps.add(IdentificationStep.result);
    currentStepIndex = 0;
  }

  double progressFor(IdentificationStep step) {
    final progressSteps = flowSteps
        .where((s) => s != IdentificationStep.gui && s != IdentificationStep.result)
        .toList();
    if (progressSteps.isEmpty) return 1.0;
    final idx = progressSteps.indexOf(step);
    if (idx < 0) return 1.0;
    return (idx + 1) / progressSteps.length;
  }

  List<BirdShapeModel> availableShapesForSelectedSize() {
    List<BirdModel> relevant = allBirds;
    if (selectedSizeCategory != null) {
      final minSize = math.max(1, selectedSizeCategory! - 1);
      final maxSize = math.min(5, selectedSizeCategory! + 1);
      relevant = allBirds.where((b) {
        final sz = b.sizeCategory;
        return sz != null && sz >= minSize && sz <= maxSize;
      }).toList();
    }
    final shapeIds = relevant
        .map((b) => b.shapeId)
        .whereType<String>()
        .toSet();
    final filtered = allShapes.where((s) {
      if (shapeIds.isNotEmpty && !shapeIds.contains(s.birdShapeId)) return false;
      final marks = fieldMarksForShape(s.birdShapeId);
      return marks.any((m) => variantsForFieldMark(m.id).isNotEmpty);
    }).toList();
    return filtered.isEmpty ? allShapes : filtered;
  }

  List<FieldMarkModel> fieldMarksForShape(String shapeId) {
    return allFieldMarks.where((m) => m.shapeId == shapeId).toList();
  }

  List<FieldMarkVariantModel> variantsForFieldMark(String fieldMarkId) {
    return allVariants.where((v) => v.fieldMarkId == fieldMarkId).toList();
  }

  void selectShape(BirdShapeModel shape) {
    selectedShape = shape;
    selectedFieldMarks.clear();
    selectedOverlayColors.clear();
    tempSelectedAreas.clear();
    runFilter();
  }

  void updateSize(int size) {
    selectedSizeCategory = size;
    runFilter();
  }

  void toggleVariant(FieldMarkVariantModel variant, FieldMarkModel mark) {
    if (selectedFieldMarks[mark.id]?.id == variant.id) {
      selectedFieldMarks.remove(mark.id);
    } else {
      selectedFieldMarks[mark.id] = variant;
    }
    runFilter();
  }

  void selectVariant(FieldMarkVariantModel variant, FieldMarkModel mark) {
    selectedFieldMarks[mark.id] = variant;
    runFilter();
  }

  void setOverlayColor(Color? color, String fieldMarkId) {
    if (color == null) {
      selectedOverlayColors.remove(fieldMarkId);
    } else {
      selectedOverlayColors[fieldMarkId] = color;
    }
    runFilter();
  }

  /// Exact port of `IdentificationManager.runFilter()` scoring + precision ranking curve.
  void runFilter() {
    final candidates = <IdentificationCandidateModel>[];
    final searchMonth = selectedDate.month;
    final sizeRange = selectedSizeCategory != null
        ? [
            for (var s = math.max(1, selectedSizeCategory! - 1);
                s <= math.min(5, selectedSizeCategory! + 1);
                s++)
              s,
          ]
        : <int>[];

    for (final bird in allBirds) {
      var score = 0.0;
      final matched = <String>[];
      final mismatched = <String>[];

      // 1. Shape Match
      if (selectedShape != null) {
        if (bird.shapeId == selectedShape!.birdShapeId) {
          score += 40;
          matched.add('Shape');
        } else {
          continue;
        }
      }

      // 2. Size Match
      if (bird.sizeCategory != null && sizeRange.isNotEmpty) {
        if (bird.sizeCategory == selectedSizeCategory) {
          score += 20;
          matched.add('Size');
        } else if (sizeRange.contains(bird.sizeCategory)) {
          score += 10;
          matched.add('Approx. Size');
        }
      }

      // 3. Field Marks & Colors
      if (selectedFieldMarks.isNotEmpty) {
        final links = _linksByBirdId[bird.birdId] ?? const [];
        for (final entry in selectedFieldMarks.entries) {
          final markId = entry.key;
          final variant = entry.value;
          final mark = allFieldMarks.where((m) => m.id == markId).firstOrNull;
          if (mark == null) continue;

          final link = links
              .where((l) =>
                  l.area.toLowerCase() == mark.area.toLowerCase() &&
                  l.variantId == variant.id)
              .firstOrNull;

          if (link != null) {
            score += 20;
            matched.add('${mark.area}: ${variant.name}');

            final userColor = selectedOverlayColors[markId];
            if (userColor != null && link.colorHex != null) {
              final pts = ColorFamilyMatcher.points(
                userHex: ColorFamilyMatcher.toHex(userColor),
                birdHex: link.colorHex!,
              );
              if (pts > 0) {
                score += pts * 1.5; // Max +15
                matched.add('${mark.area} color match');
              }
            }
          } else {
            mismatched.add(mark.area);
          }
        }
      }

      // 4. Location & Season Multipliers (matching iOS IdentificationManager)
      var multiplier = 1.0;
      if (_mlPredictedBirdIds.contains(bird.birdId)) {
        multiplier += 0.2;
        matched.add('Likely Location');
      }
      if (bird.validMonths.isNotEmpty) {
        if (!bird.validMonths.contains(searchMonth)) {
          multiplier *= 0.5;
          mismatched.add('Out of Season');
        } else {
          multiplier += 0.1;
        }
      }

      // 5. Deterministic Tie-Breaker
      final tieBreaker = (bird.birdId.hashCode.abs() % 100) / 10000.0;
      final rawScore = (score * multiplier) + tieBreaker;
      final confidence = math.max(0.05, math.min(rawScore / 100.0, 0.98));

      candidates.add(IdentificationCandidateModel(
        bird: bird,
        confidence: confidence,
        matchedFeatures: matched,
        mismatchedFeatures: mismatched,
      ));
    }

    // 6. Precision Ranking Curve
    candidates.sort((a, b) => b.confidence.compareTo(a.confidence));
    if (candidates.isNotEmpty && candidates.first.confidence > 0.05) {
      final best = candidates.first.confidence;
      for (var i = 0; i < candidates.length; i++) {
        final relative = candidates[i].confidence / best;
        final curved = math.pow(relative, 1.5).toDouble();
        final baseDisplay = 0.15 + (curved * 0.81);
        final decay = i * 0.002;
        candidates[i].confidence = math.min(0.99, math.max(0.05, baseDisplay - decay));
      }
    }

    results = candidates;
  }

  Future<void> saveSession({
    IdentificationCandidateModel? winningCandidate,
    bool updateExisting = true,
  }) async {
    final userId = UserSession.instance.currentUser?.userId;
    final sessionId = (updateExisting && currentSession != null)
        ? currentSession!.id
        : _uuid.v4();

    final marks = <IdentificationSessionMarkModel>[];
    selectedFieldMarks.forEach((markId, variant) {
      final mark = allFieldMarks.where((m) => m.id == markId).firstOrNull;
      if (mark != null) {
        final color = selectedOverlayColors[markId];
        marks.add(IdentificationSessionMarkModel(
          id: _uuid.v4(),
          sessionId: sessionId,
          fieldMarkId: markId,
          variantId: variant.id,
          area: mark.area,
          overlayColorHex: color != null ? ColorFamilyMatcher.toHex(color) : null,
        ));
      }
    });

    final winner = winningCandidate ?? (results.isNotEmpty ? results.first : null);
    final session = IdentificationSessionModel(
      id: sessionId,
      userId: userId,
      shapeId: selectedShape?.birdShapeId,
      locationDisplayName: selectedLocation,
      observationDate: selectedDate,
      sizeCategory: selectedSizeCategory,
      selectedFilterCategories: selectedCategories.map((c) => c.name).toList(),
      winningBirdId: winner?.bird.birdId,
      winningBirdName: winner?.bird.commonName,
      winningBirdImage: winner?.bird.imageUrl ?? winner?.bird.staticImageName,
      marks: marks,
      candidates: results.take(20).toList(),
      createdAt: currentSession?.createdAt ?? DateTime.now().toUtc(),
    );

    historySessions.removeWhere((s) => s.id == sessionId);
    historySessions.insert(0, session);
    await _persistHistory();
    unawaited(IdentificationSyncService.instance.pushSession(session));
    notifyListeners();
  }

  Future<void> deleteAllHistory() async {
    final userId = UserSession.instance.currentUser?.userId;
    if (userId != null) {
      await IdentificationSyncService.instance.deleteAllHistory(userId);
    }
    await clearLocalSessionState();
  }

  /// Clears local identification history & wizard state without mutating remote records
  /// (used on logout and post-deletion local cleanup).
  Future<void> clearLocalSessionState() async {
    resetFlow();
    historySessions.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_historyStorageKey);
    } catch (_) {}
    notifyListeners();
  }

  void loadSessionForReview(IdentificationSessionModel session) {
    currentSession = session;
    selectedDate = session.observationDate;
    selectedLocation = session.locationDisplayName;
    selectedSizeCategory = session.sizeCategory;
    selectedShape = allShapes
        .where((s) => s.birdShapeId == session.shapeId)
        .firstOrNull;
    selectedFieldMarks.clear();
    selectedOverlayColors.clear();
    tempSelectedAreas = [];

    for (final m in session.marks) {
      final variant = allVariants.where((v) => v.id == m.variantId).firstOrNull;
      if (variant != null) {
        selectedFieldMarks[m.fieldMarkId] = variant;
      }
      if (m.overlayColorHex != null) {
        final color = ColorFamilyMatcher.fromHex(m.overlayColorHex);
        if (color != null) selectedOverlayColors[m.fieldMarkId] = color;
      }
      if (!tempSelectedAreas.contains(m.area)) {
        tempSelectedAreas.add(m.area);
      }
    }

    if (session.candidates.isNotEmpty) {
      results = List<IdentificationCandidateModel>.from(session.candidates);
    } else {
      runFilter();
    }
  }

  Future<void> _loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_historyStorageKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw) as List<dynamic>;
      historySessions = list.whereType<Map<String, dynamic>>().map((m) {
        return IdentificationSessionModel(
          id: (m['id'] ?? '').toString(),
          userId: m['userId']?.toString(),
          shapeId: m['shapeId']?.toString(),
          locationDisplayName: m['locationDisplayName']?.toString(),
          observationDate:
              DateTime.tryParse((m['observationDate'] ?? '').toString()) ??
                  DateTime.now(),
          sizeCategory: (m['sizeCategory'] as num?)?.toInt(),
          selectedFilterCategories:
              (m['selectedFilterCategories'] as List<dynamic>? ?? [])
                  .map((e) => e.toString())
                  .toList(),
          winningBirdId: m['winningBirdId']?.toString(),
          winningBirdName: m['winningBirdName']?.toString(),
          winningBirdImage: m['winningBirdImage']?.toString(),
          createdAt:
              DateTime.tryParse((m['createdAt'] ?? '').toString()) ??
                  DateTime.now(),
        );
      }).toList();
    } catch (_) {}
  }

  Future<void> _persistHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final serialized = historySessions
          .map((s) => {
                'id': s.id,
                'userId': s.userId,
                'shapeId': s.shapeId,
                'locationDisplayName': s.locationDisplayName,
                'observationDate': s.observationDate.toIso8601String(),
                'sizeCategory': s.sizeCategory,
                'selectedFilterCategories': s.selectedFilterCategories,
                'winningBirdId': s.winningBirdId,
                'winningBirdName': s.winningBirdName,
                'winningBirdImage': s.winningBirdImage,
                'createdAt': s.createdAt.toIso8601String(),
              })
          .toList();
      await prefs.setString(_historyStorageKey, jsonEncode(serialized));
    } catch (_) {}
  }
}
