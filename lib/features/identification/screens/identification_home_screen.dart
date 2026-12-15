import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/account_sheet.dart';
import '../../auth/services/user_session.dart';
import '../../navigation/widgets/liquid_glass_nav_bar.dart';
import '../models/identification_models.dart';
import '../services/identification_manager.dart';
import '../widgets/id_flow_chrome.dart';
import 'id_date_location_screen.dart';
import 'id_field_marks_screen.dart';
import 'id_result_screen.dart';
import 'id_shape_screen.dart';
import 'id_size_screen.dart';
import 'identification_history_screen.dart';

/// Identification Home screen matching iOS `IdentificationViewController.swift`.
class IdentificationHomeScreen extends StatefulWidget {
  const IdentificationHomeScreen({super.key});

  @override
  State<IdentificationHomeScreen> createState() =>
      _IdentificationHomeScreenState();
}

class _IdentificationHomeScreenState extends State<IdentificationHomeScreen> {
  final Set<FilterCategory> _selected = {
    FilterCategory.dateLocation,
    FilterCategory.size,
  };
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    IdentificationManager.instance.addListener(_onManagerUpdate);
    UserSession.instance.addListener(_onAuthChanged);
    _init();
  }

  @override
  void dispose() {
    IdentificationManager.instance.removeListener(_onManagerUpdate);
    UserSession.instance.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (UserSession.instance.isAuthenticated) {
      IdentificationManager.instance.syncWithServer();
    }
  }

  void _onManagerUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _init() async {
    await IdentificationManager.instance.ensureLoaded();
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _refresh() async {
    await IdentificationManager.instance.syncWithServer();
    if (mounted) setState(() {});
  }

  void _toggleOption(FilterCategory cat) {
    setState(() {
      if (cat == FilterCategory.shape || cat == FilterCategory.fieldMarks) {
        if (_selected.contains(cat)) {
          _selected.remove(FilterCategory.shape);
          _selected.remove(FilterCategory.fieldMarks);
        } else {
          _selected.add(FilterCategory.shape);
          _selected.add(FilterCategory.fieldMarks);
        }
        return;
      }

      if (_selected.contains(cat)) {
        _selected.remove(cat);
      } else {
        _selected.add(cat);
      }
    });
  }

  void _startFlow() {
    if (_selected.length < 2) return;
    final mgr = IdentificationManager.instance;
    mgr.resetFlow();
    mgr.selectedLocation = LocationService.instance.locationName;
    mgr.buildFlow(
      FilterCategory.values.where(_selected.contains).toList(),
    );

    final firstStep = mgr.flowSteps.first;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _screenForStep(firstStep),
      ),
    );
  }

  Widget _screenForStep(IdentificationStep step) {
    switch (step) {
      case IdentificationStep.dateLocation:
        return const IdDateLocationScreen();
      case IdentificationStep.size:
        return const IdSizeScreen();
      case IdentificationStep.shape:
        return const IdShapeScreen();
      case IdentificationStep.fieldMarks:
        return const IdFieldMarksScreen();
      case IdentificationStep.gui:
      case IdentificationStep.result:
        return const IdResultScreen();
    }
  }

  void _onProfileTap() => AccountSheet.show(context);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    final canStart = _selected.length >= 2 && !_isLoading;
    final histories = IdentificationManager.instance.historySessions;
    final sections = groupSessionsByDate(histories);
    final bottomInset = RootShellScope.of(context)?.bottomPadding ?? 16.0;

    final cardBg = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final cardShadow = isDark
        ? null
        : [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 7,
              offset: const Offset(0, 3),
            ),
          ];

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          slivers: [
            RootScreenHeaderSliver(
              title: 'Identify Bird',
              onProfileTap: _onProfileTap,
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset),
              sliver: SliverList.list(
                children: [
                  const Text(
                    'How would you like to start Identification?',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
                  ),
                  if (_selected.length < 2) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Please select at least two options.',
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  // Criteria Options Card matching iOS table container
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: cardShadow,
                    ),
                    child: Material(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: FilterCategory.values.map((cat) {
                          final isChecked = _selected.contains(cat);
                          return Column(
                            children: [
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 2,
                                ),
                                leading: _iconForCategory(context, cat),
                                title: Text(
                                  cat.title,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                                trailing: isChecked
                                    ? const Icon(
                                        Icons.check,
                                        size: 20,
                                        color: AppTheme.systemBlue,
                                      )
                                    : null,
                                onTap: () => _toggleOption(cat),
                              ),
                              if (cat != FilterCategory.values.last)
                                Divider(
                                  height: 1,
                                  indent: 56,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.10),
                                ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // iOS-style floating white card Start button
                  GestureDetector(
                    onTap: canStart ? _startFlow : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 48,
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: canStart ? 0.12 : 0.06,
                                  ),
                                  blurRadius: canStart ? 7 : 4,
                                  offset: Offset(0, canStart ? 3 : 2),
                                ),
                              ],
                      ),
                      alignment: Alignment.center,
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'Start',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color: canStart
                                    ? Theme.of(context).colorScheme.onSurface
                                    : Colors.grey.shade400,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // History Header + Date Sections
                  InkWell(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const IdentificationHistoryScreen(),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'History',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right,
                            size: 22,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (sections.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          'No identification history yet.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  else
                    for (final sec in sections.take(4)) ...[
                      IdHistoryDatePill(dateLabel: sec.date),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: sec.items.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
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
                                  builder: (_) =>
                                      const IdResultScreen(isFromHistory: true),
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
      ),
    );
  }

  Widget _iconForCategory(BuildContext context, FilterCategory cat) {
    final tint = Theme.of(context).colorScheme.onSurface;
    switch (cat) {
      case FilterCategory.dateLocation:
        return Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            border: Border.all(color: tint, width: 1.6),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(Icons.near_me_outlined, size: 17, color: tint),
        );
      case FilterCategory.size:
        return Image.asset(
          'assets/images/id_icn_size.png',
          width: 28,
          height: 28,
          color: tint,
        );
      case FilterCategory.shape:
        return Image.asset(
          'assets/images/id_icn_shape_bird_question.png',
          width: 28,
          height: 28,
          color: tint,
        );
      case FilterCategory.fieldMarks:
        return Image.asset(
          'assets/images/id_icn_field_marks.png',
          width: 28,
          height: 28,
          color: tint,
        );
    }
  }
}
