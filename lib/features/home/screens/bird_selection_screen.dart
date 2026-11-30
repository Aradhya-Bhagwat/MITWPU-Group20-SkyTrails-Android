import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/bird_network_image.dart';
import '../../watchlist/services/watchlist_repository.dart';
import '../models/home_models.dart';
import '../services/home_repository.dart';
import 'bird_date_input_screen.dart';

/// Multi-select species picker matching iOS `BirdSelectionViewController.swift`.
class BirdSelectionScreen extends StatefulWidget {
  final List<UpcomingBirdUI> initialRegionalBirds;

  const BirdSelectionScreen({
    super.key,
    this.initialRegionalBirds = const [],
  });

  @override
  State<BirdSelectionScreen> createState() => _BirdSelectionScreenState();
}

class _BirdSelectionScreenState extends State<BirdSelectionScreen> {
  final _searchController = TextEditingController();
  List<BirdDateInput> _allCandidates = [];
  final Set<String> _selectedKeys = {};
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadSpecies();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSpecies() async {
    final now = DateTime.now();
    final defaultEnd = now.add(const Duration(days: 7));
    final byKey = <String, BirdDateInput>{};

    // 1. Add ML trajectory birds (guaranteed route coverage)
    final mlMap = await HomeRepository.instance.loadMLTrajectories();
    final seeded = await WatchlistRepository.instance.fetchAllBirds();
    final seededByName = {
      for (final b in seeded) b.commonName.toLowerCase(): b,
    };

    for (final b in widget.initialRegionalBirds) {
      final key = b.title.toLowerCase();
      final match = seededByName[key];
      byKey[key] = BirdDateInput(
        birdId: match?.birdId ?? key,
        commonName: b.title,
        imageName: b.imageName,
        ebirdSpeciesCode: b.ebirdSpeciesCode ?? match?.ebirdSpeciesCode,
        startDate: now,
        endDate: defaultEnd,
      );
      if (_selectedKeys.length < 3) {
        _selectedKeys.add(key);
      }
    }

    for (final entry in mlMap.entries) {
      if (!byKey.containsKey(entry.key)) {
        final match = seededByName[entry.key];
        final display = entry.value.first.species;
        byKey[entry.key] = BirdDateInput(
          birdId: match?.birdId ?? entry.key,
          commonName: display,
          imageName: match?.ebirdSpeciesCode ?? display,
          ebirdSpeciesCode: match?.ebirdSpeciesCode,
          startDate: now,
          endDate: defaultEnd,
        );
      }
    }

    for (final b in seeded) {
      final key = b.commonName.toLowerCase();
      byKey.putIfAbsent(
        key,
        () => BirdDateInput(
          birdId: b.birdId,
          commonName: b.commonName,
          imageName: b.staticImageName.isNotEmpty
              ? b.staticImageName
              : (b.ebirdSpeciesCode ?? b.commonName),
          ebirdSpeciesCode: b.ebirdSpeciesCode,
          startDate: now,
          endDate: defaultEnd,
        ),
      );
    }

    final list = byKey.values.toList()
      ..sort((a, b) => a.commonName.compareTo(b.commonName));
    if (!mounted) return;
    setState(() {
      _allCandidates = list;
      _loading = false;
    });
  }

  List<BirdDateInput> get _filtered {
    if (_query.trim().isEmpty) return _allCandidates;
    final q = _query.trim().toLowerCase();
    return _allCandidates
        .where((b) => b.commonName.toLowerCase().contains(q))
        .toList();
  }

  void _proceed() {
    final selected = _allCandidates
        .where((b) => _selectedKeys.contains(b.commonName.toLowerCase()))
        .toList();
    if (selected.isEmpty) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BirdDateInputScreen(initialBirds: selected),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final items = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Species'),
        actions: [
          TextButton(
            onPressed: _selectedKeys.isEmpty ? null : _proceed,
            child: Text(
              'Next (${_selectedKeys.length})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search bird species...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
              onChanged: (val) => setState(() => _query = val),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 195,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: 0.85,
                    ),
                    itemCount: items.length,
                    itemBuilder: (_, index) {
                      final b = items[index];
                      final key = b.commonName.toLowerCase();
                      final isSelected = _selectedKeys.contains(key);
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selectedKeys.remove(key);
                            } else {
                              _selectedKeys.add(key);
                            }
                          });
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected
                                  ? AppTheme.systemTeal
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                            boxShadow: isDark
                                ? null
                                : [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.06),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                          ),
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        color: isDark
                                            ? const Color(0xFF2C2C2E)
                                            : const Color(0xFFF2F2F7),
                                        child: BirdNetworkImage(
                                          imageKeys: [
                                            b.imageName,
                                            b.commonName,
                                            b.ebirdSpeciesCode,
                                          ],
                                          fit: BoxFit.cover,
                                          fallback: const Center(
                                            child: Icon(
                                              Icons.flutter_dash,
                                              size: 38,
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 6,
                                      right: 6,
                                      child: Icon(
                                        isSelected
                                            ? Icons.check_circle
                                            : Icons.radio_button_unchecked,
                                        color: isSelected
                                            ? AppTheme.systemTeal
                                            : Colors.white70,
                                        size: 22,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                b.commonName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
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
