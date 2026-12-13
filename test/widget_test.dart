import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skytrails/features/auth/screens/start_screen.dart';
import 'package:skytrails/features/auth/services/auth_service.dart';
import 'package:skytrails/features/auth/widgets/otp_input_field.dart';
import 'package:skytrails/features/home/services/skytrails_api_service.dart';
import 'package:skytrails/features/identification/models/identification_models.dart';
import 'package:skytrails/features/identification/screens/id_size_screen.dart';
import 'package:skytrails/features/identification/screens/identification_home_screen.dart';
import 'package:skytrails/features/identification/services/color_family_matcher.dart';
import 'package:skytrails/features/identification/services/identification_manager.dart';
import 'package:skytrails/features/watchlist/models/watchlist_models.dart';
import 'package:skytrails/features/watchlist/services/watchlist_rule_service.dart';
import 'package:skytrails/features/watchlist/widgets/my_watchlist_summary_card.dart';
import 'package:skytrails/features/watchlist/widgets/watchlist_action_card.dart';

void main() {
  group('Auth & Grid Helpers', () {
    test('isValidEmail validates standard email formats', () {
      expect(isValidEmail('user@example.com'), isTrue);
      expect(isValidEmail('bird.watcher+1@skytrails.org'), isTrue);
      expect(isValidEmail('invalid-email'), isFalse);
      expect(isValidEmail('missing@domain'), isFalse);
      expect(isValidEmail(''), isFalse);
    });

    test('SkyTrailsApiService.gridId snaps coordinates to 0.5 degree grid', () {
      expect(SkyTrailsApiService.instance.gridId(18.5204, 73.8567), '18.5_73.5');
      expect(SkyTrailsApiService.instance.gridId(18.49, 73.49), '18.0_73.0');
    });
  });

  group('StartScreen, Login & Signup UI', () {
    testWidgets('StartScreen switches between Login and Signup and validates inputs',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: StartScreen(showCloseButton: false),
        ),
      );

      expect(find.text('S K Y T R A I L S'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Forgot Password?'), findsOneWidget);
      expect(find.text('Continue with Apple'), findsNothing);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('First Name'), findsNothing);

      // Empty email/password validation on Login
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email and password'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Invalid email validation on Login
      await tester.enterText(find.byType(TextField).first, 'bad-email');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email and password'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Switch to Signup segment
      await tester.tap(find.text('Signup'));
      await tester.pumpAndSettle();
      expect(find.text('First Name'), findsOneWidget);
      expect(find.text('Last Name'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);
      expect(find.text('Sign up with Apple'), findsNothing);
      expect(find.text('Sign up with Google'), findsOneWidget);
      expect(find.text('Terms and Conditions'), findsOneWidget);

      // Empty signup fields validation
      await tester.ensureVisible(find.text('Create Account'));
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Enter your name and a valid email, then enter a password of at least 8 characters and confirm it',
        ),
        findsOneWidget,
      );
    });

    testWidgets('OtpInputField accepts 6 digits and triggers onCompleted', (tester) async {
      String? completed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OtpInputField(
              digitCount: 6,
              onCompleted: (code) => completed = code,
            ),
          ),
        ),
      );

      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(6));

      await tester.enterText(fields.first, '123456');
      await tester.pump();
      expect(completed, '123456');
    });
  });

  group('Watchlist Rules, Sorting & Widgets', () {
    test('WatchlistRuleService validates and matches shape and location rules', () {
      final now = DateTime.utc(2026, 5, 1);
      final invalidLoc = WatchlistRuleModel(
        id: 'r1',
        watchlistId: 'w1',
        ruleType: WatchlistRuleType.location,
        lat: 18.5,
        lon: 73.8,
        radiusKm: 0,
        createdAt: now,
      );
      expect(WatchlistRuleService.instance.validateRule(invalidLoc), isNotNull);

      final shapeRule = WatchlistRuleModel(
        id: 'r2',
        watchlistId: 'w1',
        ruleType: WatchlistRuleType.speciesFamily,
        shapeId: 'raptor',
        createdAt: now,
      );
      expect(WatchlistRuleService.instance.validateRule(shapeRule), isNull);

      const eagle = BirdModel(
        birdId: 'b1',
        commonName: 'Black Kite',
        staticImageName: 'kite_black',
        shapeId: 'raptor',
        conservationStatus: 'Least Concern',
      );
      const sparrow = BirdModel(
        birdId: 'b2',
        commonName: 'House Sparrow',
        staticImageName: 'sparrow',
        shapeId: 'songbird',
        conservationStatus: 'Vulnerable',
      );

      expect(
        WatchlistRuleService.instance.matchesRule(bird: eagle, rule: shapeRule),
        isTrue,
      );
      expect(
        WatchlistRuleService.instance.matchesRule(bird: sparrow, rule: shapeRule),
        isFalse,
      );

      final entries = [
        WatchlistEntryModel(
          id: 'e1',
          watchlistId: 'w1',
          birdId: 'b2',
          bird: sparrow,
          status: WatchlistEntryStatus.toObserve,
          addedDate: now,
          createdAt: now,
        ),
        WatchlistEntryModel(
          id: 'e2',
          watchlistId: 'w1',
          birdId: 'b1',
          bird: eagle,
          status: WatchlistEntryStatus.observed,
          addedDate: now.add(const Duration(days: 1)),
          createdAt: now,
        ),
      ];

      final byName = WatchlistRuleService.instance
          .sortEntries(entries, SmartWatchlistSortOption.nameAZ);
      expect(byName.first.displayName, 'Black Kite');

      final byRarity = WatchlistRuleService.instance
          .sortEntries(entries, SmartWatchlistSortOption.rarity);
      expect(byRarity.first.displayName, 'House Sparrow');
    });

    testWidgets('MyWatchlistSummaryCard renders counts and empty state message',
        (tester) async {
      final summary = WatchlistSummaryDTO(
        watchlist: WatchlistModel(
          watchlistId: 'w0',
          type: WatchlistType.myWatchlist,
          title: 'My Watchlist',
          createdAt: DateTime.utc(2026, 1, 1),
        ),
        observedCount: 0,
        totalCount: 0,
        unobservedPreviewImages: const [],
        observedPreviewImages: const [],
        subtitle: 'All Watchlists',
        dateText: '',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                MyWatchlistSummaryCard(summary: summary, onTap: () {}),
                WatchlistActionCard(
                  icon: Icons.add,
                  title: 'Log Observation',
                  color: Colors.green,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        find.text('Add a bird to your watchlist to begin your birding journey!'),
        findsOneWidget,
      );
      expect(find.text('To observe'), findsOneWidget);
      expect(find.text('Observed'), findsOneWidget);
      expect(find.text('Log Observation'), findsOneWidget);
    });
  });

  group('Identification Scoring, ColorFamilyMatcher & UI', () {
    test('ColorFamilyMatcher scores exact, adjacent, and mismatched colors', () {
      expect(
        ColorFamilyMatcher.points(userHex: '#D32F2F', birdHex: '#C62828'),
        10, // Both red
      );
      expect(
        ColorFamilyMatcher.points(userHex: '#D32F2F', birdHex: '#F57C00'),
        5, // Red <-> Orange adjacent
      );
      expect(
        ColorFamilyMatcher.points(userHex: '#D32F2F', birdHex: '#1976D2'),
        0, // Red <-> Blue unrelated
      );
    });

    test('IdentificationManager.runFilter ranks matching shape, size, and field marks highest', () {
      final mgr = IdentificationManager.instance;
      const shape = BirdShapeModel(birdShapeId: 'Accipitridae', name: 'Kites');
      const fm = FieldMarkModel(id: 'fm1', shapeId: 'Accipitridae', area: 'Wings');
      const v1 = FieldMarkVariantModel(id: 'v1', fieldMarkId: 'fm1', name: 'Broad');
      const v2 = FieldMarkVariantModel(id: 'v2', fieldMarkId: 'fm1', name: 'Pointed');

      const kite = BirdModel(
        birdId: 'b1',
        commonName: 'Black Kite',
        staticImageName: 'kite_black',
        shapeId: 'Accipitridae',
        sizeCategory: 3,
      );
      const shikra = BirdModel(
        birdId: 'b2',
        commonName: 'Shikra',
        staticImageName: 'shikra',
        shapeId: 'Accipitridae',
        sizeCategory: 1,
      );

      mgr.setTestCatalog(
        shapes: const [shape],
        fieldMarks: const [fm],
        variants: const [v1, v2],
        birds: const [kite, shikra],
        linksByBirdId: const {
          'b1': [
            BirdFieldMarkLinkModel(
              birdId: 'b1',
              area: 'Wings',
              variantId: 'v1',
              colorHex: '#5D4037',
            ),
          ],
          'b2': [
            BirdFieldMarkLinkModel(
              birdId: 'b2',
              area: 'Wings',
              variantId: 'v2',
              colorHex: '#9B9B9B',
            ),
          ],
        },
      );

      mgr.selectedShape = shape;
      mgr.selectedSizeCategory = 3;
      mgr.selectedFieldMarks['fm1'] = v1;
      mgr.runFilter();

      expect(mgr.results.length, 2);
      expect(mgr.results.first.bird.commonName, 'Black Kite');
      expect(
        mgr.results.first.confidence,
        greaterThan(mgr.results.last.confidence),
      );
    });

    testWidgets('IdSizeScreen renders size brackets and info dialog', (tester) async {
      IdentificationManager.instance.resetFlow();
      IdentificationManager.instance.buildFlow([
        FilterCategory.dateLocation,
        FilterCategory.size,
      ]);

      await tester.pumpWidget(
        const MaterialApp(home: IdSizeScreen()),
      );

      expect(find.text('Estimate Size'), findsOneWidget);
      expect(find.text('Flowerpecker–Sparrow sized'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();
      expect(find.text('Bird Size Guide'), findsOneWidget);
    });

    testWidgets('IdentificationHomeScreen enforces >= 2 options and Field Marks auto-selects Shape',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: IdentificationHomeScreen()),
      );
      await tester.pump();

      expect(find.text('Identify Bird'), findsOneWidget);
      expect(find.text('Please select at least two options.'), findsNothing);

      // Deselect Size -> only Location & Date remains -> warning appears
      await tester.tap(find.text('Size'));
      await tester.pump();
      expect(find.text('Please select at least two options.'), findsOneWidget);

      // Select Field Marks -> auto-selects Shape -> warning disappears
      await tester.tap(find.text('Field Marks'));
      await tester.pump();
      expect(find.text('Please select at least two options.'), findsNothing);
    });
  });
}
