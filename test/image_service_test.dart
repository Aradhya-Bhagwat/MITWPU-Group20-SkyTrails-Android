import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skytrails/core/config/supabase_config.dart';
import 'package:skytrails/core/services/image_service.dart';
import 'package:skytrails/core/widgets/bird_network_image.dart';

void main() {
  group('ImageService', () {
    tearDown(() {
      ImageService.instance.configureForTesting();
    });

    test('candidatePathsForKey generates snake_case and apostrophe-free paths first', () {
      final sparrowPaths = ImageService.candidatePathsForKey('House Sparrow');
      expect(sparrowPaths.first, 'house_sparrow.jpg');
      expect(sparrowPaths, contains('birds/house_sparrow.jpg'));

      final bonellisPaths = ImageService.candidatePathsForKey("Bonelli's Eagle");
      expect(bonellisPaths.first, 'bonellis_eagle.jpg');

      final exactExtPaths = ImageService.candidatePathsForKey('baya_weaver.jpeg');
      expect(exactExtPaths.first, 'baya_weaver.jpeg');
      expect(exactExtPaths, contains('baya_weaver.jpg'));
    });

    test('toBirdBucketPublicUrl converts relative paths to public Supabase bird bucket URLs', () {
      expect(
        ImageService.instance.toBirdBucketPublicUrl('house_sparrow.jpg'),
        '${SupabaseConfig.projectUrl}/storage/v1/object/public/${SupabaseConfig.birdBucket}/house_sparrow.jpg',
      );
      expect(
        ImageService.instance.toBirdBucketPublicUrl('/birds/amur_falcon.jpg'),
        '${SupabaseConfig.projectUrl}/storage/v1/object/public/${SupabaseConfig.birdBucket}/birds/amur_falcon.jpg',
      );
      expect(
        ImageService.instance.toBirdBucketPublicUrl('https://cdn.example.com/a.jpg'),
        'https://cdn.example.com/a.jpg',
      );
    });

    test('resolveImageUrlAsync falls back from broken DB extension to working bucket image', () async {
      final requestedUrls = <String>[];
      final mockClient = MockClient((request) async {
        requestedUrls.add(request.url.toString());
        if (request.method == 'GET' && request.url.path.endsWith('bird_manifest.json')) {
          return http.Response('{"error":"not_found"}', 404);
        }
        if (request.method == 'HEAD' && request.url.path.endsWith('/bird/baya_weaver.jpg')) {
          return http.Response('', 200);
        }
        return http.Response('', 400);
      });

      ImageService.instance.configureForTesting(
        httpClient: mockClient,
        birdUrlFetcher: () async => {
          'Baya Weaver': 'baya_weaver.jpeg',
        },
      );

      final resolved = await ImageService.instance.resolveImageUrlAsync(['Baya Weaver', 'baywea1']);
      expect(
        resolved,
        '${SupabaseConfig.projectUrl}/storage/v1/object/public/bird/baya_weaver.jpg',
      );
      // Cached on subsequent synchronous or async lookup
      expect(ImageService.instance.resolveImageUrl('Baya Weaver'), resolved);
      expect(ImageService.instance.resolveImageUrl('baywea1'), resolved);
      expect(
        requestedUrls.any((u) => u.endsWith('/bird/baya_weaver.jpeg')),
        isTrue,
      );
    });

    test('resolveImageUrlAsync probes bird bucket when DB has no entry and returns null when missing', () async {
      final mockClient = MockClient((request) async {
        if (request.method == 'HEAD' && request.url.path.endsWith('/bird/amur_falcon.jpg')) {
          return http.Response('', 200);
        }
        return http.Response('', 404);
      });

      ImageService.instance.configureForTesting(
        httpClient: mockClient,
        birdUrlFetcher: () async => {},
      );

      final found = await ImageService.instance.resolveImageUrlAsync(['Amur Falcon']);
      expect(
        found,
        '${SupabaseConfig.projectUrl}/storage/v1/object/public/bird/amur_falcon.jpg',
      );

      final missing = await ImageService.instance.resolveImageUrlAsync(['Unknown Mystery Bird']);
      expect(missing, isNull);

      final placeholder = await ImageService.instance.resolveImageUrlAsync(['placeholder_bird', '']);
      expect(placeholder, isNull);
    });
  });

  group('BirdNetworkImage', () {
    tearDown(() {
      ImageService.instance.configureForTesting();
    });

    testWidgets('shows fallback widget when placeholder or unresolvable', (tester) async {
      final mockClient = MockClient((_) async => http.Response('', 404));
      ImageService.instance.configureForTesting(
        httpClient: mockClient,
        birdUrlFetcher: () async => {},
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BirdNetworkImage(
              imageKeys: ['placeholder_bird'],
              fallback: Text('FALLBACK'),
            ),
          ),
        ),
      );
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: BirdNetworkImage(
              imageKeys: ['Missing Species'],
              fallback: Text('FALLBACK'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('FALLBACK'), findsOneWidget);
    });
  });
}
