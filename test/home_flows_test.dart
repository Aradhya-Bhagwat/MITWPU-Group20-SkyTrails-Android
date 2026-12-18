import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skytrails/core/services/location_service.dart';
import 'package:skytrails/core/widgets/profile_location_header.dart';
import 'package:skytrails/features/home/models/home_models.dart';
import 'package:skytrails/features/home/screens/all_spots_screen.dart';
import 'package:skytrails/features/home/screens/all_upcoming_birds_screen.dart';
import 'package:skytrails/features/home/screens/bird_migration_map_screen.dart';
import 'package:skytrails/features/home/screens/predict_map_screen.dart';
import 'package:skytrails/features/home/services/dynamic_migration_path_builder.dart';
import 'package:skytrails/features/home/services/home_repository.dart';
import 'package:skytrails/features/home/services/route_interpolation_helper.dart';
import 'package:skytrails/features/home/services/skytrails_api_service.dart';
import 'package:skytrails/features/home/widgets/geojson_range_helper.dart';
import 'package:skytrails/features/home/widgets/news_card.dart';
import 'package:skytrails/features/home/widgets/sightability_graph_view.dart';
import 'package:skytrails/features/home/widgets/your_area_card.dart';

void main() {
  group('HomeRepository & GeoJSON helpers', () {
    test('seasonForWeek matches iOS week boundaries', () {
      final repo = HomeRepository.instance;
      expect(repo.seasonForWeek(10), 'Spring');
      expect(repo.seasonForWeek(20), 'Spring');
      expect(repo.seasonForWeek(21), 'Summer');
      expect(repo.seasonForWeek(26), 'Summer');
      expect(repo.seasonForWeek(27), 'Rainy');
      expect(repo.seasonForWeek(39), 'Rainy');
      expect(repo.seasonForWeek(40), 'Autumn');
      expect(repo.seasonForWeek(47), 'Autumn');
      expect(repo.seasonForWeek(48), 'Winter');
      expect(repo.seasonForWeek(2), 'Winter');
    });

    test('gridId snaps coordinates to 0.5 degree grid', () {
      expect(
        SkyTrailsApiService.instance.gridId(18.5204, 73.8567),
        '18.5_73.5',
      );
    });

    test('parseGeoJsonToPolygons decodes FeatureCollection MultiPolygon', () {
      final geo = {
        'type': 'FeatureCollection',
        'features': [
          {
            'type': 'Feature',
            'geometry': {
              'type': 'MultiPolygon',
              'coordinates': [
                [
                  [
                    [73.8, 18.5],
                    [73.9, 18.5],
                    [73.9, 18.6],
                    [73.8, 18.5],
                  ],
                ],
                [
                  [
                    [74.0, 19.0],
                    [74.1, 19.0],
                    [74.1, 19.1],
                    [74.0, 19.0],
                  ],
                ],
              ],
            },
          },
        ],
      };

      final polygons = parseGeoJsonToPolygons(geo);
      expect(polygons.length, 2);
      expect(polygons.first.points.first.latitude, 18.5);
      expect(polygons.first.points.first.longitude, 73.8);
    });
  });

  group('Home UI Widgets & Screens', () {
    testWidgets('SightabilityRing and SightabilityGraphView render scores', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const SightabilityRing(percent: 78),
                SightabilityGraphView(
                  scores: List<int>.generate(52, (i) => (i * 2).clamp(0, 99)),
                  currentWeek: 25,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('78%'), findsOneWidget);
      expect(find.text('52-Week Sightability'), findsOneWidget);
      expect(find.text('Week 25: 48%'), findsOneWidget);
      expect(find.text('Jan'), findsOneWidget);
      expect(find.text('Dec'), findsOneWidget);
    });

    testWidgets('NewsCard formats published date and uppercases source pill', (
      tester,
    ) async {
      var tapped = false;
      const item = NewsItem(
        title: 'Lights off for nature... and for your Florida neighbors during migration season',
        summary: 'Excessive nighttime lighting disrupts bird migration and confuses nocturnal animals across coastal flyways.',
        link: 'https://example.com',
        imageName: 'feather',
        publishedAt: '2026-11-27T10:00:00Z',
        sourceName: 'Tallahassee Democrat',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                height: 300,
                child: NewsCard(item: item, onTap: () => tapped = true),
              ),
            ),
          ),
        ),
      );

      expect(find.text('November 27, 2026'), findsOneWidget);
      expect(find.text('TALLAHASSEE DEMOCRAT'), findsOneWidget);
      expect(find.text('READ MORE'), findsOneWidget);

      await tester.tap(find.byType(NewsCard));
      expect(tapped, isTrue);
    });

    testWidgets(
      'YourAreaCard renders Urban terrain, season, and handles subcard taps',
      (tester) async {
        BirdSpeciesDisplay? tappedBird;
        BirdSpeciesDisplay? favBird;

        const hotspot = HotspotPrediction(
          placeName: 'Pune',
          locationDetail: 'Pune, Maharashtra',
          weekNumber: 'Week 25',
          speciesCount: 15,
          distanceString: 'Nearby',
          dateRange: 'Jun 14 – Jun 20',
          terrainTag: 'Urban',
          seasonTag: 'Summer',
          lat: 18.5204,
          lon: 73.8567,
          pinRadiusKm: 2.0,
          birdSpecies: [
            BirdSpeciesDisplay(
              birdName: 'Common Myna',
              birdImageName: 'Common Myna',
              sightabilityPercent: 85,
              ebirdSpeciesCode: 'commyn',
            ),
          ],
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: YourAreaCard(
                  hotspot: hotspot,
                  onBirdTap: (b) => tappedBird = b,
                  onToggleFavorite: (b) => favBird = b,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Pune'), findsOneWidget);
        expect(find.text('Urban'), findsOneWidget);
        expect(find.text('Summer Migration'), findsOneWidget);
        expect(find.text('Birds in Your Area'), findsOneWidget);
        expect(find.text('Common Myna'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.favorite_border));
        expect(favBird?.birdName, 'Common Myna');

        await tester.tap(find.text('Common Myna'));
        expect(tappedBird?.birdName, 'Common Myna');
      },
    );

    testWidgets(
      'PredictMapScreen shows input sheet with location, dates, radius, and Done',
      (tester) async {
        final now = DateTime(2026, 6, 15);
        await tester.pumpWidget(
          MaterialApp(
            home: PredictMapScreen(
              startInInputMode: true,
              initialInputs: [
                PredictionInputData(
                  locationName: 'Vetal Tekdi',
                  locationDetail: 'Pune',
                  latitude: 18.52,
                  longitude: 73.82,
                  areaValueKm: 5,
                  startDate: now,
                  endDate: now.add(const Duration(days: 7)),
                ),
              ],
            ),
          ),
        );

        expect(find.text('Find Your Spots'), findsOneWidget);
        expect(find.text('Spot Parameters'), findsOneWidget);
        expect(find.text('Done'), findsOneWidget);
        await tester.drag(find.text('Spot Parameters'), const Offset(0, -150));
        await tester.pump();
        expect(find.text('5 km'), findsOneWidget);
      },
    );

    testWidgets(
      'PredictMapScreen output mode renders results and expands 52-week sightability chart',
      (tester) async {
        final now = DateTime(2026, 6, 15);
        await tester.pumpWidget(
          MaterialApp(
            home: PredictMapScreen(
              startInInputMode: false,
              initialInputs: [
                PredictionInputData(
                  locationName: 'Vetal Tekdi',
                  locationDetail: 'Pune',
                  latitude: 18.52,
                  longitude: 73.82,
                  areaValueKm: 5,
                  startDate: now,
                  endDate: now.add(const Duration(days: 7)),
                ),
              ],
              initialResults: const [
                FinalPredictionResult(
                  birdName: 'Black Kite',
                  imageName: 'blkkit1',
                  likelySpot: 'Vetal Tekdi',
                  matchedInputIndex: 0,
                  lat: 18.52,
                  lon: 73.82,
                  spottingProbability: 82,
                  residencyStatus: 'Common Here',
                ),
              ],
            ),
          ),
        );

        expect(find.text('Vetal Tekdi'), findsWidgets);
        expect(find.text('Redo'), findsOneWidget);
        expect(find.text('Black Kite'), findsOneWidget);
        expect(find.text('82%'), findsOneWidget);

        await tester.tap(find.text('Black Kite'));
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('52-Week Sightability'), findsOneWidget);
        expect(find.text('Add to Watchlist'), findsOneWidget);
        expect(find.text('Predict Species'), findsOneWidget);
      },
    );

    testWidgets('AllUpcomingBirdsScreen and AllSpotsScreen display grids', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AllUpcomingBirdsScreen(
            watchlistBirds: [
              UpcomingBirdUI(
                imageName: 'Common Myna',
                title: 'Common Myna',
                date: 'Common Here',
              ),
            ],
            recommendedBirds: [
              UpcomingBirdUI(
                imageName: 'Spotted Owlet',
                title: 'Spotted Owlet',
                date: 'Look Out For',
              ),
            ],
            allUpcoming: [],
          ),
        ),
      );

      expect(find.text("This Week's Species"), findsOneWidget);
      expect(find.text('Predict Migrations'), findsOneWidget);
      expect(find.text('Discover New Birds'), findsOneWidget);
      expect(find.text('Common Myna'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: AllSpotsScreen(
            watchlistSpots: [],
            recommendedSpots: [
              PopularSpotUI(
                id: 'spot1',
                imageName: 'placeholder_image',
                title: 'Kavdi Pat',
                location: 'Pune',
                speciesCount: 263,
              ),
            ],
          ),
        ),
      );

      expect(find.text('Explore Hotspots'), findsOneWidget);
      expect(find.text('Your Saved Spots'), findsOneWidget);
      expect(find.text('Find Your Spots'), findsOneWidget);
      expect(find.text('Trending Hotspots'), findsOneWidget);
      expect(find.text('Kavdi Pat'), findsOneWidget);
    });
  });

  group('Dynamic Migration Path, Route Interpolation & Location Updates', () {
    tearDown(() async {
      SkyTrailsApiService.instance.configureForTesting();
      SharedPreferences.setMockInitialValues({});
      await LocationService.instance.clearLocationForTesting();
    });

    test('DynamicMigrationPathBuilder computes weighted centroids in chronological order', () {
      final center = DynamicMigrationPathBuilder.parseGridCenter('18.5_73.5');
      expect(center, isNotNull);
      expect(center!.lat, closeTo(18.75, 0.0001));
      expect(center.lon, closeTo(73.75, 0.0001));
      expect(DynamicMigrationPathBuilder.parseGridCenter('invalid'), isNull);

      const samples = [
        WeeklyGridSample(gridId: '18.0_74.0', weekNumber: 48, weight: 0.2),
        WeeklyGridSample(gridId: '20.5_76.5', weekNumber: 48, weight: 0.8),
        WeeklyGridSample(gridId: '12.0_77.0', weekNumber: 2, weight: 0.9),
      ];

      final trajectory = DynamicMigrationPathBuilder.buildTrajectory(
        samples: samples,
        orderedWeeks: const [48, 2],
        species: 'Black Kite',
      );
      expect(trajectory.length, 2);
      expect(trajectory[0].week, 48);
      expect(trajectory[1].week, 2);
      expect(trajectory[0].lat, closeTo(20.25, 0.0001));
      expect(trajectory[0].lon, closeTo(76.25, 0.0001));
      expect(trajectory[1].lat, closeTo(12.25, 0.0001));
      expect(trajectory[1].lon, closeTo(77.25, 0.0001));
      expect(DynamicMigrationPathBuilder.hasDistinctRoute(trajectory), isTrue);
    });

    test('DynamicMigrationPathBuilder seasonal weeks and stationary route detection', () {
      final expanded = DynamicMigrationPathBuilder.seasonalSampleWeeks(
        startWeek: 45,
        selectedWeeks: const [45],
        maxCount: 6,
      );
      expect(expanded.length, greaterThanOrEqualTo(4));
      expect(expanded.first, 45);

      const stationary = [
        MigrationTrajectoryPoint(
          lat: 18.5,
          lon: 73.8,
          week: 10,
          month: 'March',
          location: 'A',
          species: 'Test',
        ),
        MigrationTrajectoryPoint(
          lat: 18.5,
          lon: 73.8,
          week: 20,
          month: 'May',
          location: 'B',
          species: 'Test',
        ),
      ];
      expect(DynamicMigrationPathBuilder.hasDistinctRoute(stationary), isFalse);
    });

    test(
      'weekNumbersForRange preserves chronological order across year boundary',
      () {
        final weeks = HomeRepository.instance.weekNumbersForRange(
          DateTime(2026, 12, 1),
          DateTime(2027, 1, 15),
        );
        expect(weeks.first, greaterThanOrEqualTo(48));
        expect(weeks.last, lessThanOrEqualTo(3));
        expect(weeks.indexOf(1), greaterThan(weeks.indexOf(50)));
      },
    );

    test('centroidFromGeoJson computes Polygon bounding center', () {
      final geo = {
        'type': 'Feature',
        'geometry': {
          'type': 'Polygon',
          'coordinates': [
            [
              [72.0, 18.0],
              [76.0, 18.0],
              [76.0, 22.0],
              [72.0, 22.0],
              [72.0, 18.0],
            ],
          ],
        },
      };
      final center = centroidFromGeoJson(geo);
      expect(center, isNotNull);
      expect(center!.latitude, closeTo(20.0, 0.0001));
      expect(center.longitude, closeTo(74.0, 0.0001));
    });

    test(
      'RouteInterpolationHelper samples arc-length midpoint and cubic easing',
      () {
        const route = [
          LatLng(18.0, 73.0),
          LatLng(20.0, 75.0),
          LatLng(22.0, 77.0),
        ];

        final start = RouteInterpolationHelper.sample(route, 0.0);
        expect(start, isNotNull);
        expect(start!.coordinate.latitude, closeTo(18.0, 0.001));
        expect(start.coordinate.longitude, closeTo(73.0, 0.001));

        final mid = RouteInterpolationHelper.sample(route, 0.5);
        expect(mid, isNotNull);
        expect(mid!.coordinate.latitude, closeTo(20.0, 0.2));
        expect(mid.coordinate.longitude, closeTo(75.0, 0.2));
        expect(mid.trailCoordinates.length, greaterThanOrEqualTo(2));

        expect(
          RouteInterpolationHelper.easeInOutCubic(0.0),
          closeTo(0.0, 0.0001),
        );
        expect(
          RouteInterpolationHelper.easeInOutCubic(0.5),
          closeTo(0.5, 0.0001),
        );
        expect(
          RouteInterpolationHelper.easeInOutCubic(1.0),
          closeTo(1.0, 0.0001),
        );
      },
    );

    test('SkyTrailsApiService resolves missing species code and regional trend trajectory', () async {
      SkyTrailsApiService.instance.configureForTesting(
        httpClient: MockClient((request) async {
          if (request.url.path == '/rest/v1/birds') {
            return http.Response(
              jsonEncode([
                {'species_code': 'blakit1'},
              ]),
              200,
            );
          }
          if (request.url.path == '/rest/v1/regional_trends') {
            return http.Response(
              jsonEncode([
                {
                  'grid_id': '18.0_73.0',
                  'week_number': 48,
                  'species_data': [
                    {'id': 'blakit1', 'name': 'Black Kite', 'score': 0.85},
                  ],
                },
                {
                  'grid_id': '12.0_77.0',
                  'week_number': 2,
                  'species_data': [
                    {'id': 'blakit1', 'name': 'Black Kite', 'score': 0.70},
                  ],
                },
              ]),
              200,
            );
          }
          return http.Response('[]', 200);
        }),
      );

      final code = await SkyTrailsApiService.instance.fetchSpeciesCode(
        'Black Kite',
      );
      expect(code, 'blakit1');

      final trajectory = await SkyTrailsApiService.instance
          .fetchRegionalTrendTrajectory(
            speciesCode: 'blakit1',
            weeks: const [48, 2],
            commonName: 'Black Kite',
          );
      expect(trajectory.length, 2);
      expect(trajectory.first.week, 48);
      expect(trajectory.first.lat, closeTo(18.25, 0.0001));
      expect(trajectory.last.week, 2);
      expect(trajectory.last.lat, closeTo(12.25, 0.0001));
    });

    test('LocationService emits single atomic notification and respects denied state', () async {
      SharedPreferences.setMockInitialValues({});
      await LocationService.instance.clearLocationForTesting();

      LocationService.instance.setPermissionStatusForTesting(
        LocationPermissionStatus.denied,
        notify: false,
      );
      expect(LocationService.instance.shouldPromptLocationAccess, isTrue);
      expect(LocationService.instance.resolvedLat, isNull);
      expect(LocationService.instance.locationName, 'Enable Location');

      var notifyCount = 0;
      var observedManual = false;
      String? observedName;
      void listener() {
        notifyCount++;
        observedManual = LocationService.instance.isManualOverride;
        observedName = LocationService.instance.locationName;
      }

      LocationService.instance.addListener(listener);
      try {
        await LocationService.instance.setHomeLocation(
          lat: 19.0760,
          lon: 72.8777,
          name: 'Mumbai',
          isManual: true,
        );
      } finally {
        LocationService.instance.removeListener(listener);
      }

      expect(notifyCount, 1);
      expect(observedManual, isTrue);
      expect(observedName, 'Mumbai');
      expect(LocationService.instance.shouldPromptLocationAccess, isFalse);
    });

    testWidgets(
      'YourAreaLocationDeniedCard and ProfileLocationHeader show Enable Location CTA',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await LocationService.instance.clearLocationForTesting();
        LocationService.instance.setPermissionStatusForTesting(
          LocationPermissionStatus.denied,
          notify: false,
        );

        var enableTapped = false;
        var searchTapped = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  ProfileLocationHeader(onProfileTap: () {}),
                  YourAreaLocationDeniedCard(
                    onEnableLocation: () => enableTapped = true,
                    onSearchLocation: () => searchTapped = true,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('Enable Location'), findsNWidgets(2));
        expect(find.text('Location Access Needed'), findsOneWidget);
        expect(
          find.text('Enable location to view awesome birds in your area.'),
          findsOneWidget,
        );
        expect(find.text('Search Location'), findsOneWidget);

        await tester.tap(find.text('Search Location'));
        expect(searchTapped, isTrue);

        await tester.tap(find.text('Enable Location').last);
        expect(enableTapped, isTrue);
      },
    );

    testWidgets('YourAreaLocationDeniedCard fills phone and tablet widths', (
      tester,
    ) async {
      for (final size in [const Size(390, 844), const Size(1200, 900)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: YourAreaLocationDeniedCard(
                onEnableLocation: () {},
                onSearchLocation: () {},
              ),
            ),
          ),
        );

        final cardDecoration = find
            .descendant(
              of: find.byType(YourAreaLocationDeniedCard),
              matching: find.byType(DecoratedBox),
            )
            .first;
        expect(
          tester.getSize(cardDecoration).width,
          closeTo(size.width - 32, 1),
        );
      }

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
      'BirdMigrationMapScreen renders polished card without play/pause controls',
      (tester) async {
        final now = DateTime(2026, 11, 20);
        await tester.pumpWidget(
          MaterialApp(
            home: BirdMigrationMapScreen(
              birds: [
                BirdDateInput(
                  birdId: 'blakit1',
                  commonName: 'Black Kite',
                  imageName: 'blakit1',
                  ebirdSpeciesCode: 'blakit1',
                  startDate: now,
                  endDate: now.add(const Duration(days: 28)),
                ),
              ],
              isPredictFlow: true,
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Black Kite'), findsWidgets);
        expect(find.text('1 Species'), findsOneWidget);
        expect(find.byIcon(Icons.play_arrow), findsNothing);
        expect(find.byIcon(Icons.pause), findsNothing);
      },
    );
  });
}
