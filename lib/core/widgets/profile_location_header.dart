import 'package:material_ui/material_ui.dart';
import '../../features/auth/services/user_session.dart';
import '../services/location_service.dart';
import 'location_picker_sheet.dart';

/// Location pill + circular profile avatar matching iOS `ProfileLocationHeaderView.swift`.
class ProfileLocationHeader extends StatelessWidget {
  final VoidCallback onProfileTap;

  const ProfileLocationHeader({
    super.key,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = Theme.of(context).scaffoldBackgroundColor;
    final borderColor = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.14);

    return ListenableBuilder(
      listenable: Listenable.merge([
        LocationService.instance,
        UserSession.instance,
      ]),
      builder: (context, _) {
        final locationName = LocationService.instance.locationName;
        final user = UserSession.instance.currentUser;
        final photo = user?.profilePhoto;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (_) => const LocationPickerSheet(),
                );
              },
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.location_on,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
                    ),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 130),
                      child: Text(
                        locationName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: onProfileTap,
              child: Container(
                width: 40,
                height: 40,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: bgColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor),
                ),
                child: ClipOval(
                  child: (photo != null && photo.startsWith('http'))
                      ? Image.network(
                          photo,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Image.asset(
                            'assets/images/default_profile.png',
                            fit: BoxFit.cover,
                          ),
                        )
                      : Image.asset(
                          'assets/images/default_profile.png',
                          fit: BoxFit.cover,
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
