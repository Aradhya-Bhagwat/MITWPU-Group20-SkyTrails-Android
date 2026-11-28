import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/account_sheet.dart';
import '../../../core/widgets/profile_location_header.dart';
import '../../auth/services/user_session.dart';
import '../models/watchlist_models.dart';
import '../services/watchlist_repository.dart';
import '../widgets/custom_watchlist_card.dart';
import '../widgets/my_watchlist_summary_card.dart';
import '../widgets/watchlist_action_card.dart';
import 'custom_watchlists_grid_screen.dart';
import 'edit_watchlist_screen.dart';
import 'observed_detail_screen.dart';
import 'smart_watchlist_screen.dart';
import 'species_selection_screen.dart';

/// Watchlist dashboard matching iOS `WatchlistHomeViewController.swift`.
class WatchlistHomeScreen extends StatefulWidget {
  const WatchlistHomeScreen({super.key});

  @override
  State<WatchlistHomeScreen> createState() => _WatchlistHomeScreenState();
}

class _WatchlistHomeScreenState extends State<WatchlistHomeScreen> {
  WatchlistDashboardData? _data;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WatchlistRepository.instance.addListener(_reloadLocal);
    UserSession.instance.addListener(_onAuthChanged);
    _initialLoad();
  }

  @override
  void dispose() {
    WatchlistRepository.instance.removeListener(_reloadLocal);
    UserSession.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    _initialLoad();
  }

  Future<void> _initialLoad() async {
    await _reloadLocal();
    await WatchlistRepository.instance.syncWithServer();
    await _reloadLocal();
  }

  Future<void> _reloadLocal() async {
    final data = await WatchlistRepository.instance.loadDashboardData();
    if (mounted) {
      setState(() {
        _data = data;
        _isLoading = false;
      });
    }
  }

  void _onProfileTap() => AccountSheet.show(context);

  Future<void> _showLongPressOptions(WatchlistSummaryDTO dto) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(dto.title, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Edit'),
              onTap: () => Navigator.of(ctx).pop('edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () => Navigator.of(ctx).pop('delete'),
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

    if (action == 'edit' && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EditWatchlistScreen(
            watchlistIdToEdit: dto.id,
            watchlistType: dto.type == WatchlistType.shared
                ? WatchlistType.shared
                : WatchlistType.custom,
          ),
        ),
      );
    } else if (action == 'delete' && mounted) {
      await WatchlistRepository.instance.deleteWatchlist(dto.id);
    }
  }

  Future<void> _openLogObservation() async {
    final wlId = await WatchlistRepository.instance.ensureMyWatchlistExists();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ObservedDetailScreen(
          watchlistId: wlId,
          shouldUseRuleMatching: true,
        ),
      ),
    );
  }

  Future<void> _openSpeciesToObserve() async {
    final wlId = await WatchlistRepository.instance.ensureMyWatchlistExists();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SpeciesSelectionScreen(
          targetWatchlistId: wlId,
          shouldUseRuleMatching: true,
        ),
      ),
    );
  }

  Future<void> _openCreateWatchlist({WatchlistType type = WatchlistType.custom}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditWatchlistScreen(watchlistType: type),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final isEmptyState = data?.isMyWatchlistEmptyState ?? false;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _initialLoad,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: 96,
              flexibleSpace: const FlexibleSpaceBar(
                titlePadding: EdgeInsetsDirectional.only(start: 16, bottom: 14),
                title: Text(
                  'Watchlist',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 12, top: 6),
                  child: ProfileLocationHeader(onProfileTap: _onProfileTap),
                ),
              ],
            ),
            if (_isLoading && data == null)
              const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              // Section 0: Summary
              SliverToBoxAdapter(
                child: _WatchlistSectionHeader(
                  title: 'Summary',
                  onChevronTap: data?.myWatchlist == null
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SmartWatchlistScreen(
                                mode: SmartWatchlistPresentationMode.myWatchlist,
                                title: 'Summary',
                                watchlistId: data!.myWatchlist!.id,
                              ),
                            ),
                          );
                        },
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: isEmptyState
                      ? Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: WatchlistActionCard(
                                    icon: Icons.add_a_photo_outlined,
                                    title: 'Record Sighting',
                                    color: Colors.grey,
                                    enabled: false,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: WatchlistActionCard(
                                    icon: Icons.playlist_add,
                                    title: 'Species to observe',
                                    color: Colors.grey,
                                    enabled: false,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: WatchlistActionCard(
                                icon: Icons.playlist_add_check,
                                title: 'Start New List',
                                color: AppTheme.systemBlue,
                                onTap: () => _openCreateWatchlist(),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            if (data?.myWatchlist != null)
                              MyWatchlistSummaryCard(
                                summary: data!.myWatchlist!,
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => SmartWatchlistScreen(
                                        mode: SmartWatchlistPresentationMode
                                            .myWatchlist,
                                        title: 'Summary',
                                        watchlistId: data.myWatchlist!.id,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: WatchlistActionCard(
                                    icon: Icons.add_a_photo_outlined,
                                    title: 'Log Observation',
                                    color: AppTheme.systemGreen,
                                    onTap: _openLogObservation,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: WatchlistActionCard(
                                    icon: Icons.playlist_add,
                                    title: 'Species to observe',
                                    color: AppTheme.systemOrange,
                                    onTap: _openSpeciesToObserve,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
              ),

              // Section 1: Curated Watchlists
              SliverToBoxAdapter(
                child: _WatchlistSectionHeader(
                  title: 'Curated Watchlists',
                  onPlusTap: () => _openCreateWatchlist(type: WatchlistType.custom),
                  onChevronTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CustomWatchlistsGridScreen(
                          type: WatchlistType.custom,
                        ),
                      ),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: (data?.custom.isEmpty ?? true)
                    ? Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Container(
                          height: 170,
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardColor,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Image.asset(
                                'assets/images/watchlist_empty_bird.png',
                                width: 72,
                                height: 72,
                                fit: BoxFit.contain,
                              ),
                              const SizedBox(width: 14),
                              const Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'No custom watchlists yet',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      'Create a watchlist to organize birds you want to track',
                                      style: TextStyle(fontSize: 13, color: Colors.grey),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : SizedBox(
                        height: 210,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: data!.custom.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 14),
                          itemBuilder: (_, index) {
                            final dto = data.custom[index];
                            return SizedBox(
                              width: 185,
                              child: CustomWatchlistCard(
                                summary: dto,
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => SmartWatchlistScreen(
                                        mode: SmartWatchlistPresentationMode.custom,
                                        title: dto.title,
                                        watchlistId: dto.id,
                                      ),
                                    ),
                                  );
                                },
                                onLongPress: () => _showLongPressOptions(dto),
                              ),
                            );
                          },
                        ),
                      ),
              ),

              // Section 2: Shared Watchlists
              SliverToBoxAdapter(
                child: _WatchlistSectionHeader(
                  title: 'Shared Watchlists',
                  onPlusTap: () => _openCreateWatchlist(type: WatchlistType.shared),
                  onChevronTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CustomWatchlistsGridScreen(
                          type: WatchlistType.shared,
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (data != null && data.shared.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverList.separated(
                    itemCount: data.shared.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, index) {
                      final dto = data.shared[index];
                      return SizedBox(
                        height: 140,
                        child: CustomWatchlistCard(
                          summary: dto,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SmartWatchlistScreen(
                                  mode: SmartWatchlistPresentationMode.shared,
                                  title: dto.title,
                                  watchlistId: dto.id,
                                ),
                              ),
                            );
                          },
                          onLongPress: () => _showLongPressOptions(dto),
                        ),
                      );
                    },
                  ),
                )
              else
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 28),
                    child: Text(
                      'No shared watchlists yet.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WatchlistSectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onPlusTap;
  final VoidCallback? onChevronTap;

  const _WatchlistSectionHeader({
    required this.title,
    this.onPlusTap,
    this.onChevronTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onChevronTap,
              child: Row(
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (onChevronTap != null) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.55),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (onPlusTap != null)
            IconButton(
              onPressed: onPlusTap,
              icon: const Icon(Icons.add, color: AppTheme.systemBlue),
              tooltip: 'Create Watchlist',
            ),
        ],
      ),
    );
  }
}
