import 'package:material_ui/material_ui.dart';
import '../models/watchlist_models.dart';
import '../services/watchlist_repository.dart';
import '../widgets/custom_watchlist_card.dart';
import 'edit_watchlist_screen.dart';
import 'smart_watchlist_screen.dart';

enum _GridSort { nameAZ, nameZA, mostObserved }

/// Grid/list screen for Curated or Shared watchlists,
/// matching iOS `CustomWatchlistViewController` & `SharedWatchlistsViewController`.
class CustomWatchlistsGridScreen extends StatefulWidget {
  final WatchlistType type;

  const CustomWatchlistsGridScreen({
    super.key,
    required this.type,
  });

  @override
  State<CustomWatchlistsGridScreen> createState() =>
      _CustomWatchlistsGridScreenState();
}

class _CustomWatchlistsGridScreenState
    extends State<CustomWatchlistsGridScreen> {
  String _searchQuery = '';
  _GridSort _sort = _GridSort.nameAZ;
  List<WatchlistSummaryDTO> _items = [];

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
    final dash = await WatchlistRepository.instance.loadDashboardData();
    final raw =
        widget.type == WatchlistType.shared ? dash.shared : dash.custom;
    if (mounted) {
      setState(() => _items = raw);
    }
  }

  List<WatchlistSummaryDTO> get _filtered {
    var list = _items.where((w) {
      if (_searchQuery.trim().isEmpty) return true;
      return w.title.toLowerCase().contains(_searchQuery.trim().toLowerCase());
    }).toList();

    switch (_sort) {
      case _GridSort.nameAZ:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case _GridSort.nameZA:
        list.sort((a, b) => b.title.toLowerCase().compareTo(a.title.toLowerCase()));
        break;
      case _GridSort.mostObserved:
        list.sort((a, b) => b.observedCount.compareTo(a.observedCount));
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.type == WatchlistType.shared
        ? 'Shared Watchlists'
        : 'Curated Watchlists';
    final visible = _filtered;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          PopupMenuButton<_GridSort>(
            icon: const Icon(Icons.filter_list),
            onSelected: (val) => setState(() => _sort = val),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _GridSort.nameAZ, child: Text('Name (A-Z)')),
              PopupMenuItem(value: _GridSort.nameZA, child: Text('Name (Z-A)')),
              PopupMenuItem(
                value: _GridSort.mostObserved,
                child: Text('Most Observed'),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EditWatchlistScreen(watchlistType: widget.type),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search watchlists',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? const Center(
                    child: Text(
                      'No watchlists found.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount:
                          MediaQuery.of(context).size.width > 700 ? 3 : 2,
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: 0.85,
                    ),
                    itemCount: visible.length,
                    itemBuilder: (_, index) {
                      final dto = visible[index];
                      return CustomWatchlistCard(
                        summary: dto,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SmartWatchlistScreen(
                                mode: widget.type == WatchlistType.shared
                                    ? SmartWatchlistPresentationMode.shared
                                    : SmartWatchlistPresentationMode.custom,
                                title: dto.title,
                                watchlistId: dto.id,
                              ),
                            ),
                          );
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
