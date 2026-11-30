import 'dart:io';
import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../../features/auth/services/user_session.dart';
import '../services/location_service.dart';
import 'location_picker_sheet.dart';

/// Location pill + circular profile avatar matching iOS `ProfileLocationHeaderView.swift`
/// with frosted liquid-glass styling.
class ProfileLocationHeader extends StatelessWidget {
  final VoidCallback onProfileTap;

  const ProfileLocationHeader({
    super.key,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassFill = isDark
        ? const Color(0xFF1E1E22).withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.78);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.90);
    final shadow = BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.10),
      blurRadius: 14,
      offset: const Offset(0, 4),
    );

    return ListenableBuilder(
      listenable: Listenable.merge([
        LocationService.instance,
        UserSession.instance,
      ]),
      builder: (context, _) {
        final locationName = LocationService.instance.locationName;
        final user = UserSession.instance.currentUser;
        final photo = user?.profilePhoto;

        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [shadow],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                height: 44,
                padding: const EdgeInsets.only(left: 12, right: 4),
                decoration: BoxDecoration(
                  color: glassFill,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: borderColor, width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () {
                        showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => const LocationPickerSheet(),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.near_me_rounded,
                              size: 15,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.75),
                            ),
                            const SizedBox(width: 5),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 130),
                              child: Text(
                                locationName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.88),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: onProfileTap,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.12),
                          ),
                        ),
                        child: ClipOval(
                          child: _buildAvatarImage(photo),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAvatarImage(String? photo) {
    if (photo != null && photo.startsWith('http')) {
      return Image.network(
        photo,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Image.asset(
          'assets/images/default_profile.png',
          fit: BoxFit.cover,
        ),
      );
    }
    if (photo != null && (photo.contains('/') || photo.contains('\\'))) {
      final file = File(photo);
      if (file.existsSync()) {
        return Image.file(file, fit: BoxFit.cover);
      }
    }
    return Image.asset(
      'assets/images/default_profile.png',
      fit: BoxFit.cover,
    );
  }
}
