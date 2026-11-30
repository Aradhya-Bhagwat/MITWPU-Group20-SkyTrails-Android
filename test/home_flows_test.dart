import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skytrails/features/home/models/home_models.dart';
import 'package:skytrails/features/home/screens/all_spots_screen.dart';
import 'package:skytrails/features/home/screens/all_upcoming_birds_screen.dart';
import 'package:skytrails/features/home/screens/predict_map_screen.dart';
import 'package:skytrails/features/home/services/home_repository.dart';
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
      expect(SkyTrailsApiService.instance.gridId(18.5204, 73.8567), '18.5_73.5');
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
                  ]
                ],
                [
                  [
                    [74.0, 19.0],
                    [74.1, 19.0],
                    [74.1, 19.1],
                    [74.0, 19.0],
                  ]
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
    testWidgets('SightabilityRing and SightabilityGraphView render scores', (tester) async {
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

    testWidgets('NewsCard formats published date and uppercases source pill', (tester) async {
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
                child: NewsCard(
                  item: item,
                  onTap: () => tapped = true,
                ),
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

    testWidgets('YourAreaCard renders Urban terrain, season, and handles subcard taps', (tester) async {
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
    });

    testWidgets('PredictMapScreen shows input sheet with location, dates, radius, and Done', (tester) async {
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
    });

    testWidgets('PredictMapScreen output mode renders results and expands 52-week sightability chart', (tester) async {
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
    });

    testWidgets('AllUpcomingBirdsScreen and AllSpotsScreen display grids', (tester) async {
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
}
