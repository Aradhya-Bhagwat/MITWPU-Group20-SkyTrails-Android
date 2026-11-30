import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../models/identification_models.dart';
import '../services/color_family_matcher.dart';
import '../services/identification_image_service.dart';
import '../services/identification_manager.dart';
import '../widgets/id_flow_chrome.dart';
import 'id_result_screen.dart';

/// Step 5: Interactive Multi-Layer Bird Customizer & 21-Color Palette
/// matching iOS `GUIViewController.swift`.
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
  bool _isExpanded = true;

  List<FieldMarkVariantModel> _orderedVariants(
    FieldMarkModel? mark,
    List<FieldMarkVariantModel> raw,
  ) {
    if (mark == null || raw.isEmpty) return raw;
    final mgr = IdentificationManager.instance;
    final selected = mgr.selectedFieldMarks[mark.id];
    if (selected != null) {
      final idx = raw.indexWhere((v) => v.id == selected.id);
      if (idx > 0) {
        final copy = List<FieldMarkVariantModel>.from(raw);
        final item = copy.removeAt(idx);
        copy.insert(0, item);
        return copy;
      }
      return raw;
    }

    for (final preferred in const ['default', 'plain', 'solid']) {
      final idx = raw.indexWhere(
        (v) => v.name.trim().toLowerCase() == preferred,
      );
      if (idx > 0) {
        final copy = List<FieldMarkVariantModel>.from(raw);
        final item = copy.removeAt(idx);
        copy.insert(0, item);
        return copy;
      }
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    final mgr = IdentificationManager.instance;
    final shapeId = mgr.selectedShape?.birdShapeId ?? '';
    final areas = mgr.tempSelectedAreas;
    final safeIndex = areas.isEmpty ? 0 : _activeAreaIndex.clamp(0, areas.length - 1);
    final activeArea = areas.isNotEmpty ? areas[safeIndex] : '';

    final shapeMarks = mgr.fieldMarksForShape(shapeId);
    final activeMark = shapeMarks
        .where((m) => m.area.toLowerCase() == activeArea.toLowerCase())
        .firstOrNull;
    final rawVariants = activeMark != null
        ? mgr.variantsForFieldMark(activeMark.id)
        : const <FieldMarkVariantModel>[];
    final variants = _orderedVariants(activeMark, rawVariants);

    final selectedVariant =
        activeMark != null ? mgr.selectedFieldMarks[activeMark.id] : null;
    final selectedColor =
        activeMark != null ? mgr.selectedOverlayColors[activeMark.id] : null;

    final imgSvc = IdentificationImageService.instance;
    final baseUrl = imgSvc.baseCanvasUrl(shapeId);

    final catW = isTablet ? 154.0 : 124.0;
    final catH = isTablet ? 98.0 : 80.0;
    final sideTileSize = isTablet ? 94.0 : 76.0;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : Colors.white,
      body: Column(
        children: [
          IdFlowHeader(
            title: 'Choose field marks',
            onConfirm: mgr.selectedFieldMarks.isEmpty
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const IdResultScreen(),
                      ),
                    );
                  },
          ),
          const SizedBox(height: 10),

          // Horizontal Anatomy Category Tiles (Supabase id_bird_<area>)
          SizedBox(
            height: catH,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: areas.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, index) {
                final area = areas[index];
                final isSelected = index == safeIndex;
                return IdCategoryTile(
                  area: area,
                  iconUrl: imgSvc.categoryIconUrl(area),
                  selected: isSelected,
                  width: catW,
                  height: catH,
                  onTap: () => setState(() {
                    _activeAreaIndex = index;
                  }),
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          // Main Split Workspace: Left Variant Sidebar + Right Layered Bird Canvas
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left Vertical Variant Sidebar
                  SizedBox(
                    width: sideTileSize,
                    child: Column(
                      children: [
                        if (variants.isNotEmpty) ...[
                          // Selected / Primary Header Variant Tile with Color Dot
                          _VariantTile(
                            shapeId: shapeId,
                            area: activeArea,
                            variant: variants.first,
                            size: sideTileSize,
                            selected: selectedVariant == null ||
                                selectedVariant.id == variants.first.id,
                            dotColor: selectedColor,
                            showDot: true,
                            onTap: activeMark == null
                                ? null
                                : () {
                                    setState(() {
                                      mgr.selectVariant(
                                        variants.first,
                                        activeMark,
                                      );
                                    });
                                  },
                          ),
                          const SizedBox(height: 8),
                          // Expand / Collapse Chevron Card
                          if (variants.length > 1)
                            GestureDetector(
                              onTap: () =>
                                  setState(() => _isExpanded = !_isExpanded),
                              child: Container(
                                width: sideTileSize,
                                height: sideTileSize * 0.85,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1C1C1E)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.grey.shade700
                                        : Colors.grey.shade300,
                                  ),
                                  boxShadow: isDark
                                      ? null
                                      : [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.14),
                                            blurRadius: 6,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                ),
                                child: Icon(
                                  _isExpanded
                                      ? Icons.keyboard_arrow_up
                                      : Icons.keyboard_arrow_down,
                                  size: 32,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          const SizedBox(height: 8),
                          // Remaining Variants Vertical List
                          if (_isExpanded && variants.length > 1)
                            Expanded(
                              child: ListView.separated(
                                padding: const EdgeInsets.only(bottom: 12),
                                itemCount: variants.length - 1,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, idx) {
                                  final v = variants[idx + 1];
                                  final isChosen = selectedVariant?.id == v.id;
                                  return _VariantTile(
                                    shapeId: shapeId,
                                    area: activeArea,
                                    variant: v,
                                    size: sideTileSize,
                                    selected: isChosen,
                                    dotColor: isChosen ? selectedColor : null,
                                    showDot: false,
                                    onTap: activeMark == null
                                        ? null
                                        : () {
                                            setState(() {
                                              mgr.selectVariant(v, activeMark);
                                            });
                                          },
                                  );
                                },
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),

                  // 14-Layer Composited Bird Illustration Canvas
                  Expanded(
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
                                  child: Icon(
                                    Icons.flutter_dash,
                                    size: 84,
                                    color: Colors.grey,
                                  ),
                                ),
                              ),
                            for (final areaName in _layerOrder)
                              _buildCanvasPartLayer(
                                shapeId: shapeId,
                                areaName: areaName,
                                shapeMarks: shapeMarks,
                                mgr: mgr,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom 21-Color Swatch Strip + Clear Button (always visible)
          if (activeMark != null)
            SafeArea(
              top: false,
              child: Container(
                height: 62,
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: ColorFamilyMatcher.presetPalette.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 4),
                        itemBuilder: (_, index) {
                          final color = ColorFamilyMatcher.presetPalette[index];
                          final isChosen =
                              selectedColor?.toARGB32() == color.toARGB32();
                          return GestureDetector(
                            onTap: () {
                              setState(() {
                                if (mgr.selectedFieldMarks[activeMark.id] ==
                                        null &&
                                    variants.isNotEmpty) {
                                  mgr.selectVariant(variants.first, activeMark);
                                }
                                mgr.setOverlayColor(color, activeMark.id);
                              });
                            },
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  color: isChosen
                                      ? Theme.of(context).colorScheme.onSurface
                                      : Colors.grey.shade400,
                                  width: isChosen ? 2.5 : 1,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: selectedColor == null
                          ? null
                          : () {
                              setState(() {
                                mgr.setOverlayColor(null, activeMark.id);
                              });
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.systemBlue,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: const Text(
                        'Clear',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCanvasPartLayer({
    required String shapeId,
    required String areaName,
    required List<FieldMarkModel> shapeMarks,
    required IdentificationManager mgr,
  }) {
    final imgSvc = IdentificationImageService.instance;
    final mark = shapeMarks
        .where((m) => m.area.toLowerCase() == areaName.toLowerCase())
        .firstOrNull;
    final variant = mark != null ? mgr.selectedFieldMarks[mark.id] : null;
    final tint = mark != null ? mgr.selectedOverlayColors[mark.id] : null;

    final url = variant != null
        ? imgSvc.variantLayerUrl(
            shapeId: shapeId,
            area: areaName,
            variantName: variant.name,
          )
        : imgSvc.defaultLayerUrl(shapeId: shapeId, area: areaName);

    if (url == null) return const SizedBox.shrink();

    final imageWidget = Image.network(
      url,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );

    if (tint == null) return imageWidget;
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        tint.withValues(alpha: 0.55),
        BlendMode.srcATop,
      ),
      child: imageWidget,
    );
  }
}

class _VariantTile extends StatelessWidget {
  final String shapeId;
  final String area;
  final FieldMarkVariantModel variant;
  final double size;
  final bool selected;
  final Color? dotColor;
  final bool showDot;
  final VoidCallback? onTap;

  const _VariantTile({
    required this.shapeId,
    required this.area,
    required this.variant,
    required this.size,
    required this.selected,
    required this.dotColor,
    required this.showDot,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final imgSvc = IdentificationImageService.instance;
    final mapped = imgSvc.mapShapeId(shapeId);
    final isKite = mapped == 'accipitridae' || mapped.contains('kite');
    final baseThumbUrl = isKite ? null : imgSvc.thumbBaseUrl(shapeId);
    final overlayUrl = imgSvc.variantLayerUrl(
      shapeId: shapeId,
      area: area,
      variantName: variant.name,
    );

    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: variant.name,
        child: Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.systemBlue.withValues(alpha: isDark ? 0.24 : 0.10)
                : (isDark ? const Color(0xFF1C1C1E) : Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? AppTheme.systemBlue
                  : (isDark ? Colors.grey.shade700 : Colors.grey.shade400),
              width: selected ? 2.5 : 1.0,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (baseThumbUrl != null)
                Image.network(
                  baseThumbUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              if (overlayUrl != null)
                Image.network(
                  overlayUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Center(
                    child: Icon(Icons.flutter_dash, size: 22, color: Colors.grey),
                  ),
                ),
              if (showDot)
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: dotColor ?? Colors.grey.shade300,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: dotColor != null
                            ? Colors.white
                            : Colors.grey.shade500,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
