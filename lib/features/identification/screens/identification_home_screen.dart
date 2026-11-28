import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/account_sheet.dart';
import '../../../core/widgets/profile_location_header.dart';
import '../../watchlist/widgets/watchlist_image_helper.dart';
import '../models/identification_models.dart';
import '../services/identification_manager.dart';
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
    _init();
  }

  @override
  void dispose() {
    IdentificationManager.instance.removeListener(_onManagerUpdate);
    super.dispose();
  }

  void _onManagerUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _init() async {
    await IdentificationManager.instance.ensureLoaded();
    if (mounted) setState(() => _isLoading = false);
  }

  void _toggleOption(FilterCategory cat) {
    setState(() {
      if (_selected.contains(cat)) {
        _selected.remove(cat);
        if (cat == FilterCategory.shape) {
          _selected.remove(FilterCategory.fieldMarks);
        }
      } else {
        _selected.add(cat);
        if (cat == FilterCategory.fieldMarks) {
          _selected.add(FilterCategory.shape);
        }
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
    final canStart = _selected.length >= 2 && !_isLoading;
    final histories = IdentificationManager.instance.historySessions;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 96,
            flexibleSpace: const FlexibleSpaceBar(
              titlePadding: EdgeInsetsDirectional.only(start: 16, bottom: 14),
              title: Text(
                'Identify Bird',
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
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList.list(
              children: [
                const Text(
                  'How would you like to start Identification?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                if (_selected.length < 2)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Please select at least two options.',
                      style: TextStyle(color: Colors.red, fontSize: 13),
                    ),
                  ),
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: FilterCategory.values.map((cat) {
                      final isChecked = _selected.contains(cat);
                      return Column(
                        children: [
                          ListTile(
                            leading: _iconForCategory(cat),
                            title: Text(
                              cat.title,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              cat.subtitle,
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: Icon(
                              isChecked
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: isChecked ? AppTheme.systemBlue : Colors.grey,
                            ),
                            onTap: () => _toggleOption(cat),
                          ),
                          if (cat != FilterCategory.values.last)
                            const Divider(height: 1),
                        ],
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: canStart ? _startFlow : null,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'Start',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 24),
                InkWell(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const IdentificationHistoryScreen(),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'History',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.55),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (histories.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No identification history yet.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: histories.length.clamp(0, 6),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount:
                          MediaQuery.of(context).size.width > 700 ? 3 : 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.9,
                    ),
                    itemBuilder: (_, index) {
                      final session = histories[index];
                      return GestureDetector(
                        onTap: () {
                          IdentificationManager.instance
                              .loadSessionForReview(session);
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const IdResultScreen(isFromHistory: true),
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
                                  '${session.observationDate.year}-${session.observationDate.month}-${session.observationDate.day}',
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
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconForCategory(FilterCategory cat) {
    switch (cat) {
      case FilterCategory.dateLocation:
        return const Icon(Icons.location_on_outlined, size: 28, color: AppTheme.systemBlue);
      case FilterCategory.size:
        return Image.asset('assets/images/id_icn_size.png', width: 28, height: 28);
      case FilterCategory.shape:
        return Image.asset('assets/images/id_icn_shape_bird_question.png', width: 28, height: 28);
      case FilterCategory.fieldMarks:
        return Image.asset('assets/images/id_icn_field_marks.png', width: 28, height: 28);
    }
  }
}
