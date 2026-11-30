import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../models/watchlist_models.dart';
import '../services/watchlist_repository.dart';
import '../widgets/watchlist_image_helper.dart';
import 'edit_watchlist_screen.dart';
import 'observed_detail_screen.dart';
import 'species_selection_screen.dart';
import 'unobserved_detail_screen.dart';

/// Entries list screen matching iOS `SmartWatchlistViewController.swift`.
class SmartWatchlistScreen extends StatefulWidget {
  final SmartWatchlistPresentationMode mode;
  final String title;
  final String? watchlistId;

  const SmartWatchlistScreen({
    super.key,
    required this.mode,
    required this.title,
    this.watchlistId,
  });

  @override
  State<SmartWatchlistScreen> createState() => _SmartWatchlistScreenState();
}

class _SmartWatchlistScreenState extends State<SmartWatchlistScreen> {
  int _filterSegment = 0; // 0: All, 1: Observed, 2: To observe
  String _searchQuery = '';
  SmartWatchlistSortOption _sortOption = SmartWatchlistSortOption.nameAZ;

  List<WatchlistEntryModel> _entries = [];
  List<BirdModel> _recommendations = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WatchlistRepository.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    WatchlistRepository.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final res = await WatchlistRepository.instance.fetchSmartWatchlistData(
      mode: widget.mode,
      watchlistId: widget.watchlistId,
      filterSegment: _filterSegment,
      searchQuery: _searchQuery,
      sortOption: _sortOption,
    );
    if (mounted) {
      setState(() {
        _entries = res.entries;
        _recommendations = res.recommendations;
        _isLoading = false;
      });
    }
  }

  Future<void> _onTapAdd() async {
    if (_filterSegment == 1) {
      await _openObserved();
      return;
    }
    if (_filterSegment == 2) {
      await _openSpeciesSelection();
      return;
    }

    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.check_circle, color: AppTheme.systemGreen),
              title: const Text('Add to Observed'),
              onTap: () => Navigator.of(ctx).pop('observed'),
            ),
            ListTile(
              leading: const Icon(Icons.visibility, color: AppTheme.systemOrange),
              title: const Text('Add to To observe'),
              onTap: () => Navigator.of(ctx).pop('unobserved'),
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Cancel'),
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (choice == 'observed') {
      await _openObserved();
    } else if (choice == 'unobserved') {
      await _openSpeciesSelection();
    }
  }

  Future<void> _openObserved({WatchlistEntryModel? entry, BirdModel? bird}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ObservedDetailScreen(
          watchlistId: widget.watchlistId,
          entry: entry,
          bird: bird,
          shouldUseRuleMatching: false,
        ),
      ),
    );
  }

  Future<void> _openUnobserved({WatchlistEntryModel? entry, BirdModel? bird}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UnobservedDetailScreen(
          watchlistId: widget.watchlistId,
          entry: entry,
          bird: bird,
          shouldUseRuleMatching: false,
        ),
      ),
    );
  }

  Future<void> _openSpeciesSelection() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SpeciesSelectionScreen(
          targetWatchlistId: widget.watchlistId,
          shouldUseRuleMatching: false,
        ),
      ),
    );
  }

  Future<void> _onTapRecommendedBird(BirdModel bird) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(bird.commonName, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.check_circle, color: AppTheme.systemGreen),
              title: const Text('Add to Observed'),
              onTap: () => Navigator.of(ctx).pop('observed'),
            ),
            ListTile(
              leading: const Icon(Icons.visibility, color: AppTheme.systemOrange),
              title: const Text('Add to Find List'),
              onTap: () => Navigator.of(ctx).pop('unobserved'),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (choice == 'observed') {
      await _openObserved(bird: bird);
    } else if (choice == 'unobserved') {
      await _openUnobserved(bird: bird);
    }
  }

  @override
  Widget build(BuildContext context) {
    final showAddEdit = widget.mode == SmartWatchlistPresentationMode.custom ||
        widget.mode == SmartWatchlistPresentationMode.shared;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          PopupMenuButton<SmartWatchlistSortOption>(
            icon: const Icon(Icons.filter_list),
            onSelected: (opt) {
              setState(() => _sortOption = opt);
              _load();
            },
            itemBuilder: (_) => SmartWatchlistSortOption.values
                .map((opt) => PopupMenuItem(value: opt, child: Text(opt.label)))
                .toList(),
          ),
          if (showAddEdit) ...[
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: _onTapAdd,
            ),
            if (widget.watchlistId != null)
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => EditWatchlistScreen(
                        watchlistIdToEdit: widget.watchlistId,
                        watchlistType: widget.mode == SmartWatchlistPresentationMode.shared
                            ? WatchlistType.shared
                            : WatchlistType.custom,
                      ),
                    ),
                  );
                },
              ),
          ],
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search birds',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) {
                _searchQuery = v;
                _load();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment<int>(value: 0, label: Text('All')),
                  ButtonSegment<int>(value: 1, label: Text('Observed')),
                  ButtonSegment<int>(value: 2, label: Text('To observe')),
                ],
                selected: {_filterSegment},
                showSelectedIcon: false,
                onSelectionChanged: (s) {
                  if (s.isNotEmpty) {
                    setState(() => _filterSegment = s.first);
                    _load();
                  }
                },
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _recommendations.isNotEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text(
                              'Recommended Birds to Get Started',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                          ..._recommendations.map(
                            (b) => _BirdRowTile(
                              title: b.commonName,
                              subtitle: b.family ?? 'Tap to add to watchlist',
                              imageKey: b.imageUrl ?? b.staticImageName,
                              fallbackKeys: [b.commonName, b.ebirdSpeciesCode],
                              isObserved: false,
                              onTap: () => _onTapRecommendedBird(b),
                            ),
                          ),
                        ],
                      )
                    : _entries.isEmpty
                        ? const Center(
                            child: Text(
                              'No birds in this view yet.',
                              style: TextStyle(color: Colors.grey),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _entries.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (_, index) {
                              final entry = _entries[index];
                              final photoKey = entry.photos.isNotEmpty
                                  ? (entry.photos.first.storageUrl ??
                                      entry.photos.first.imagePath)
                                  : (entry.bird?.imageUrl ??
                                      entry.bird?.staticImageName);
                              final dateStr = entry.observationDate != null
                                  ? _formatDate(entry.observationDate!)
                                  : (entry.toObserveStartDate != null
                                      ? _formatDate(entry.toObserveStartDate!)
                                      : 'Pending');

                              return Dismissible(
                                key: ValueKey(entry.id),
                                direction: DismissDirection.endToStart,
                                background: Container(
                                  alignment: Alignment.centerRight,
                                  padding: const EdgeInsets.only(right: 20),
                                  decoration: BoxDecoration(
                                    color: Colors.red,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(Icons.delete, color: Colors.white),
                                ),
                                onDismissed: (_) => WatchlistRepository.instance
                                    .deleteEntry(entry.id, entry.watchlistId),
                                child: _BirdRowTile(
                                  title: entry.displayName,
                                  subtitle:
                                      '$dateStr${entry.locationDisplayName != null ? ' • ${entry.locationDisplayName}' : ''}',
                                  imageKey: photoKey,
                                  fallbackKeys: [
                                    entry.bird?.commonName,
                                    entry.bird?.staticImageName,
                                    entry.bird?.ebirdSpeciesCode,
                                    entry.displayName,
                                  ],
                                  isObserved: entry.isObserved,
                                  notifyUpcoming: entry.notifyUpcoming,
                                  onToggleRemind: entry.isObserved
                                      ? null
                                      : () => WatchlistRepository.instance
                                          .toggleNotifyUpcoming(entry),
                                  onTap: () {
                                    if (entry.isObserved) {
                                      _openObserved(entry: entry, bird: entry.bird);
                                    } else {
                                      _openUnobserved(entry: entry, bird: entry.bird);
                                    }
                                  },
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

class _BirdRowTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? imageKey;
  final List<String?> fallbackKeys;
  final bool isObserved;
  final bool notifyUpcoming;
  final VoidCallback? onToggleRemind;
  final VoidCallback onTap;

  const _BirdRowTile({
    required this.title,
    required this.subtitle,
    required this.imageKey,
    this.fallbackKeys = const [],
    required this.isObserved,
    this.notifyUpcoming = false,
    this.onToggleRemind,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 92,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(14),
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
        child: Row(
          children: [
            WatchlistBirdImage(
              imagePathOrKey: imageKey,
              fallbackKeys: fallbackKeys,
              width: 72,
              height: 72,
              borderRadius: BorderRadius.circular(12),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
            if (onToggleRemind != null)
              IconButton(
                onPressed: onToggleRemind,
                icon: Icon(
                  notifyUpcoming ? Icons.notifications_active : Icons.notifications_none,
                  color: notifyUpcoming ? AppTheme.systemOrange : Colors.grey,
                ),
                tooltip: 'Toggle reminder',
              )
            else
              Icon(
                isObserved ? Icons.check_circle : Icons.chevron_right,
                color: isObserved ? AppTheme.systemGreen : Colors.grey,
              ),
          ],
        ),
      ),
    );
  }
}
