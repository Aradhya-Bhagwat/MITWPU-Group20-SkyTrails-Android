import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/services/platform_actions_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/services/user_session.dart';
import '../../auth/services/user_sync_service.dart';
import 'edit_profile_screen.dart';
import 'migration_game_screen.dart';
import 'profile_settings_screen.dart';

/// Profile screen matching iOS `ProfileViewController.swift`.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _picker = ImagePicker();

  Future<void> _pickProfilePhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Profile Photo',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text('Choose source'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Camera'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Photo Library'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            ListTile(
              title: const Text('Cancel', textAlign: TextAlign.center),
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (picked == null || !mounted) return;

      final user = UserSession.instance.currentUser;
      if (user == null) return;

      final locallyUpdated = user.copyWith(profilePhoto: picked.path);
      await UserSession.instance.saveUser(locallyUpdated);

      try {
        final publicUrl = await UserSyncService.instance.uploadProfilePhoto(
          userId: user.userId,
          file: File(picked.path),
        );
        final remoteUpdated = locallyUpdated.copyWith(profilePhoto: publicUrl);
        await UserSession.instance.saveUser(remoteUpdated);
        await UserSyncService.instance.upsertUser(remoteUpdated);
      } catch (_) {}
    } catch (_) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Profile'),
          content: const Text('Selected image source is not available.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  void _openHiddenMigrationGame() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const MigrationGameScreen(),
      ),
    );
  }

  Future<void> _shareProfile() async {
    const message = '''🌟 Join me on SkyTrails! 🐦

SkyTrails helps you track and predict bird migrations, discover rare sightings, and explore the wonders of the avian world. 🌍✨

Check it out and join the community here:
https://skytrails.app/download

Let's explore birdwatching together! 🕊️🔭''';

    final shared = await PlatformActionsService.instance.shareText(
      message,
      subject: 'Join me on SkyTrails!',
    );
    if (!shared && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invite message copied to clipboard.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to log out of SkyTrails?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await UserSession.instance.logout();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  Widget _buildAvatar(String photo) {
    if (photo.startsWith('http://') || photo.startsWith('https://')) {
      return Image.network(
        photo,
        width: 120,
        height: 120,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Image.asset(
          'assets/images/default_profile.png',
          width: 120,
          height: 120,
          fit: BoxFit.cover,
        ),
      );
    }
    if (photo.contains('/') || photo.contains('\\')) {
      final file = File(photo);
      if (file.existsSync()) {
        return Image.file(
          file,
          width: 120,
          height: 120,
          fit: BoxFit.cover,
        );
      }
    }
    return Image.asset(
      'assets/images/default_profile.png',
      width: 120,
      height: 120,
      fit: BoxFit.cover,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rowBg = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);
    final secondaryText =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    final tertiaryText =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45);

    return ListenableBuilder(
      listenable: UserSession.instance,
      builder: (context, _) {
        final user = UserSession.instance.currentUser;
        if (user == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Profile')),
            body: const Center(child: Text('Not signed in')),
          );
        }

        return Scaffold(
          appBar: AppBar(title: const Text('Profile')),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: _pickProfilePhoto,
                          child: ClipOval(
                            child: _buildAvatar(user.profilePhoto),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          user.name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.tonalIcon(
                          onPressed: _openHiddenMigrationGame,
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                AppTheme.systemBlue.withValues(alpha: 0.12),
                            foregroundColor: AppTheme.systemBlue,
                            shape: const StadiumBorder(),
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                          ),
                          icon: const Icon(Icons.flutter_dash, size: 18),
                          label: Text(
                            user.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _ProfileActionRow(
                          title: 'Edit Profile',
                          icon: Icons.edit,
                          backgroundColor: rowBg,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const EditProfileScreen(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _ProfileActionRow(
                          title: 'Settings',
                          icon: Icons.settings,
                          backgroundColor: rowBg,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const ProfileSettingsScreen(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _ProfileActionRow(
                          title: 'Share Profile',
                          icon: Icons.ios_share,
                          backgroundColor: rowBg,
                          onTap: _shareProfile,
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                              shape: const StadiumBorder(),
                            ),
                            onPressed: _confirmLogout,
                            icon: const Icon(Icons.logout),
                            label: const Text(
                              'Logout',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12, top: 4),
                  child: Column(
                    children: [
                      Text(
                        'SkyTrails',
                        style: TextStyle(fontSize: 13, color: secondaryText),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Version 1.0',
                        style: TextStyle(fontSize: 11, color: tertiaryText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProfileActionRow extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color backgroundColor;
  final VoidCallback onTap;

  const _ProfileActionRow({
    required this.title,
    required this.icon,
    required this.backgroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.systemBlue, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(fontSize: 16),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: AppTheme.systemBlue,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
