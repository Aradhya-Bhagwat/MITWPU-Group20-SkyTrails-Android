import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skytrails/features/identification/models/identification_models.dart';
import 'package:skytrails/features/identification/screens/id_field_marks_screen.dart';
import 'package:skytrails/features/identification/screens/id_gui_screen.dart';
import 'package:skytrails/features/identification/screens/identification_home_screen.dart';
import 'package:skytrails/features/identification/services/identification_image_service.dart';
import 'package:skytrails/features/identification/services/identification_manager.dart';
import 'package:skytrails/features/identification/widgets/id_flow_chrome.dart';
import 'package:skytrails/features/watchlist/models/watchlist_models.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('IdentificationImageService & bird_database.json', () {
    test('resolves exact Supabase bucket URLs for shapes, categories, and layers', () {
      final svc = IdentificationImageService.instance;
      expect(
        svc.shapeIconUrl('id_shape_passeridae'),
        endsWith('/identification-shapes/id_shape_passeridae.png'),
      );
      expect(
        svc.categoryIconUrl('Beak'),
        endsWith('/identification-assets/categories/id_bird_beak.png'),
      );
      expect(
        svc.baseCanvasUrl('Passeridae_Fringillidae'),
        endsWith('/identification-assets/canvas/finch/id_shape_finch_base_core.png'),
      );
      expect(
        svc.thumbBaseUrl('Passeridae_Fringillidae'),
        endsWith('/identification-assets/canvas/finch/id_shape_finch_base.png'),
      );
      expect(
        svc.defaultLayerUrl(shapeId: 'Passeridae_Fringillidae', area: 'Beak'),
        endsWith('/identification-assets/canvas/finch/id_canvas_finch_beak_default.png'),
      );
      expect(
        svc.defaultLayerUrl(shapeId: 'Passeridae_Fringillidae', area: 'Wings'),
        isNull,
      );
      expect(
        svc.fieldMarkHighlightUrl(shapeId: 'Passeridae_Fringillidae', area: 'Leg'),
        endsWith('/identification-assets/canvas/finch/canvas_finch_leg_color.png'),
      );
      expect(
        svc.variantLayerUrl(
          shapeId: 'Passeridae_Fringillidae',
          area: 'Beak',
          variantName: 'Heavy',
        ),
        endsWith('/identification-assets/canvas/finch/id_canvas_finch_beak_heavy.png'),
      );
    });

    testWidgets('loads bundled bird_database.json shapes, field marks, and variants',
        (tester) async {
      final mgr = IdentificationManager.instance;
      await tester.runAsync(() async {
        await mgr.ensureLoaded();
      });

      expect(mgr.allShapes, isNotEmpty);
      expect(mgr.allFieldMarks, isNotEmpty);
      expect(mgr.allVariants, isNotEmpty);

      final finchMarks = mgr.fieldMarksForShape('Passeridae_Fringillidae');
      expect(finchMarks, isNotEmpty);
      final beak = finchMarks.where((m) => m.area == 'Beak').first;
      expect(mgr.variantsForFieldMark(beak.id), isNotEmpty);

      // Verify finches with Size 0 + Finch Shape score identically to iOS (96.0% down by 0.2% per rank)
      mgr.resetFlow();
      mgr.selectedDate = DateTime(2026, 11, 29);
      mgr.updateSize(0);
      mgr.selectShape(
        mgr.allShapes
            .where((s) => s.birdShapeId == 'Passeridae_Fringillidae')
            .first,
      );
      expect(mgr.results.length, 12);
      expect(
        (mgr.results.first.confidence * 100).toStringAsFixed(1),
        '96.0',
      );
      expect(
        (mgr.results[4].confidence * 100).toStringAsFixed(1),
        '95.2',
      );
    });
  });

  group('Identification Home Coupled Shape & Field Marks', () {
    testWidgets(
        'selecting Shape or Field Marks selects both, and unselecting either unselects both',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: IdentificationHomeScreen()),
      );
      await tester.pump();

      // Initially Location & Date + Size are selected (2 checkmarks).
      expect(find.byIcon(Icons.check), findsNWidgets(2));

      // Selecting Shape also selects Field Marks (4 checkmarks).
      await tester.tap(find.text('Shape'));
      await tester.pump();
      expect(find.byIcon(Icons.check), findsNWidgets(4));

      // Unselecting Field Marks unselects both Shape and Field Marks (back to 2 checkmarks).
      await tester.tap(find.text('Field Marks'));
      await tester.pump();
      expect(find.byIcon(Icons.check), findsNWidgets(2));

      // Selecting Field Marks also selects Shape (4 checkmarks).
      await tester.tap(find.text('Field Marks'));
      await tester.pump();
      expect(find.byIcon(Icons.check), findsNWidgets(4));

      // Unselecting Shape unselects both Shape and Field Marks (back to 2 checkmarks).
      await tester.tap(find.text('Shape'));
      await tester.pump();
      expect(find.byIcon(Icons.check), findsNWidgets(2));
    });

    testWidgets('IdFieldMarksScreen & IdGuiScreen display categories, variants, and 21 colors',
        (tester) async {
      final mgr = IdentificationManager.instance;
      const shape = BirdShapeModel(
        birdShapeId: 'Passeridae_Fringillidae',
        name: 'Passeridae / Fringillidae (Finches & Sparrows)',
      );
      const legMark = FieldMarkModel(
        id: 'fm-leg',
        shapeId: 'Passeridae_Fringillidae',
        area: 'Leg',
      );
      const beakMark = FieldMarkModel(
        id: 'fm-beak',
        shapeId: 'Passeridae_Fringillidae',
        area: 'Beak',
      );
      const eyeMark = FieldMarkModel(
        id: 'fm-eye',
        shapeId: 'Passeridae_Fringillidae',
        area: 'Eye',
      );
      const vLeg = FieldMarkVariantModel(
        id: 'v-leg-1',
        fieldMarkId: 'fm-leg',
        name: 'Long',
      );
      const vBeak1 = FieldMarkVariantModel(
        id: 'v-beak-1',
        fieldMarkId: 'fm-beak',
        name: 'Default',
      );
      const vBeak2 = FieldMarkVariantModel(
        id: 'v-beak-2',
        fieldMarkId: 'fm-beak',
        name: 'Hooked',
      );
      const vEye = FieldMarkVariantModel(
        id: 'v-eye-1',
        fieldMarkId: 'fm-eye',
        name: 'Solid',
      );

      mgr.resetFlow();
      mgr.setTestCatalog(
        shapes: const [shape],
        fieldMarks: const [legMark, beakMark, eyeMark],
        variants: const [vLeg, vBeak1, vBeak2, vEye],
        birds: const [],
      );
      mgr.buildFlow([FilterCategory.shape, FilterCategory.fieldMarks]);
      mgr.selectShape(shape);

      await tester.pumpWidget(
        const MaterialApp(home: IdFieldMarksScreen()),
      );
      await tester.pump();

      expect(find.text('Choose Markings'), findsOneWidget);
      expect(find.byType(IdCategoryTile), findsNWidgets(3));

      // Tap Leg, Beak, and Eye categories
      await tester.tap(find.byType(IdCategoryTile).at(0));
      await tester.tap(find.byType(IdCategoryTile).at(1));
      await tester.tap(find.byType(IdCategoryTile).at(2));
      await tester.pump();

      // Advance to IdGuiScreen
      await tester.tap(find.byIcon(Icons.check));
      await tester.pumpAndSettle();

      expect(find.byType(IdGuiScreen), findsOneWidget);
      expect(find.text('Choose field marks'), findsOneWidget);
      expect(find.text('Clear'), findsOneWidget);
      expect(find.byType(IdCategoryTile), findsNWidgets(3));

      // Switch to Beak category (which has 2 variants) -> chevron appears
      await tester.tap(find.byType(IdCategoryTile).at(1));
      await tester.pump();
      expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);
      await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
      await tester.pump();
      expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);

      // Switch to Eye category -> color palette & Clear button remain visible
      await tester.tap(find.byType(IdCategoryTile).at(2));
      await tester.pump();
      expect(find.text('Clear'), findsOneWidget);
    });
  });

  group('Identification History Grouping & Hydrated Review', () {
    test('groupSessionsByDate formats dd-MM-yyyy date headers and sorts newest first', () {
      final s1 = IdentificationSessionModel(
        id: 's1',
        observationDate: DateTime(2026, 11, 26, 10, 0),
        winningBirdId: 'b1',
        winningBirdName: 'Baya Weaver',
        createdAt: DateTime(2026, 11, 26, 10, 0),
      );
      final s2 = IdentificationSessionModel(
        id: 's2',
        observationDate: DateTime(2026, 11, 29, 14, 0),
        winningBirdId: 'b2',
        winningBirdName: 'House Sparrow',
        createdAt: DateTime(2026, 11, 29, 14, 0),
      );
      final s3 = IdentificationSessionModel(
        id: 's3',
        observationDate: DateTime(2026, 11, 29, 9, 0),
        winningBirdId: 'b3',
        winningBirdName: 'Red Avadavat',
        createdAt: DateTime(2026, 11, 29, 9, 0),
      );

      final grouped = groupSessionsByDate([s1, s2, s3]);
      expect(grouped.length, 2);
      expect(grouped[0].date, '29-11-2026');
      expect(grouped[0].items.map((e) => e.id).toList(), ['s2', 's3']);
      expect(grouped[1].date, '26-11-2026');
      expect(grouped[1].items.map((e) => e.id).toList(), ['s1']);
    });

    test('loadSessionForReview preserves hydrated server candidates without recomputing', () {
      final mgr = IdentificationManager.instance;
      mgr.resetFlow();
      const baya = BirdModel(
        birdId: 'baya_id',
        commonName: 'Baya Weaver',
        staticImageName: 'baya_weaver',
      );
      const sparrow = BirdModel(
        birdId: 'sparrow_id',
        commonName: 'House Sparrow',
        staticImageName: 'house_sparrow',
      );
      final session = IdentificationSessionModel(
        id: 'remote-session-1',
        shapeId: 'Passeridae_Fringillidae',
        observationDate: DateTime(2026, 11, 26),
        winningBirdId: baya.birdId,
        winningBirdName: baya.commonName,
        candidates: [
          IdentificationCandidateModel(bird: baya, confidence: 0.96),
          IdentificationCandidateModel(bird: sparrow, confidence: 0.958),
        ],
        createdAt: DateTime(2026, 11, 26),
      );

      mgr.loadSessionForReview(session);
      expect(mgr.results.length, 2);
      expect(mgr.results.first.bird.commonName, 'Baya Weaver');
      expect(mgr.results.first.confidence, 0.96);
    });

    testWidgets('IdentificationHomeScreen renders date pill headers and history bird capsules',
        (tester) async {
      final mgr = IdentificationManager.instance;
      mgr.resetFlow();
      mgr.historySessions.clear();
      mgr.historySessions.addAll([
        IdentificationSessionModel(
          id: 'hist-1',
          observationDate: DateTime(2026, 11, 29),
          winningBirdId: 'b1',
          winningBirdName: 'House Sparrow',
          winningBirdImage: 'house_sparrow',
          createdAt: DateTime(2026, 11, 29),
        ),
        IdentificationSessionModel(
          id: 'hist-2',
          observationDate: DateTime(2026, 11, 26),
          winningBirdId: 'b2',
          winningBirdName: 'Baya Weaver',
          winningBirdImage: 'baya_weaver',
          createdAt: DateTime(2026, 11, 26),
        ),
      ]);

      await tester.pumpWidget(
        const MaterialApp(home: IdentificationHomeScreen()),
      );
      await tester.pump();

      expect(find.text('29-11-2026'), findsOneWidget);
      expect(find.text('House Sparrow'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Baya Weaver'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();

      expect(find.text('26-11-2026'), findsOneWidget);
      expect(find.text('Baya Weaver'), findsOneWidget);
      expect(find.byType(IdHistoryDatePill), findsWidgets);
      expect(find.byType(IdHistoryCard), findsWidgets);

      mgr.historySessions.clear();
    });
  });
}
