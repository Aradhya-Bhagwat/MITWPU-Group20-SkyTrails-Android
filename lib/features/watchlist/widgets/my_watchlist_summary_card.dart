import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../models/watchlist_models.dart';
import 'watchlist_image_helper.dart';

/// Summary card matching iOS `MyWatchlistCollectionViewCell.swift` with dual photo slideshows.
class MyWatchlistSummaryCard extends StatefulWidget {
  final WatchlistSummaryDTO summary;
  final VoidCallback onTap;

  const MyWatchlistSummaryCard({
    super.key,
    required this.summary,
    required this.onTap,
  });

  @override
  State<MyWatchlistSummaryCard> createState() => _MyWatchlistSummaryCardState();
}

class _MyWatchlistSummaryCardState extends State<MyWatchlistSummaryCard> {
  Timer? _timer;
  int _unobservedIndex = 0;
  int _observedIndex = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      final unobsLen = widget.summary.unobservedPreviewImages.length;
      final obsLen = widget.summary.observedPreviewImages.length;
      if (unobsLen > 1 || obsLen > 1) {
        setState(() {
          if (unobsLen > 1) _unobservedIndex = (_unobservedIndex + 1) % unobsLen;
          if (obsLen > 1) _observedIndex = (_observedIndex + 1) % obsLen;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final unobsImgs = widget.summary.unobservedPreviewImages;
    final obsImgs = widget.summary.observedPreviewImages;
    final bothEmpty = unobsImgs.isEmpty && obsImgs.isEmpty;

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        height: 250,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(18),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Expanded(
              child: bothEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          'Add a bird to your watchlist to begin your birding journey!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: _GallerySlot(
                            imageKey: unobsImgs.isEmpty
                                ? null
                                : unobsImgs[_unobservedIndex % unobsImgs.length],
                            placeholder: 'Add species you want to see them here',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _GallerySlot(
                            imageKey: obsImgs.isEmpty
                                ? null
                                : obsImgs[_observedIndex % obsImgs.length],
                            placeholder:
                                'Log your sightings to build your observed gallery',
                          ),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatPill(
                    count: widget.summary.unobservedCount,
                    label: 'To observe',
                    color: AppTheme.systemOrange,
                    icon: Icons.visibility_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatPill(
                    count: widget.summary.observedCount,
                    label: 'Observed',
                    color: AppTheme.systemGreen,
                    icon: Icons.check_circle_outline,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GallerySlot extends StatelessWidget {
  final String? imageKey;
  final String placeholder;

  const _GallerySlot({required this.imageKey, required this.placeholder});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (imageKey == null) {
      return Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(12),
        alignment: Alignment.center,
        child: Text(
          placeholder,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      );
    }
    return WatchlistBirdImage(
      imagePathOrKey: imageKey,
      width: double.infinity,
      height: double.infinity,
      borderRadius: BorderRadius.circular(12),
    );
  }
}

class _StatPill extends StatelessWidget {
  final int count;
  final String label;
  final Color color;
  final IconData icon;

  const _StatPill({
    required this.count,
    required this.label,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
