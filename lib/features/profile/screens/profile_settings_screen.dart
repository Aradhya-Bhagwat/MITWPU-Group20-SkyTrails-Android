import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/services/platform_actions_service.dart';
import '../../../core/services/theme_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/in_app_browser_screen.dart';
import '../../auth/services/user_session.dart';
import '../../identification/services/identification_manager.dart';
import '../../watchlist/services/watchlist_repository.dart';

/// Settings screen matching iOS `ProfileSettingsViewController.swift`.
class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  static const String _privacyUrl =
      'https://skytrails-chi.vercel.app/privacy';
  static const String _termsUrl =
      'https://skytrails-chi.vercel.app/terms';
  static const String _supportUrl =
      'https://skytrails-chi.vercel.app/support';
  static const String _contactUrl =
      'https://skytrails-chi.vercel.app/contact';

  void _openWebPage(String url, String title) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InAppBrowserScreen(
          url: url,
          title: title,
        ),
      ),
    );
  }

  String _selectedColorMode = ThemeService.instance.colorMode;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _loadStored();
  }

  Future<void> _loadStored() async {
    if (mounted) {
      setState(() {
        _selectedColorMode = ThemeService.instance.colorMode;
      });
    }
  }

  Future<void> _pickSingleChoice({
    required String title,
    required List<String> options,
    required String currentValue,
    required ValueChanged<String> onSelected,
  }) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            ...options.map(
              (opt) => ListTile(
                title: Text(opt),
                trailing: opt == currentValue
                    ? const Icon(Icons.check, color: AppTheme.systemBlue)
                    : null,
                onTap: () => Navigator.of(ctx).pop(opt),
              ),
            ),
            ListTile(
              title: const Text('Cancel', textAlign: TextAlign.center),
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) {
      onSelected(chosen);
    }
  }

  Future<void> _confirmDestructive({
    required String title,
    required String message,
    required String actionTitle,
    required Future<void> Function() onConfirm,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(actionTitle),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onConfirm();
    }
  }

  Future<void> _showMessage(String title, String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _managePermissions() async {
    final opened = await PlatformActionsService.instance.openAppSettings();
    if (!opened) {
      await _showMessage(
        'Manage Permissions',
        'Open your device Settings app to manage Location, Camera, and Photo permissions for SkyTrails.',
      );
    }
  }

  Future<void> _clearAllWatchlists() async {
    setState(() => _isBusy = true);
    try {
      final count = await WatchlistRepository.instance.clearAllPersonalWatchlists();
      if (count == 0) {
        await _showMessage('Nothing to Clear', 'No personal watchlists were found.');
      } else {
        await _showMessage(
          'Watchlists Cleared',
          'All observed and to-observe items were removed from your personal watchlists.',
        );
      }
    } catch (_) {
      await _showMessage('Unable to Clear Watchlists', 'Please try again.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteAllWatchlists() async {
    setState(() => _isBusy = true);
    try {
      final count = await WatchlistRepository.instance.deleteAllCustomWatchlists();
      if (count == 0) {
        await _showMessage('Nothing to Delete', 'No custom watchlists were found.');
      } else {
        await _showMessage(
          'Watchlists Deleted',
          'Your custom watchlists were deleted.',
        );
      }
    } catch (_) {
      await _showMessage('Unable to Delete Watchlists', 'Please try again.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteIdentificationHistory() async {
    setState(() => _isBusy = true);
    try {
      await IdentificationManager.instance.deleteAllHistory();
      await _showMessage(
        'History Deleted',
        'Your identification history has been deleted.',
      );
    } catch (_) {
      await _showMessage('Unable to Delete History', 'Please try again.');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteAccount() async {
    final userId = UserSession.instance.currentUser?.userId;
    final accessToken = await UserSession.instance.getAccessToken();
    if (userId == null || accessToken == null || accessToken.isEmpty) {
      await _showMessage(
        'Session Required',
        'Please sign in again before deleting your account.',
      );
      return;
    }

    setState(() => _isBusy = true);
    try {
      await _invokeDeleteAccountEdgeFunction(accessToken);
      try {
        await IdentificationManager.instance.deleteAllHistory();
      } catch (_) {}
      try {
        await WatchlistRepository.instance.clearAllPersonalWatchlists();
      } catch (_) {}

      await UserSession.instance.completeLocalDeletionCleanup();
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      await _showMessage(
        'Account Deletion Failed',
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _invokeDeleteAccountEdgeFunction(String accessToken) async {
    final uri = Uri.parse('${SupabaseConfig.projectUrl}/functions/v1/delete-account');
    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'apikey': SupabaseConfig.anonKey,
            'Authorization': 'Bearer $accessToken',
          },
          body: '{}',
        )
        .timeout(const Duration(seconds: 30));

    Map<String, dynamic> json = {};
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {}

    final successFlag = json['success'] == true;
    if (response.statusCode < 200 ||
        response.statusCode > 299 ||
        !successFlag) {
      final serverMsg = (json['error'] as String?) ??
          (json['message'] as String?) ??
          'Server returned status ${response.statusCode}. Please try again.';
      throw Exception(serverMsg);
    }
  }

  Future<void> _saveSettings() async {
    await ThemeService.instance.setColorMode(_selectedColorMode);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rowBg = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                    children: [
                      _SelectionRow(
                        title: 'Color Mode',
                        value: _selectedColorMode,
                        backgroundColor: rowBg,
                        onTap: () => _pickSingleChoice(
                          title: 'Color Mode',
                          options: ThemeService.colorModeOptions,
                          currentValue: _selectedColorMode,
                          onSelected: (v) => setState(() => _selectedColorMode = v),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _ActionRow(
                        title: 'Manage Permissions',
                        icon: Icons.admin_panel_settings_outlined,
                        backgroundColor: rowBg,
                        onTap: _managePermissions,
                      ),
                      const SizedBox(height: 10),
                      _ActionRow(
                        title: 'Privacy Policy',
                        icon: Icons.pan_tool_outlined,
                        backgroundColor: rowBg,
                        onTap: () => _openWebPage(_privacyUrl, 'Privacy Policy'),
                      ),
                      const SizedBox(height: 10),
                      _ActionRow(
                        title: 'Terms & Conditions',
                        icon: Icons.description_outlined,
                        backgroundColor: rowBg,
                        onTap: () => _openWebPage(_termsUrl, 'Terms of Service'),
                      ),
                      const SizedBox(height: 10),
                      _ActionRow(
                        title: 'Help & Support',
                        icon: Icons.help_outline,
                        backgroundColor: rowBg,
                        onTap: () => _openWebPage(_supportUrl, 'Support'),
                      ),
                      const SizedBox(height: 10),
                      _ActionRow(
                        title: 'Contact Us',
                        icon: Icons.mail_outline,
                        backgroundColor: rowBg,
                        onTap: () => _openWebPage(_contactUrl, 'Contact'),
                      ),
                      const SizedBox(height: 10),
                      _ResetRow(
                        title: 'Clear All Watchlists',
                        backgroundColor: rowBg,
                        onTap: () => _confirmDestructive(
                          title: 'Clear All Watchlists',
                          message:
                              'This is a destructive operation. All observed and to-observe entries will be permanently removed from your watchlists, though the watchlists themselves will stay. This action cannot be undone. Do you wish to clear them?',
                          actionTitle: 'Clear Entries',
                          onConfirm: _clearAllWatchlists,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _ResetRow(
                        title: 'Delete All Watchlists',
                        backgroundColor: rowBg,
                        onTap: () => _confirmDestructive(
                          title: 'Delete All Watchlists',
                          message:
                              'This is a destructive operation. All of your custom watchlists and their entries will be permanently deleted. This action cannot be undone. Do you wish to delete them?',
                          actionTitle: 'Delete Watchlists',
                          onConfirm: _deleteAllWatchlists,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _ResetRow(
                        title: 'Delete Identification History',
                        backgroundColor: rowBg,
                        onTap: () => _confirmDestructive(
                          title: 'Delete Identification History',
                          message:
                              'This is a destructive operation. Your full identification history will be permanently deleted. This action cannot be undone. Do you wish to delete it?',
                          actionTitle: 'Delete History',
                          onConfirm: _deleteIdentificationHistory,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _ResetRow(
                        title: 'Delete Account',
                        backgroundColor: rowBg,
                        onTap: () => _confirmDestructive(
                          title: 'Delete Account',
                          message:
                              'This is a destructive operation. Your account and all associated data will be permanently deleted. This action cannot be undone. Do you wish to delete your account?',
                          actionTitle: 'Delete Account',
                          onConfirm: _deleteAccount,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.systemBlue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _isBusy ? null : _saveSettings,
                      child: const Text(
                        'Save',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_isBusy)
              Container(
                color: Colors.black.withValues(alpha: 0.25),
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}

class _SelectionRow extends StatelessWidget {
  final String title;
  final String value;
  final Color backgroundColor;
  final VoidCallback onTap;

  const _SelectionRow({
    required this.title,
    required this.value,
    required this.backgroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Text(title, style: const TextStyle(fontSize: 16)),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                color: AppTheme.systemBlue,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.unfold_more,
              size: 18,
              color: AppTheme.systemBlue,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color backgroundColor;
  final VoidCallback onTap;

  const _ActionRow({
    required this.title,
    required this.icon,
    required this.backgroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppTheme.systemBlue),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 16))),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppTheme.systemBlue,
            ),
          ],
        ),
      ),
    );
  }
}

class _ResetRow extends StatelessWidget {
  final String title;
  final Color backgroundColor;
  final VoidCallback onTap;

  const _ResetRow({
    required this.title,
    required this.backgroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.red,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: Colors.red,
            ),
          ],
        ),
      ),
    );
  }
}
