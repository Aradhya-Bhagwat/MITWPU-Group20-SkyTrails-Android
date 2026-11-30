import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../models/identification_models.dart';
import '../services/identification_manager.dart';
import '../widgets/id_flow_chrome.dart';
import 'id_field_marks_screen.dart';
import 'id_result_screen.dart';
import 'id_shape_screen.dart';

/// Step 2: Estimate Size matching iOS `IdentificationSizeViewController.swift`.
class IdSizeScreen extends StatefulWidget {
  const IdSizeScreen({super.key});

  @override
  State<IdSizeScreen> createState() => _IdSizeScreenState();
}

class _IdSizeScreenState extends State<IdSizeScreen> {
  static const List<({
    String label,
    String smallName,
    String smallAsset,
    String largeName,
    String largeAsset,
  })> _brackets = [
    (
      label: 'Flowerpecker–Sparrow sized',
      smallName: 'Flowerpecker',
      smallAsset: 'assets/images/id_size_0_small_flowerpecker.png',
      largeName: 'House Sparrow',
      largeAsset: 'assets/images/id_size_0_large_house_sparrow.png',
    ),
    (
      label: 'Munia–Bulbul sized',
      smallName: 'Munia',
      smallAsset: 'assets/images/id_size_1_small_munia.png',
      largeName: 'Bulbul',
      largeAsset: 'assets/images/id_size_1_large_bulbul.png',
    ),
    (
      label: 'Myna–Peahen sized',
      smallName: 'Myna',
      smallAsset: 'assets/images/id_size_2_small_myna.png',
      largeName: 'Peahen',
      largeAsset: 'assets/images/id_size_2_large_peahen.png',
    ),
    (
      label: 'House Crow–Pond Heron sized',
      smallName: 'House Crow',
      smallAsset: 'assets/images/id_size_3_small_house_crow.png',
      largeName: 'Pond Heron',
      largeAsset: 'assets/images/id_size_3_large_pond_heron.png',
    ),
    (
      label: 'Cattle Egret–Sarus Crane sized',
      smallName: 'Cattle Egret',
      smallAsset: 'assets/images/id_size_4_small_cattle_egret.png',
      largeName: 'Sarus Crane',
      largeAsset: 'assets/images/id_size_4_large_sarus_crane.png',
    ),
  ];

  late int _sizeIndex;

  @override
  void initState() {
    super.initState();
    _sizeIndex = (IdentificationManager.instance.selectedSizeCategory ?? 0)
        .clamp(0, 4);
    IdentificationManager.instance.updateSize(_sizeIndex);
  }

  void _next() {
    final mgr = IdentificationManager.instance;
    mgr.updateSize(_sizeIndex);

    final idx = mgr.flowSteps.indexOf(IdentificationStep.size);
    final nextStep = (idx >= 0 && idx + 1 < mgr.flowSteps.length)
        ? mgr.flowSteps[idx + 1]
        : IdentificationStep.result;

    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => _screenFor(nextStep)),
    );
  }

  Widget _screenFor(IdentificationStep step) {
    switch (step) {
      case IdentificationStep.shape:
        return const IdShapeScreen();
      case IdentificationStep.fieldMarks:
        return const IdFieldMarksScreen();
      default:
        return const IdResultScreen();
    }
  }

  void _showSizeGuide() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bird Size Guide'),
        content: const Text(
          'Compare the bird you saw to these common birds:\n\n'
          '• Flowerpecker–Sparrow: Less than 6 inches\n'
          '• Munia–Bulbul: 6–14 inches\n'
          '• Myna–Peahen: 14–25 inches\n'
          '• House Crow–Pond Heron: 25–59 inches\n'
          '• Cattle Egret–Sarus Crane: 59 inches and over\n\n'
          'Use the slider to select the size category.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? Colors.black : Colors.white;
    final bracket = _brackets[_sizeIndex];
    final progress =
        IdentificationManager.instance.progressFor(IdentificationStep.size);
    final subLabelColor =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          IdFlowHeader(
            title: 'Estimate Size',
            progress: progress,
            onInfo: _showSizeGuide,
            onConfirm: _next,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Spacer(flex: 3),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              bracket.smallAsset,
                              height: 112,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              bracket.smallName,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: subLabelColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 36, left: 8, right: 8),
                        child: Icon(
                          Icons.swap_horiz_rounded,
                          size: 26,
                          color: subLabelColor,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              bracket.largeAsset,
                              height: 120,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              bracket.largeName,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: subLabelColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: AppTheme.systemBlue,
                      inactiveTrackColor: Colors.grey.withValues(alpha: 0.25),
                      thumbColor: AppTheme.systemBlue,
                      overlayColor: AppTheme.systemBlue.withValues(alpha: 0.14),
                      trackHeight: 4,
                    ),
                    child: Slider(
                      value: _sizeIndex.toDouble(),
                      min: 0,
                      max: 4,
                      divisions: 4,
                      onChanged: (v) {
                        setState(() => _sizeIndex = v.round());
                        IdentificationManager.instance.updateSize(_sizeIndex);
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    bracket.label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(flex: 3),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
