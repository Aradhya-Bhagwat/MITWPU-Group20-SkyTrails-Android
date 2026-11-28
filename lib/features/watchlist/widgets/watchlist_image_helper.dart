import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../../../core/services/image_service.dart';

/// Resolves local file paths, remote URLs, or `ImageService` keys for Watchlist thumbnails.
class WatchlistBirdImage extends StatelessWidget {
  final String? imagePathOrKey;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  const WatchlistBirdImage({
    super.key,
    required this.imagePathOrKey,
    this.width,
    this.height,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);

    Widget child;
    final raw = imagePathOrKey;
    if (raw == null || raw.isEmpty) {
      child = Icon(Icons.flutter_dash, color: Colors.grey.shade500, size: 32);
    } else if (raw.startsWith('http://') || raw.startsWith('https://')) {
      child = Image.network(
        raw,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            Icon(Icons.flutter_dash, color: Colors.grey.shade500, size: 32),
      );
    } else if (raw.contains('/') || raw.contains('\\')) {
      final file = File(raw);
      child = file.existsSync()
          ? Image.file(file, fit: BoxFit.cover)
          : Icon(Icons.flutter_dash, color: Colors.grey.shade500, size: 32);
    } else {
      final resolved = ImageService.instance.resolveImageUrl(raw);
      if (resolved != null) {
        child = Image.network(
          resolved,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              Icon(Icons.flutter_dash, color: Colors.grey.shade500, size: 32),
        );
      } else {
        child = Icon(Icons.flutter_dash, color: Colors.grey.shade500, size: 32);
      }
    }

    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(12),
      child: Container(
        width: width,
        height: height,
        color: bg,
        child: child,
      ),
    );
  }
}
