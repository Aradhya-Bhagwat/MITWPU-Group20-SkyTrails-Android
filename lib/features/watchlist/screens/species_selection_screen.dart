import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../models/watchlist_models.dart';
import '../services/watchlist_repository.dart';
import '../widgets/watchlist_image_helper.dart';
import 'unobserved_detail_screen.dart';

/// Multi-select species picker matching iOS `SpeciesSelectionViewController.swift`
/// and `SpeciesSelectionCoordinator.swift`.
class SpeciesSelectionScreen extends StatefulWidget {
  final String? targetWatchlistId;
  final bool shouldUseRuleMatching;

  const SpeciesSelectionScreen({
    super.key,
    this.targetWatchlistId,
    this.shouldUseRuleMatching = false,
  });

  @override
  State<SpeciesSelectionScreen> createState() => _SpeciesSelectionScreenState();
}

class _SpeciesSelectionScreenState extends State<SpeciesSelectionScreen> {
  List<BirdModel> _allBirds = [];
  final Set<String> _selectedIds = {};
  String _searchQuery = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadBirds();
  }

  Future<void> _loadBirds() async {
    final birds = await WatchlistRepository.instance.fetchAllBirds();
    if (mounted) {
      setState(() {
        _allBirds = birds;
        _isLoading = false;
      });
    }
  }

  List<BirdModel> get _filtered {
    if (_searchQuery.trim().isEmpty) return _allBirds;
    final q = _searchQuery.trim().toLowerCase();
    return _allBirds
        .where((b) =>
            b.commonName.toLowerCase().contains(q) ||
            (b.scientificName?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  Future<void> _startDetailLoop() async {
    final chosen = _allBirds.where((b) => _selectedIds.contains(b.birdId)).toList();
    if (chosen.isEmpty) return;

    var activeWatchlistId = widget.targetWatchlistId;
    var useRuleMatching = widget.shouldUseRuleMatching;

    for (final bird in chosen) {
      if (!mounted) return;
      final savedWatchlistId = await Navigator.of(context).push<String?>(
        MaterialPageRoute<String?>(
          builder: (_) => UnobservedDetailScreen(
            watchlistId: activeWatchlistId,
            bird: bird,
            shouldUseRuleMatching: useRuleMatching,
          ),
        ),
      );
      if (savedWatchlistId != null && savedWatchlistId.isNotEmpty) {
        activeWatchlistId = savedWatchlistId;
        useRuleMatching = false;
      }
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Species'),
        actions: [
          if (_selectedIds.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.check, color: AppTheme.systemBlue),
              onPressed: _startDetailLoop,
              tooltip: 'Next',
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search species',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? const Center(
                        child: Text(
                          'No species found.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: visible.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final bird = visible[index];
                          final selected = _selectedIds.contains(bird.birdId);
                          return ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            tileColor: Theme.of(context).cardColor,
                            leading: WatchlistBirdImage(
                              imagePathOrKey: bird.imageUrl ?? bird.staticImageName,
                              fallbackKeys: [bird.commonName, bird.ebirdSpeciesCode],
                              width: 52,
                              height: 52,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            title: Text(
                              bird.commonName,
                              style: const TextStyle(fontWeight: FontWeight.w500),
                            ),
                            subtitle: bird.scientificName != null
                                ? Text(
                                    bird.scientificName!,
                                    style: const TextStyle(fontStyle: FontStyle.italic),
                                  )
                                : null,
                            trailing: Icon(
                              selected
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: selected ? AppTheme.systemBlue : Colors.grey,
                            ),
                            onTap: () {
                              setState(() {
                                if (selected) {
                                  _selectedIds.remove(bird.birdId);
                                } else {
                                  _selectedIds.add(bird.birdId);
                                }
                              });
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
