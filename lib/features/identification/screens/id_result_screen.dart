import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../home/models/home_models.dart';
import '../../home/screens/bird_migration_map_screen.dart';
import '../../watchlist/screens/unobserved_detail_screen.dart';
import '../../watchlist/widgets/watchlist_image_helper.dart';
import '../services/identification_manager.dart';
import '../widgets/id_flow_chrome.dart';

/// Identification Results screen matching iOS `ResultViewController.swift`.
class IdResultScreen extends StatefulWidget {
  final bool isFromHistory;

  const IdResultScreen({
    super.key,
    this.isFromHistory = false,
  });

  @override
  State<IdResultScreen> createState() => _IdResultScreenState();
}

class _IdResultScreenState extends State<IdResultScreen> {
  int? _selectedIndex;

  Future<void> _saveAndExit() async {
    final mgr = IdentificationManager.instance;
    final candidates = mgr.results;
    final winner = (_selectedIndex != null && _selectedIndex! < candidates.length)
        ? candidates[_selectedIndex!]
        : (candidates.isNotEmpty ? candidates.first : null);

    bool updateExisting = true;
    if (mgr.isReloadFlowActive && mgr.currentSession != null) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Save Changes'),
          content: const Text(
            'Update the existing identification session or save as a new entry?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('cancel'),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('new'),
              child: const Text('New'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('update'),
              child: const Text('Update'),
            ),
          ],
        ),
      );
      if (choice == null || choice == 'cancel') return;
      updateExisting = (choice == 'update');
    }

    await mgr.saveSession(
      winningCandidate: winner,
      updateExisting: updateExisting,
    );
    mgr.resetFlow();

    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void _restart() {
    IdentificationManager.instance.resetFlow();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final candidates = IdentificationManager.instance.results;
    final canSave = candidates.isEmpty || _selectedIndex != null || widget.isFromHistory;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : Colors.white,
      body: Column(
        children: [
          IdFlowHeader(
            title: 'Identification Results',
            backIcon: Icons.restart_alt,
            backTooltip: 'Restart',
            onBack: _restart,
            onConfirm: canSave ? _saveAndExit : null,
          ),
          Expanded(
            child: candidates.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No matching species found for the selected criteria. Try adjusting your filters.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 15),
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: candidates.length,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 210,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (_, index) {
                final candidate = candidates[index];
                final isSelected = _selectedIndex == index;
                final bird = candidate.bird;
                final confText = '${(candidate.confidence * 100).toStringAsFixed(1)}%';

                return GestureDetector(
                  onTap: () => setState(() => _selectedIndex = index),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppTheme.systemBlue
                              .withValues(alpha: isDark ? 0.24 : 0.10)
                          : (isDark ? const Color(0xFF1C1C1E) : Colors.white),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.systemBlue
                            : (isDark
                                ? Colors.grey.shade700
                                : Colors.grey.shade300),
                        width: isSelected ? 3 : 1,
                      ),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                    ),
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: WatchlistBirdImage(
                            imagePathOrKey:
                                bird.imageUrl ?? bird.staticImageName,
                            fallbackKeys: [
                              bird.commonName,
                              bird.ebirdSpeciesCode,
                            ],
                            width: double.infinity,
                            height: double.infinity,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                bird.commonName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: Icon(
                                Icons.more_horiz,
                                size: 20,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              onSelected: (action) {
                                if (action == 'watchlist') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => UnobservedDetailScreen(
                                        bird: bird,
                                        shouldUseRuleMatching: true,
                                      ),
                                    ),
                                  );
                                } else if (action == 'predict') {
                                  final now = DateTime.now();
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => BirdMigrationMapScreen(
                                        birds: [
                                          BirdDateInput(
                                            birdId: bird.birdId,
                                            commonName: bird.commonName,
                                            imageName: bird.imageUrl ??
                                                bird.staticImageName,
                                            ebirdSpeciesCode:
                                                bird.ebirdSpeciesCode,
                                            startDate: now,
                                            endDate: now.add(
                                              const Duration(days: 7),
                                            ),
                                          ),
                                        ],
                                        isPredictFlow: false,
                                      ),
                                    ),
                                  );
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'watchlist',
                                  child: Text('Add to Watchlist'),
                                ),
                                PopupMenuItem(
                                  value: 'predict',
                                  child: Text('Predict Migrations'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          confText,
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
