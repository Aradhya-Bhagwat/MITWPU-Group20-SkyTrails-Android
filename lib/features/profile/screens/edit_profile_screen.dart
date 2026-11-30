import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/services/user_session.dart';
import '../../auth/services/user_sync_service.dart';

/// Edit Profile screen matching iOS `EditProfileViewController.swift`.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const List<String> _genderOptions = [
    'Male',
    'Female',
    'Prefer not to say',
  ];

  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  String _selectedGender = 'Prefer not to say';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  void _loadCurrentUser() {
    final user = UserSession.instance.currentUser;
    if (user == null) return;
    final parts = user.name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) {
      _firstNameController.text = '';
      _lastNameController.text = '';
    } else if (parts.length == 1) {
      _firstNameController.text = parts[0];
      _lastNameController.text = '';
    } else {
      _firstNameController.text = parts.first;
      _lastNameController.text = parts.skip(1).join(' ');
    }
    _selectedGender = user.gender.isEmpty || user.gender == 'Not Specified'
        ? 'Prefer not to say'
        : user.gender;
  }

  Future<void> _pickGender() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Gender', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            ..._genderOptions.map(
              (opt) => ListTile(
                title: Text(opt),
                trailing: opt == _selectedGender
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
    if (picked != null && mounted) {
      setState(() => _selectedGender = picked);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final user = UserSession.instance.currentUser;
    if (user == null) return;

    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    if (firstName.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Edit Profile'),
          content: const Text('First name is required.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    final fullName = [firstName, lastName].where((s) => s.isNotEmpty).join(' ');
    final updated = user.copyWith(name: fullName, gender: _selectedGender);
    await UserSession.instance.saveUser(updated);
    try {
      await UserSyncService.instance.upsertUser(updated);
    } catch (_) {}

    if (mounted) {
      setState(() => _isSaving = false);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rowBg = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F7);
    final captionColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                children: [
                  _FieldCard(
                    label: 'First Name',
                    backgroundColor: rowBg,
                    captionColor: captionColor,
                    child: TextField(
                      controller: _firstNameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _FieldCard(
                    label: 'Last Name',
                    backgroundColor: rowBg,
                    captionColor: captionColor,
                    child: TextField(
                      controller: _lastNameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _pickGender,
                    child: _FieldCard(
                      label: 'Gender',
                      backgroundColor: rowBg,
                      captionColor: captionColor,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _selectedGender,
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                          Icon(
                            Icons.unfold_more,
                            size: 18,
                            color: captionColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.systemBlue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Save Changes',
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
      ),
    );
  }
}

class _FieldCard extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color captionColor;
  final Widget child;

  const _FieldCard({
    required this.label,
    required this.backgroundColor,
    required this.captionColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: captionColor),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}
