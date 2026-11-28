import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../../watchlist/models/watchlist_models.dart';
import '../models/identification_models.dart';
import '../services/identification_image_service.dart';
import '../services/identification_manager.dart';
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

  void _selectAndAdvance(BirdShapeModel shape) {
    setState(() => _selectedShapeId = shape.birdShapeId);
    final mgr = IdentificationManager.instance;
    mgr.selectShape(shape);

    final hasMarks = mgr.flowSteps.contains(IdentificationStep.fieldMarks);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => hasMarks
            ? const IdFieldMarksScreen()
            : const IdResultScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mgr = IdentificationManager.instance;
    final shapes = mgr.availableShapesForSelectedSize();
    final progress = mgr.progressFor(IdentificationStep.shape);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Shape'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            LinearProgressIndicator(value: progress),
            const SizedBox(height: 16),
            Expanded(
              child: GridView.builder(
                itemCount: shapes.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount:
                      MediaQuery.of(context).size.width > 600 ? 3 : 2,
                  crossAxisSpacing: 12,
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
                    child: Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: selected
                              ? AppTheme.systemBlue
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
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
                            const SizedBox(height: 8),
                            Text(
                              shape.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
