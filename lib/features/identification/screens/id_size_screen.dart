import 'package:material_ui/material_ui.dart';
import '../models/identification_models.dart';
import '../services/identification_manager.dart';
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
  }

  void _next() {
    final mgr = IdentificationManager.instance;
    mgr.selectedSizeCategory = _sizeIndex;
    mgr.runFilter();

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
          '0: Very Small (4–6 in)\n'
          '1: Small (6–9 in)\n'
          '2: Medium (9–16 in)\n'
          '3: Large (16–24 in)\n'
          '4: Very Large (24+ in)',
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
    final bracket = _brackets[_sizeIndex];
    final progress = IdentificationManager.instance
        .progressFor(IdentificationStep.size);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Estimate Size'),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: _showSizeGuide,
          ),
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: _next,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            LinearProgressIndicator(value: progress),
            const SizedBox(height: 24),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          Image.asset(bracket.smallAsset, height: 110, fit: BoxFit.contain),
                          const SizedBox(height: 8),
                          Text(
                            bracket.smallName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('↔', style: TextStyle(fontSize: 28)),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Image.asset(bracket.largeAsset, height: 110, fit: BoxFit.contain),
                          const SizedBox(height: 8),
                          Text(
                            bracket.largeName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 28),
            Text(
              bracket.label,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Slider(
              value: _sizeIndex.toDouble(),
              min: 0,
              max: 4,
              divisions: 4,
              onChanged: (v) {
                setState(() => _sizeIndex = v.round());
                IdentificationManager.instance.selectedSizeCategory = _sizeIndex;
              },
            ),
          ],
        ),
      ),
    );
  }
}
