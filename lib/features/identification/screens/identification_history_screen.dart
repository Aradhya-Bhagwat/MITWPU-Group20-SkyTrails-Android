import 'package:material_ui/material_ui.dart';
import '../models/identification_models.dart';
import '../services/identification_manager.dart';
import '../widgets/id_flow_chrome.dart';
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
    final list = IdentificationManager.instance.historySessions.where((s) {
      if (_search.trim().isEmpty) return true;
      return (s.winningBirdName ?? '')
          .toLowerCase()
          .contains(_search.trim().toLowerCase());
    }).toList();

    switch (_sort) {
      case _HistorySort.recent:
        list.sort((a, b) => b.observationDate.compareTo(a.observationDate));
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
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    final items = _items;
    final sections = groupSessionsByDate(items);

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
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    children: [
                      for (final sec in sections) ...[
                        IdHistoryDatePill(dateLabel: sec.date),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: sec.items.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: isTablet ? 3 : 2,
                            crossAxisSpacing: isTablet ? 20 : 14,
                            mainAxisSpacing: 14,
                            childAspectRatio: 0.74,
                          ),
                          itemBuilder: (_, index) {
                            final session = sec.items[index];
                            return IdHistoryCard(
                              session: session,
                              onTap: () {
                                IdentificationManager.instance
                                    .loadSessionForReview(session);
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const IdResultScreen(
                                      isFromHistory: true,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
