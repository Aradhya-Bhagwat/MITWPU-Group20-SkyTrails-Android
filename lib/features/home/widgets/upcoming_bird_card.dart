import 'package:material_ui/material_ui.dart';
import '../../../core/services/image_service.dart';
import '../../../core/theme/app_theme.dart';
import '../models/home_models.dart';

/// Upcoming bird card matching iOS `UpcomingBirdsCollectionViewCell.swift`.
class UpcomingBirdCard extends StatelessWidget {
  final UpcomingBirdUI bird;
  final VoidCallback onTap;

  const UpcomingBirdCard({
    super.key,
    required this.bird,
    required this.onTap,
  });

  Color _tagColor(String tag) {
    switch (tag) {
      case 'Common Here':
        return AppTheme.systemBlue;
      case 'Look Out For':
        return AppTheme.systemOrange;
      case 'Rare Find':
        return AppTheme.systemPink;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final imageUrl = ImageService.instance.resolveImageUrl(bird.imageName) ??
        ImageService.instance.resolveImageUrl(bird.ebirdSpeciesCode) ??
        ImageService.instance.resolveImageUrl(bird.title);
    final tagColor = _tagColor(bird.date);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7),
                  child: imageUrl != null
                      ? Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(
                            Icons.flutter_dash,
                            size: 40,
                            color: Colors.grey,
                          ),
                        )
                      : const Icon(
                          Icons.flutter_dash,
                          size: 40,
                          color: Colors.grey,
                        ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              bird.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Icon(Icons.calendar_today, size: 11, color: tagColor),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    bird.date,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: tagColor,
                    ),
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
