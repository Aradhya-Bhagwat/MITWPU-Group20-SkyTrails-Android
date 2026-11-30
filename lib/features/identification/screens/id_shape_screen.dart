import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../watchlist/models/watchlist_models.dart';
import '../models/identification_models.dart';
import '../services/identification_image_service.dart';
import '../services/identification_manager.dart';
import '../widgets/id_flow_chrome.dart';
import 'id_field_marks_screen.dart';
import 'id_result_screen.dart';

/// Step 3: Select Shape matching iOS `IdentificationShapeViewController.swift`.
class IdShapeScreen extends StatefulWidget {
  const IdShapeScreen({super.key});

  @override
  State<IdShapeScreen> createState() => _IdShapeScreenState();
}

class _IdShapeScreenState extends State<IdShapeScreen> {
  String? _selectedShapeId;

  @override
  void initState() {
    super.initState();
    _selectedShapeId = IdentificationManager.instance.selectedShape?.birdShapeId;
  }

  void _advance() {
    final mgr = IdentificationManager.instance;
    final hasMarks = mgr.flowSteps.contains(IdentificationStep.fieldMarks);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => hasMarks
            ? const IdFieldMarksScreen()
            : const IdResultScreen(),
      ),
    );
  }

  void _selectAndAdvance(BirdShapeModel shape) {
    setState(() => _selectedShapeId = shape.birdShapeId);
    IdentificationManager.instance.selectShape(shape);
    _advance();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mgr = IdentificationManager.instance;
    final shapes = mgr.availableShapesForSelectedSize();
    final progress = mgr.progressFor(IdentificationStep.shape);

    return Scaffold(
      backgroundColor: isDark ? Colors.black : Colors.white,
      body: Column(
        children: [
          IdFlowHeader(
            title: 'Select Shape',
            progress: progress,
            onConfirm: _selectedShapeId != null ? _advance : null,
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              itemCount: shapes.length,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 195,
                crossAxisSpacing: 10,
                mainAxisSpacing: 12,
                childAspectRatio: 1.0,
              ),
              itemBuilder: (_, index) {
                final shape = shapes[index];
                final selected = shape.birdShapeId == _selectedShapeId;
                final iconUrl = IdentificationImageService.instance
                    .shapeIconUrl(shape.icon ?? shape.birdShapeId);

                return GestureDetector(
                  onTap: () => _selectAndAdvance(shape),
                  child: Container(
                    decoration: BoxDecoration(
                      color: selected
                          ? AppTheme.systemBlue.withValues(alpha: isDark ? 0.24 : 0.10)
                          : (isDark ? const Color(0xFF1C1C1E) : Colors.white),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected
                            ? AppTheme.systemBlue
                            : (isDark ? Colors.grey.shade700 : Colors.grey.shade400),
                        width: selected ? 3 : 1,
                      ),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                    ),
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: iconUrl != null
                              ? Image.network(
                                  iconUrl,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.flutter_dash,
                                    size: 44,
                                    color: AppTheme.systemTeal,
                                  ),
                                )
                              : const Icon(
                                  Icons.flutter_dash,
                                  size: 44,
                                  color: AppTheme.systemTeal,
                                ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          shape.name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
