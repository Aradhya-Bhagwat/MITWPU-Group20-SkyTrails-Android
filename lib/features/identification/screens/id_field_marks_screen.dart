import 'package:material_ui/material_ui.dart';
import '../models/identification_models.dart';
import '../services/identification_image_service.dart';
import '../services/identification_manager.dart';
import '../widgets/id_flow_chrome.dart';
import 'id_gui_screen.dart';

/// Step 4: Choose Markings (up to 5 areas) matching iOS `IdentificationFieldMarksViewController.swift`.
class IdFieldMarksScreen extends StatefulWidget {
  const IdFieldMarksScreen({super.key});

  @override
  State<IdFieldMarksScreen> createState() => _IdFieldMarksScreenState();
}

class _IdFieldMarksScreenState extends State<IdFieldMarksScreen> {
  static const int _maxAreas = 5;
  static const List<String> _layerOrder = [
    'Tail',
    'Leg',
    'Thigh',
    'Head',
    'Neck',
    'Back',
    'Underparts',
    'Nape',
    'Throat',
    'Crown',
    'Facemask',
    'Beak',
    'Eye',
    'Wings',
  ];

  final List<String> _selectedAreas = [];

  @override
  void initState() {
    super.initState();
    _selectedAreas.addAll(IdentificationManager.instance.tempSelectedAreas);
  }

  Future<void> _toggleArea(String area) async {
    if (_selectedAreas.contains(area)) {
      setState(() => _selectedAreas.remove(area));
      return;
    }

    if (_selectedAreas.length >= _maxAreas) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Limit Reached'),
          content: const Text('You can select at most 5 field marks.'),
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

    setState(() => _selectedAreas.add(area));
  }

  void _next() {
    final mgr = IdentificationManager.instance;
    mgr.tempSelectedAreas = List<String>.from(_selectedAreas);
    mgr.runFilter();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const IdGuiScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    final mgr = IdentificationManager.instance;
    final shapeId = mgr.selectedShape?.birdShapeId ?? '';
    final marks = mgr.fieldMarksForShape(shapeId);
    final progress = mgr.progressFor(IdentificationStep.fieldMarks);
    final baseUrl = IdentificationImageService.instance.baseCanvasUrl(shapeId);

    final tileW = isTablet ? 164.0 : 132.0;
    final tileH = isTablet ? 108.0 : 88.0;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : Colors.white,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IdFlowHeader(
            title: 'Choose Markings',
            progress: progress,
            onConfirm: _selectedAreas.isEmpty ? null : _next,
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: tileH,
            child: marks.isEmpty
                ? const Center(
                    child: Text(
                      'No field marks available for this shape.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: marks.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (_, index) {
                      final mark = marks[index];
                      final selected = _selectedAreas.contains(mark.area);
                      final iconUrl = IdentificationImageService.instance
                          .categoryIconUrl(mark.area);

                      return IdCategoryTile(
                        area: mark.area,
                        iconUrl: iconUrl,
                        selected: selected,
                        width: tileW,
                        height: tileH,
                        onTap: () => _toggleArea(mark.area),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1.0,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (baseUrl != null)
                        Image.network(
                          baseUrl,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(Icons.flutter_dash, size: 96, color: Colors.grey),
                          ),
                        ),
                      for (final catName in _layerOrder)
                        _buildLayerImage(shapeId, catName),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLayerImage(String shapeId, String area) {
    final isSelected = _selectedAreas.any(
      (a) => a.toLowerCase() == area.toLowerCase(),
    );
    final imgSvc = IdentificationImageService.instance;
    final url = isSelected
        ? imgSvc.fieldMarkHighlightUrl(shapeId: shapeId, area: area)
        : imgSvc.defaultLayerUrl(shapeId: shapeId, area: area);
    if (url == null) return const SizedBox.shrink();

    final fallbackDefault = isSelected
        ? imgSvc.defaultLayerUrl(shapeId: shapeId, area: area)
        : null;

    return Image.network(
      url,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) {
        if (fallbackDefault != null && fallbackDefault != url) {
          return Image.network(
            fallbackDefault,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}
