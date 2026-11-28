import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../models/identification_models.dart';
import '../services/color_family_matcher.dart';
import '../services/identification_image_service.dart';
import '../services/identification_manager.dart';
import 'id_result_screen.dart';

/// Step 5: Field Mark Variant & 21-Color Customizer matching iOS `GUIViewController.swift`.
class IdGuiScreen extends StatefulWidget {
  const IdGuiScreen({super.key});

  @override
  State<IdGuiScreen> createState() => _IdGuiScreenState();
}

class _IdGuiScreenState extends State<IdGuiScreen> {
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

  int _activeAreaIndex = 0;

  @override
  Widget build(BuildContext context) {
    final mgr = IdentificationManager.instance;
    final shapeId = mgr.selectedShape?.birdShapeId ?? '';
    final areas = mgr.tempSelectedAreas;
    final activeArea = areas.isNotEmpty ? areas[_activeAreaIndex] : '';
    final activeMark = mgr
        .fieldMarksForShape(shapeId)
        .where((m) => m.area == activeArea)
        .firstOrNull;
    final variants = activeMark != null
        ? mgr.variantsForFieldMark(activeMark.id)
        : const <FieldMarkVariantModel>[];

    final selectedVariant = activeMark != null
        ? mgr.selectedFieldMarks[activeMark.id]
        : null;
    final selectedColor = activeMark != null
        ? mgr.selectedOverlayColors[activeMark.id]
        : null;

    final baseUrl = IdentificationImageService.instance.baseCanvasUrl(shapeId);
    final hideColors = activeArea.toLowerCase() == 'eye';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose field marks'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: mgr.selectedFieldMarks.isEmpty
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const IdResultScreen(),
                      ),
                    );
                  },
          ),
        ],
      ),
      body: Column(
        children: [
          // Chosen Areas Strip
          SizedBox(
            height: 54,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: areas.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final selected = index == _activeAreaIndex;
                return ChoiceChip(
                  label: Text(areas[index]),
                  selected: selected,
                  onSelected: (_) => setState(() => _activeAreaIndex = index),
                );
              },
            ),
          ),

          // 14-Layer Bird Canvas
          Expanded(
            flex: 45,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.all(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (baseUrl != null)
                    Image.network(
                      baseUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(Icons.flutter_dash, size: 80, color: Colors.grey),
                      ),
                    ),
                  ..._layerOrder.map((areaName) {
                    final mark = mgr
                        .fieldMarksForShape(shapeId)
                        .where((m) => m.area.toLowerCase() == areaName.toLowerCase())
                        .firstOrNull;
                    if (mark == null) return const SizedBox.shrink();
                    final variant = mgr.selectedFieldMarks[mark.id];
                    if (variant == null) return const SizedBox.shrink();
                    final url = IdentificationImageService.instance.variantLayerUrl(
                      shapeId: shapeId,
                      area: areaName,
                      variantName: variant.name,
                    );
                    if (url == null) return const SizedBox.shrink();
                    final tint = mgr.selectedOverlayColors[mark.id];
                    final img = Image.network(
                      url,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    );
                    if (tint == null) return img;
                    return ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        tint.withValues(alpha: 0.5),
                        BlendMode.srcATop,
                      ),
                      child: img,
                    );
                  }),
                ],
              ),
            ),
          ),

          // Variants Selector
          Expanded(
            flex: 35,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              itemCount: variants.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, index) {
                final variant = variants[index];
                final isSelected = selectedVariant?.id == variant.id;
                return ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isSelected
                          ? AppTheme.systemBlue
                          : Colors.grey.withValues(alpha: 0.2),
                    ),
                  ),
                  title: Text(variant.name),
                  trailing: Icon(
                    isSelected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: isSelected ? AppTheme.systemBlue : Colors.grey,
                  ),
                  onTap: activeMark == null
                      ? null
                      : () {
                          setState(() {
                            mgr.toggleVariant(variant, activeMark);
                          });
                        },
                );
              },
            ),
          ),

          // 21-Color Palette Strip
          if (!hideColors && activeMark != null)
            Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: ColorFamilyMatcher.presetPalette.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, index) {
                        final color = ColorFamilyMatcher.presetPalette[index];
                        final isChosen =
                            selectedColor?.toARGB32() == color.toARGB32();
                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              mgr.setOverlayColor(color, activeMark.id);
                            });
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isChosen
                                    ? AppTheme.systemBlue
                                    : Colors.grey.shade400,
                                width: isChosen ? 3 : 1,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        mgr.setOverlayColor(null, activeMark.id);
                      });
                    },
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
