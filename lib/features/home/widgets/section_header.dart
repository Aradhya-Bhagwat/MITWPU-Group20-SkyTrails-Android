import 'package:material_ui/material_ui.dart';

/// Section header matching iOS `SectionHeaderCollectionReusableView`.
class SectionHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onChevronTap;

  const SectionHeader({
    super.key,
    required this.title,
    this.onChevronTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: InkWell(
        onTap: onChevronTap,
        borderRadius: BorderRadius.circular(8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (onChevronTap != null)
              Icon(
                Icons.chevron_right,
                size: 22,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
              ),
          ],
        ),
      ),
    );
  }
}
