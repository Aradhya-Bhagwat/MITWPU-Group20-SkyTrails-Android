import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../watchlist/screens/unobserved_detail_screen.dart';
import '../../watchlist/widgets/watchlist_image_helper.dart';
import '../services/identification_manager.dart';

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
    final candidates = IdentificationManager.instance.results;
    final canSave = candidates.isEmpty || _selectedIndex != null || widget.isFromHistory;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Identification Results'),
        leading: IconButton(
          icon: const Icon(Icons.restart_alt),
          onPressed: _restart,
          tooltip: 'Restart',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: canSave ? _saveAndExit : null,
            tooltip: 'Save & Done',
          ),
        ],
      ),
      body: candidates.isEmpty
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
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount:
                    MediaQuery.of(context).size.width > 700 ? 3 : 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (_, index) {
                final candidate = candidates[index];
                final isSelected = _selectedIndex == index;
                final bird = candidate.bird;

                return GestureDetector(
                  onTap: () => setState(() => _selectedIndex = index),
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: isSelected
                            ? AppTheme.systemBlue
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                WatchlistBirdImage(
                                  imagePathOrKey:
                                      bird.imageUrl ?? bird.staticImageName,
                                  width: double.infinity,
                                  height: double.infinity,
                                ),
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${candidate.confidencePercent}%',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: PopupMenuButton<String>(
                                    icon: const Icon(
                                      Icons.more_horiz,
                                      color: Colors.white,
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
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'watchlist',
                                        child: Text('Add to Watchlist'),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            bird.commonName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (bird.scientificName != null)
                            Text(
                              bird.scientificName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                                color: Colors.grey,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
