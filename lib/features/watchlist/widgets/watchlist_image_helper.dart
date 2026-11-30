import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../../../core/widgets/bird_network_image.dart';

/// Resolves local file paths, remote URLs, or Supabase `bird` bucket keys for Watchlist thumbnails.
class WatchlistBirdImage extends StatelessWidget {
  final String? imagePathOrKey;
  final List<String?> fallbackKeys;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  const WatchlistBirdImage({
    super.key,
    required this.imagePathOrKey,
    this.fallbackKeys = const [],
    this.width,
    this.height,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);
    final fallback = Center(
      child: Icon(Icons.flutter_dash, color: Colors.grey.shade500, size: 32),
    );

    Widget child;
    final raw = imagePathOrKey;
    if (raw != null &&
        raw.isNotEmpty &&
        !raw.startsWith('http://') &&
        !raw.startsWith('https://') &&
        (raw.contains('/') || raw.contains('\\'))) {
      final file = File(raw);
      if (file.existsSync()) {
        child = Image.file(
          file,
          width: width,
          height: height,
          fit: BoxFit.cover,
        );
      } else {
        child = BirdNetworkImage(
          imageKeys: fallbackKeys,
          width: width,
          height: height,
          fallback: fallback,
        );
      }
    } else {
      child = BirdNetworkImage(
        imageKeys: [raw, ...fallbackKeys],
        width: width,
        height: height,
        fallback: fallback,
      );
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
