import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../watchlist/widgets/watchlist_image_helper.dart';
import '../models/identification_models.dart';

/// Shared iOS-matching header bar with circular pill buttons + thin blue
/// progress bar used across all Identification flow steps.
class IdFlowHeader extends StatelessWidget {
  final String title;
  final double? progress;
  final VoidCallback? onBack;
  final IconData backIcon;
  final String? backTooltip;
  final VoidCallback? onInfo;
  final VoidCallback? onConfirm;

  const IdFlowHeader({
    super.key,
    required this.title,
    this.progress,
    this.onBack,
    this.backIcon = Icons.chevron_left,
    this.backTooltip,
    this.onInfo,
    this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pillColor = isDark ? const Color(0xFF2C2C2E) : Colors.white;
    final borderColor = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08);
    final shadow = BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.09),
      blurRadius: 8,
      offset: const Offset(0, 2),
    );

    Widget pillButton({
      required IconData icon,
      required VoidCallback? onTap,
      String? tooltip,
      Color? iconColor,
    }) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        padding: EdgeInsets.zero,
        icon: Icon(
          icon,
          size: 22,
          color: iconColor ??
              (onTap != null
                  ? Theme.of(context).colorScheme.onSurface
                  : Colors.grey.withValues(alpha: 0.45)),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: SizedBox(
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      decoration: BoxDecoration(
                        color: pillColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: borderColor),
                        boxShadow: [shadow],
                      ),
                      child: pillButton(
                        icon: backIcon,
                        tooltip: backTooltip ?? 'Back',
                        onTap: onBack ?? () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 96),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onInfo != null || onConfirm != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        decoration: BoxDecoration(
                          color: pillColor,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: borderColor),
                          boxShadow: [shadow],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (onInfo != null)
                              pillButton(
                                icon: Icons.info_outline,
                                tooltip: 'Guide',
                                onTap: onInfo,
                              ),
                            if (onInfo != null && onConfirm != null)
                              Container(
                                width: 1,
                                height: 22,
                                color: borderColor,
                              ),
                            if (onConfirm != null || onInfo == null)
                              pillButton(
                                icon: Icons.check,
                                tooltip: 'Next',
                                onTap: onConfirm,
                                iconColor: onConfirm != null
                                    ? Theme.of(context).colorScheme.onSurface
                                    : Colors.grey.withValues(alpha: 0.45),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (progress != null)
          LinearProgressIndicator(
            value: progress!.clamp(0.0, 1.0),
            minHeight: 2.5,
            backgroundColor: Colors.grey.withValues(alpha: 0.2),
            color: AppTheme.systemBlue,
          ),
      ],
    );
  }
}

/// Anatomy category card (`id_bird_<area>`) matching iOS `CategoryCell.swift`.
class IdCategoryTile extends StatelessWidget {
  final String area;
  final String? iconUrl;
  final bool selected;
  final VoidCallback onTap;
  final double width;
  final double height;

  const IdCategoryTile({
    super.key,
    required this.area,
    required this.iconUrl,
    required this.selected,
    required this.onTap,
    this.width = 140,
    this.height = 96,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = selected
        ? AppTheme.systemBlue.withValues(alpha: isDark ? 0.24 : 0.10)
        : (isDark ? const Color(0xFF1C1C1E) : Colors.white);
    final borderColor = selected
        ? AppTheme.systemBlue
        : (isDark ? Colors.grey.shade700 : Colors.grey.shade400);

    return Semantics(
      label: area,
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: width,
          height: height,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: selected ? 2.5 : 1.0,
            ),
          ),
          child: iconUrl != null
              ? Image.network(
                  iconUrl!,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => _fallback(),
                )
              : _fallback(),
        ),
      ),
    );
  }

  Widget _fallback() => Image.asset(
        'assets/images/id_icn_field_marks.png',
        fit: BoxFit.contain,
      );
}

/// Groups identification history sessions by `dd-MM-yyyy` matching iOS
/// `IdentificationViewController.groupHistoriesByDate`.
List<({String date, List<IdentificationSessionModel> items})> groupSessionsByDate(
  List<IdentificationSessionModel> sessions,
) {
  final sorted = [...sessions]
    ..sort((a, b) => b.observationDate.compareTo(a.observationDate));
  final grouped = <String, List<IdentificationSessionModel>>{};
  for (final s in sorted) {
    final d = s.observationDate;
    final key =
        '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
    grouped.putIfAbsent(key, () => []).add(s);
  }
  final sections = grouped.entries
      .map((e) => (date: e.key, items: e.value))
      .toList();
  return sections;
}

/// Date capsule header pill (`29-11-2026`) matching iOS `HistorySectionHeaderView.swift`.
class IdHistoryDatePill extends StatelessWidget {
  final String dateLabel;

  const IdHistoryDatePill({super.key, required this.dateLabel});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 12, bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: (isDark ? const Color(0xFF1C1C1E) : Colors.white)
              .withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Theme.of(context)
                .colorScheme
                .onSurface
                .withValues(alpha: 0.14),
          ),
        ),
        child: Text(
          dateLabel,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// Full-bleed rounded history card with frosted glass bird capsule at bottom-left,
/// matching iOS `HistoryCollectionViewCell.swift`.
class IdHistoryCard extends StatelessWidget {
  final IdentificationSessionModel session;
  final VoidCallback onTap;

  const IdHistoryCard({
    super.key,
    required this.session,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final title = session.winningBirdName ?? 'Unknown Species';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
          ),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            WatchlistBirdImage(
              imagePathOrKey: session.winningBirdImage,
              fallbackKeys: [session.winningBirdName, session.winningBirdId],
              borderRadius: BorderRadius.circular(20),
              width: double.infinity,
              height: double.infinity,
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.55, 1.0],
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.42),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Align(
                alignment: Alignment.centerLeft,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.black : Colors.white)
                            .withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: (isDark ? Colors.white : Colors.black)
                              .withValues(alpha: 0.10),
                          width: 0.5,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.flutter_dash,
                            size: 14,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
