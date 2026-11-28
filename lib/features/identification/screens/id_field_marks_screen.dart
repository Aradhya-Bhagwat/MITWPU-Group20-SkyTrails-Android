import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';
import '../models/identification_models.dart';
import '../services/identification_image_service.dart';
import '../services/identification_manager.dart';
import 'id_gui_screen.dart';

/// Step 4: Choose Markings (up to 5 areas) matching iOS `IdentificationFieldMarksViewController.swift`.
class IdFieldMarksScreen extends StatefulWidget {
  const IdFieldMarksScreen({super.key});

  @override
  State<IdFieldMarksScreen> createState() => _IdFieldMarksScreenState();
}

class _IdFieldMarksScreenState extends State<IdFieldMarksScreen> {
  static const int _maxAreas = 5;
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
    final mgr = IdentificationManager.instance;
    final shapeId = mgr.selectedShape?.birdShapeId ?? '';
    final marks = mgr.fieldMarksForShape(shapeId);
    final progress = mgr.progressFor(IdentificationStep.fieldMarks);
    final baseUrl = IdentificationImageService.instance.baseCanvasUrl(shapeId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Choose Markings'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: _selectedAreas.isEmpty ? null : _next,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(value: progress),
            const SizedBox(height: 12),
            Text(
              'Select up to $_maxAreas field marks (${_selectedAreas.length}/$_maxAreas)',
              style: const TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: marks.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, index) {
                  final mark = marks[index];
                  final selected = _selectedAreas.contains(mark.area);
                  return GestureDetector(
                    onTap: () => _toggleArea(mark.area),
                    child: Container(
                      width: 130,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTheme.systemBlue.withValues(alpha: 0.14)
                            : Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? AppTheme.systemBlue
                              : Colors.grey.withValues(alpha: 0.25),
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            selected ? Icons.check_circle : Icons.adjust,
                            color: selected ? AppTheme.systemBlue : Colors.grey,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            mark.area,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: baseUrl != null
                      ? Image.network(
                          baseUrl,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(Icons.flutter_dash, size: 96, color: Colors.grey),
                          ),
                        )
                      : const Center(
                          child: Icon(Icons.flutter_dash, size: 96, color: Colors.grey),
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
