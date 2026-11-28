import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import 'login_view.dart';
import 'signup_view.dart';

/// Auth container screen matching iOS `StartViewController` (`Onboard.storyboard`).
class StartScreen extends StatefulWidget {
  final int initialSegment;
  final bool showCloseButton;

  const StartScreen({
    super.key,
    this.initialSegment = 0,
    this.showCloseButton = true,
  });

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  late int _selectedSegment;

  @override
  void initState() {
    super.initState();
    _selectedSegment = widget.initialSegment;
  }

  void _handleAuthenticated() {
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 10),
                      Center(
                        child: Image.asset(
                          'assets/images/brand_logo.png',
                          width: 100,
                          height: 100,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'S K Y T R A I L S',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.systemBlue,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment<int>(value: 0, label: Text('Login')),
                          ButtonSegment<int>(value: 1, label: Text('Signup')),
                        ],
                        selected: {_selectedSegment},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          if (selection.isNotEmpty) {
                            setState(() => _selectedSegment = selection.first);
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      if (_selectedSegment == 0)
                        LoginView(onAuthenticated: _handleAuthenticated)
                      else
                        SignupView(onAuthenticated: _handleAuthenticated),
                    ],
                  ),
                ),
              ),
            ),
            if (widget.showCloseButton)
              Positioned(
                top: 10,
                right: 10,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: Icon(
                    Icons.cancel,
                    size: 30,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
