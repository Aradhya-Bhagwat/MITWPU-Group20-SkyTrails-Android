import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/bird_network_image.dart';
import '../models/home_models.dart';
import 'bird_migration_map_screen.dart';

/// Paged Start/End Date configurator matching iOS `BirdDateInputViewController.swift`.
class BirdDateInputScreen extends StatefulWidget {
  final List<BirdDateInput> initialBirds;

  const BirdDateInputScreen({
    super.key,
    required this.initialBirds,
  });

  @override
  State<BirdDateInputScreen> createState() => _BirdDateInputScreenState();
}

class _BirdDateInputScreenState extends State<BirdDateInputScreen> {
  late final PageController _pageController;
  late List<BirdDateInput> _items;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _items = List<BirdDateInput>.from(widget.initialBirds);
    _pageController = PageController(viewportFraction: 0.9);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  Future<void> _pickDate(int index, {required bool isStart}) async {
    final item = _items[index];
    final initial = isStart ? item.startDate : item.endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2028),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        final adjustedEnd =
            item.endDate.isBefore(picked) ? picked : item.endDate;
        _items[index] =
            item.copyWith(startDate: picked, endDate: adjustedEnd);
      } else {
        final adjustedStart =
            picked.isBefore(item.startDate) ? picked : item.startDate;
        _items[index] =
            item.copyWith(startDate: adjustedStart, endDate: picked);
      }
    });
  }

  void _applyPreset(int index, int days) {
    final start = DateTime.now();
    final end = start.add(Duration(days: days));
    setState(() {
      _items[index] = _items[index].copyWith(startDate: start, endDate: end);
    });
  }

  void _removeAt(int index) {
    if (_items.length <= 1) return;
    setState(() {
      _items.removeAt(index);
      if (_currentPage >= _items.length) {
        _currentPage = _items.length - 1;
      }
    });
  }

  void _submit() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BirdMigrationMapScreen(
          birds: _items,
          isPredictFlow: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Migration Window'),
        actions: [
          TextButton(
            onPressed: _submit,
            child: const Text(
              'Done',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(
              'Choose target dates for each species (${_currentPage + 1} of ${_items.length})',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.65),
              ),
            ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: _items.length,
              onPageChanged: (idx) => setState(() => _currentPage = idx),
              itemBuilder: (context, index) {
                final item = _items[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 12,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                    ),
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                BirdNetworkImage(
                                  imageKeys: [
                                    item.imageName,
                                    item.commonName,
                                    item.ebirdSpeciesCode,
                                  ],
                                  fit: BoxFit.cover,
                                  fallback: Container(
                                    color: AppTheme.systemTeal
                                        .withValues(alpha: 0.14),
                                    child: const Icon(
                                      Icons.flutter_dash,
                                      size: 56,
                                      color: AppTheme.systemTeal,
                                    ),
                                  ),
                                ),
                                if (_items.length > 1)
                                  Positioned(
                                    top: 10,
                                    right: 10,
                                    child: IconButton.filledTonal(
                                      onPressed: () => _removeAt(index),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          item.commonName,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _DateRowButton(
                          label: 'Start Date',
                          value: _formatDate(item.startDate),
                          onTap: () => _pickDate(index, isStart: true),
                        ),
                        const SizedBox(height: 10),
                        _DateRowButton(
                          label: 'End Date',
                          value: _formatDate(item.endDate),
                          onTap: () => _pickDate(index, isStart: false),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          children: [
                            ActionChip(
                              label: const Text('7 Days'),
                              onPressed: () => _applyPreset(index, 7),
                            ),
                            ActionChip(
                              label: const Text('30 Days'),
                              onPressed: () => _applyPreset(index, 30),
                            ),
                            ActionChip(
                              label: const Text('90 Days'),
                              onPressed: () => _applyPreset(index, 90),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_items.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _items.length,
                  (i) => Container(
                    width: i == _currentPage ? 16 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i == _currentPage
                          ? AppTheme.systemTeal
                          : Colors.grey.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.systemTeal,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _submit,
                child: const Text(
                  'Predict Routes',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateRowButton extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _DateRowButton({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today, size: 16, color: AppTheme.systemTeal),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppTheme.systemTeal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
