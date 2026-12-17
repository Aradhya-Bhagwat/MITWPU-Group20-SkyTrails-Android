import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/widgets/location_picker_sheet.dart';
import '../../../core/widgets/permission_dialog_helper.dart';
import '../models/watchlist_models.dart';
import '../services/watchlist_repository.dart';
import '../widgets/watchlist_image_helper.dart';

/// Log / Update Sighting ("Observed") screen matching iOS `ObservedDetailViewController.swift`.
class ObservedDetailScreen extends StatefulWidget {
  final String? watchlistId;
  final WatchlistEntryModel? entry;
  final BirdModel? bird;
  final bool shouldUseRuleMatching;

  const ObservedDetailScreen({
    super.key,
    this.watchlistId,
    this.entry,
    this.bird,
    this.shouldUseRuleMatching = false,
  });

  @override
  State<ObservedDetailScreen> createState() => _ObservedDetailScreenState();
}

class _ObservedDetailScreenState extends State<ObservedDetailScreen> {
  final _nameController = TextEditingController();
  final _notesController = TextEditingController();
  final _picker = ImagePicker();

  late DateTime _observationDate;
  String? _locationName;
  double? _lat;
  double? _lon;
  String? _localPhotoPath;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final b = widget.bird ?? widget.entry?.bird;
    _nameController.text = b?.commonName ?? widget.entry?.nickname ?? '';
    _notesController.text = widget.entry?.notes ?? '';
    _observationDate = widget.entry?.observationDate ?? DateTime.now();
    _locationName = widget.entry?.locationDisplayName;
    _lat = widget.entry?.lat;
    _lon = widget.entry?.lon;
    if (widget.entry?.photos.isNotEmpty == true) {
      _localPhotoPath =
          widget.entry!.photos.first.storageUrl ?? widget.entry!.photos.first.imagePath;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Sighting Photo',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text('Choose source'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Camera'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Photo Library'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            ListTile(
              title: const Text('Cancel', textAlign: TextAlign.center),
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _pickPhotoFromSource(source);
  }

  Future<void> _pickPhotoFromSource(ImageSource source) async {
    final picked = await pickImageSafely(
      context: context,
      picker: _picker,
      source: source,
      imageQuality: 80,
      maxWidth: 1600,
      onChooseAlternative: _pickPhotoFromSource,
    );
    if (picked != null && mounted) {
      setState(() => _localPhotoPath = picked.path);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _observationDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() => _observationDate = picked);
    }
  }

  Future<void> _pickLocation() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const LocationPickerSheet(),
    );
    if (changed == true && mounted) {
      setState(() {
        _locationName = LocationService.instance.locationName;
        _lat = LocationService.instance.lat;
        _lon = LocationService.instance.lon;
      });
    }
  }

  Future<void> _save() async {
    final birdName = _nameController.text.trim();
    if (birdName.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Missing Name'),
          content: const Text('Please enter the bird name.'),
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
    try {
      final result = await WatchlistRepository.instance.saveEntry(
        entryId: widget.entry?.id,
        targetWatchlistId: widget.watchlistId,
        shouldUseRuleMatching: widget.shouldUseRuleMatching,
        asObserved: true,
        bird: widget.bird ?? widget.entry?.bird,
        customBirdName: birdName,
        observationDate: _observationDate,
        lat: _lat,
        lon: _lon,
        locationDisplayName: _locationName,
        notes: _notesController.text.trim(),
        localPhotoPath: (_localPhotoPath != null && !_localPhotoPath!.startsWith('http'))
            ? _localPhotoPath
            : null,
      );

      if (result.noMatchingWatchlists && mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('No Matching Watchlists'),
            content: const Text(
              'Bird could not find any matching watchlists. Create a curated watchlist or add directly to a list.',
            ),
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

      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete() async {
    if (widget.entry == null) return;
    await WatchlistRepository.instance
        .deleteEntry(widget.entry!.id, widget.entry!.watchlistId);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bird = widget.bird ?? widget.entry?.bird;
    final fallbackKey = bird?.imageUrl ?? bird?.staticImageName;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry != null ? 'Update Sighting' : 'Log Sighting'),
        actions: [
          if (widget.entry != null)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: _delete,
            ),
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: GestureDetector(
              onTap: _pickPhoto,
              child: Stack(
                alignment: Alignment.bottomRight,
                children: [
                  WatchlistBirdImage(
                    imagePathOrKey: _localPhotoPath ?? fallbackKey,
                    fallbackKeys: [
                      bird?.commonName,
                      bird?.staticImageName,
                      bird?.ebirdSpeciesCode,
                    ],
                    width: 170,
                    height: 170,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Bird Name',
              hintText: 'Enter species common name',
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.calendar_today),
              title: const Text('Observation Date'),
              trailing: Text(
                '${_observationDate.year}-${_observationDate.month}-${_observationDate.day}',
              ),
              onTap: _pickDate,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: Text(_locationName ?? 'Select Location (Optional)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickLocation,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesController,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Notes',
              hintText: 'Add sighting notes...',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );
  }
}
