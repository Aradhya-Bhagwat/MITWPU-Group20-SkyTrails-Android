import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../models/home_models.dart';
import '../widgets/prediction_action_card.dart';
import '../widgets/upcoming_bird_card.dart';
import 'bird_migration_map_screen.dart';
import 'bird_selection_screen.dart';

/// Full species directory matching iOS `AllUpcomingBirdsViewController.swift`.
class AllUpcomingBirdsScreen extends StatelessWidget {
  final List<UpcomingBirdUI> watchlistBirds;
  final List<UpcomingBirdUI> recommendedBirds;
  final List<UpcomingBirdUI> allUpcoming;

  const AllUpcomingBirdsScreen({
    super.key,
    required this.watchlistBirds,
    required this.recommendedBirds,
    required this.allUpcoming,
  });

  void _openBirdMap(BuildContext context, UpcomingBirdUI bird) {
    final now = DateTime.now();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BirdMigrationMapScreen(
          birds: [
            BirdDateInput(
              birdId: bird.ebirdSpeciesCode ?? bird.title,
              commonName: bird.title,
              imageName: bird.imageName,
              ebirdSpeciesCode: bird.ebirdSpeciesCode,
              startDate: now,
              endDate: now.add(const Duration(days: 7)),
            ),
          ],
          isPredictFlow: false,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firstSection =
        watchlistBirds.isNotEmpty ? watchlistBirds : allUpcoming.take(6).toList();
    final secondSection = recommendedBirds.isNotEmpty
        ? recommendedBirds
        : allUpcoming;

    return Scaffold(
      appBar: AppBar(title: const Text("This Week's Species")),
      body: CustomScrollView(
        slivers: [
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Text(
                'Regional Sightings',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 195,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.78,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (index == 0) {
                    return PredictionActionCard(
                      icon: Icons.alt_route_rounded,
                      title: 'Predict Migrations',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => BirdSelectionScreen(
                            initialRegionalBirds: allUpcoming,
                          ),
                        ),
                      ),
                    );
                  }
                  final bird = firstSection[index - 1];
                  return UpcomingBirdCard(
                    bird: bird,
                    onTap: () => _openBirdMap(context, bird),
                  );
                },
                childCount: firstSection.length + 1,
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 24, 16, 10),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, color: AppTheme.systemTeal, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Discover New Birds',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 195,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.78,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final bird = secondSection[index];
                  return UpcomingBirdCard(
                    bird: bird,
                    onTap: () => _openBirdMap(context, bird),
                  );
                },
                childCount: secondSection.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
