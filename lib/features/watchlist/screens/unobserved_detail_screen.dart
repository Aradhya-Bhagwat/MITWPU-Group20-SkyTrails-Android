import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/widgets/location_picker_sheet.dart';
import '../models/watchlist_models.dart';
import '../services/watchlist_repository.dart';
import '../widgets/watchlist_image_helper.dart';

/// Plan Sighting ("To observe") detail screen matching iOS `UnobservedDetailViewController.swift`.
class UnobservedDetailScreen extends StatefulWidget {
  final String? watchlistId;
  final WatchlistEntryModel? entry;
  final BirdModel? bird;
  final bool shouldUseRuleMatching;

  const UnobservedDetailScreen({
    super.key,
    this.watchlistId,
    this.entry,
    this.bird,
    this.shouldUseRuleMatching = false,
  });

  @override
  State<UnobservedDetailScreen> createState() => _UnobservedDetailScreenState();
}

class _UnobservedDetailScreenState extends State<UnobservedDetailScreen> {
  final _notesController = TextEditingController();
  late DateTime _startDate;
  late DateTime _endDate;
  String? _locationName;
  double? _lat;
  double? _lon;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _startDate = widget.entry?.toObserveStartDate ?? DateTime.now();
    _endDate = widget.entry?.toObserveEndDate ??
        DateTime.now().add(const Duration(days: 7));
    _locationName = widget.entry?.locationDisplayName;
    _lat = widget.entry?.lat;
    _lon = widget.entry?.lon;
    _notesController.text = widget.entry?.notes ?? '';
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isStart) {
          _startDate = picked;
          if (_endDate.isBefore(_startDate)) _endDate = _startDate;
        } else {
          _endDate = picked;
        }
      });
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
    setState(() => _isSaving = true);
    try {
      final result = await WatchlistRepository.instance.saveEntry(
        entryId: widget.entry?.id,
        targetWatchlistId: widget.watchlistId,
        shouldUseRuleMatching: widget.shouldUseRuleMatching,
        asObserved: false,
        bird: widget.bird ?? widget.entry?.bird,
        startDate: _startDate,
        endDate: _endDate,
        lat: _lat,
        lon: _lon,
        locationDisplayName: _locationName,
        notes: _notesController.text.trim(),
      );

      if (result.noMatchingWatchlists && mounted) {
        const months = [
          'January', 'February', 'March', 'April', 'May', 'June',
          'July', 'August', 'September', 'October', 'November', 'December',
        ];
        final monthTitle = '${months[_startDate.month - 1]} watchlist';
        final create = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('No Matching Watchlists'),
            content: Text('Create "$monthTitle" and add this bird there?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Create & Add'),
              ),
            ],
          ),
        );

        if (create == true) {
          final created = await WatchlistRepository.instance.createOrUpdateWatchlist(
            type: WatchlistType.custom,
            title: monthTitle,
            startDate: DateTime(_startDate.year, _startDate.month, 1),
            endDate: DateTime(_startDate.year, _startDate.month + 1, 0),
            dateRuleEnabled: true,
            locationRuleEnabled: false,
            shapeRuleEnabled: false,
          );
          final retry = await WatchlistRepository.instance.saveEntry(
            targetWatchlistId: created.watchlistId,
            shouldUseRuleMatching: false,
            asObserved: false,
            bird: widget.bird ?? widget.entry?.bird,
            startDate: _startDate,
            endDate: _endDate,
            lat: _lat,
            lon: _lon,
            locationDisplayName: _locationName,
            notes: _notesController.text.trim(),
          );
          if (mounted) Navigator.of(context).pop(retry.targetWatchlistId);
        }
        return;
      }

      if (mounted) Navigator.of(context).pop(result.targetWatchlistId);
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
    return Scaffold(
      appBar: AppBar(
        title: Text(bird?.commonName ?? 'Plan Sighting'),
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
            child: WatchlistBirdImage(
              imagePathOrKey: bird?.imageUrl ?? bird?.staticImageName,
              fallbackKeys: [bird?.commonName, bird?.ebirdSpeciesCode],
              width: 160,
              height: 160,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text('Start Date'),
                  trailing: Text('${_startDate.year}-${_startDate.month}-${_startDate.day}'),
                  onTap: () => _pickDate(true),
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('End Date'),
                  trailing: Text('${_endDate.year}-${_endDate.month}-${_endDate.day}'),
                  onTap: () => _pickDate(false),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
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
              hintText: 'Add sighting plan notes...',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );
  }
}
