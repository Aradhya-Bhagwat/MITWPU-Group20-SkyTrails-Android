import 'package:material_ui/material_ui.dart';
import '../../watchlist/widgets/watchlist_image_helper.dart';
import '../models/identification_models.dart';
import '../services/identification_manager.dart';
import 'id_result_screen.dart';

enum _HistorySort { recent, nameAZ, nameZA }

/// Full identification history list matching iOS `IdentificationHistoryListViewController.swift`.
class IdentificationHistoryScreen extends StatefulWidget {
  const IdentificationHistoryScreen({super.key});

  @override
  State<IdentificationHistoryScreen> createState() =>
      _IdentificationHistoryScreenState();
}

class _IdentificationHistoryScreenState
    extends State<IdentificationHistoryScreen> {
  String _search = '';
  _HistorySort _sort = _HistorySort.recent;

  List<IdentificationSessionModel> get _items {
    var list = IdentificationManager.instance.historySessions.where((s) {
      if (_search.trim().isEmpty) return true;
      return (s.winningBirdName ?? '')
          .toLowerCase()
          .contains(_search.trim().toLowerCase());
    }).toList();

    switch (_sort) {
      case _HistorySort.recent:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;
      case _HistorySort.nameAZ:
        list.sort((a, b) => (a.winningBirdName ?? '')
            .toLowerCase()
            .compareTo((b.winningBirdName ?? '').toLowerCase()));
        break;
      case _HistorySort.nameZA:
        list.sort((a, b) => (b.winningBirdName ?? '')
            .toLowerCase()
            .compareTo((a.winningBirdName ?? '').toLowerCase()));
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          PopupMenuButton<_HistorySort>(
            icon: const Icon(Icons.filter_list),
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _HistorySort.recent, child: Text('Most Recent')),
              PopupMenuItem(value: _HistorySort.nameAZ, child: Text('Name (A-Z)')),
              PopupMenuItem(value: _HistorySort.nameZA, child: Text('Name (Z-A)')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search species...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Text(
                      'No history entries found.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount:
                          MediaQuery.of(context).size.width > 700 ? 3 : 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.9,
                    ),
                    itemBuilder: (_, index) {
                      final session = items[index];
                      return GestureDetector(
                        onTap: () {
                          IdentificationManager.instance
                              .loadSessionForReview(session);
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  const IdResultScreen(isFromHistory: true),
                            ),
                          );
                        },
                        child: Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: WatchlistBirdImage(
                                    imagePathOrKey: session.winningBirdImage,
                                    width: double.infinity,
                                    height: double.infinity,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  session.winningBirdName ?? 'Unidentified',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  session.locationDisplayName ?? 'Unknown location',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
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
          ),
        ],
      ),
    );
  }
}
