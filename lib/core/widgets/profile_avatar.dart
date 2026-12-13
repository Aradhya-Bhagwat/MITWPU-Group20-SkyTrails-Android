import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../../features/auth/services/user_session.dart';
import '../config/supabase_config.dart';

/// Renders a user profile avatar matching iOS `ProfileAvatarRenderer` &
/// `SupabaseConfig.authenticatedStorageRequest`.
class ProfileAvatar extends StatelessWidget {
  final String? photo;
  final double size;

  const ProfileAvatar({
    super.key,
    required this.photo,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    final value = photo?.trim() ?? '';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeBg =
        isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);

    if (value == 'apple.logo') {
      return Container(
        width: size,
        height: size,
        color: badgeBg,
        alignment: Alignment.center,
        child: Icon(
          Icons.apple,
          size: size * 0.52,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      );
    }

    if (value == 'Google') {
      return Container(
        width: size,
        height: size,
        color: badgeBg,
        padding: EdgeInsets.all(size * 0.22),
        child: Image.asset(
          'assets/images/google.png',
          fit: BoxFit.contain,
        ),
      );
    }

    if (value.startsWith('http://') || value.startsWith('https://')) {
      final normalizedUrl = SupabaseConfig.normalizeAuthenticatedStorageUrl(value);
      final headers = SupabaseConfig.authenticatedStorageHeaders(
        normalizedUrl,
        accessToken: UserSession.instance.currentAccessTokenSync,
      );
      return Image.network(
        normalizedUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        headers: headers,
        errorBuilder: (_, _, _) => Image.asset(
          'assets/images/default_profile.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }

    if (value.contains('/') || value.contains('\\')) {
      final path = value.startsWith('file://')
          ? value.substring('file://'.length)
          : value;
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          width: size,
          height: size,
          fit: BoxFit.cover,
        );
      }
    }

    return Image.asset(
      'assets/images/default_profile.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
    );
  }
}
