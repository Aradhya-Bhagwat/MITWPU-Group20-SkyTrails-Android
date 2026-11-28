import 'package:material_ui/material_ui.dart';
import '../../../core/services/location_service.dart';
import '../../../core/widgets/location_picker_sheet.dart';
import '../models/watchlist_models.dart';
import '../services/watchlist_repository.dart';

/// Create / Edit Watchlist screen matching iOS `EditWatchlistDetailViewController.swift`.
class EditWatchlistScreen extends StatefulWidget {
  final String? watchlistIdToEdit;
  final WatchlistType watchlistType;

  const EditWatchlistScreen({
    super.key,
    this.watchlistIdToEdit,
    this.watchlistType = WatchlistType.custom,
  });

  @override
  State<EditWatchlistScreen> createState() => _EditWatchlistScreenState();
}

class _EditWatchlistScreenState extends State<EditWatchlistScreen> {
  final _titleController = TextEditingController();

  bool _dateEnabled = false;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 30));

  bool _locationEnabled = false;
  String? _locationName;
  double? _lat;
  double? _lon;
  double _radiusKm = 25;

  bool _shapeEnabled = false;
  String? _selectedShapeId;
  List<BirdShapeModel> _shapes = [];

  bool _isSaving = false;

  bool get _isEditing => widget.watchlistIdToEdit != null;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    final shapes = await WatchlistRepository.instance.fetchAllShapes();
    if (widget.watchlistIdToEdit != null) {
      final wl = await WatchlistRepository.instance
          .getWatchlistById(widget.watchlistIdToEdit!);
      final rules = await WatchlistRepository.instance
          .fetchRulesForWatchlist(widget.watchlistIdToEdit!);

      if (wl != null) {
        _titleController.text = wl.title;
        _locationName = wl.locationDisplayName ?? wl.location;
        if (wl.startDate != null && wl.endDate != null) {
          _dateEnabled = true;
          _startDate = wl.startDate!;
          _endDate = wl.endDate!;
        }
      }

      for (final r in rules) {
        if (r.ruleType == WatchlistRuleType.dateRange && r.isActive) {
          _dateEnabled = true;
          if (r.startDate != null) _startDate = r.startDate!;
          if (r.endDate != null) _endDate = r.endDate!;
        } else if (r.ruleType == WatchlistRuleType.location && r.isActive) {
          _locationEnabled = true;
          _lat = r.lat;
          _lon = r.lon;
          _radiusKm = r.radiusKm ?? 25;
        } else if (r.ruleType == WatchlistRuleType.speciesFamily && r.isActive) {
          _shapeEnabled = true;
          _selectedShapeId = r.shapeId;
        }
      }
    }

    if (mounted) {
      setState(() {
        _shapes = shapes;
        if (_selectedShapeId == null && _shapes.isNotEmpty) {
          _selectedShapeId = _shapes.first.birdShapeId;
        }
      });
    }
  }

  Future<void> _pickDate(bool isStart) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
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
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Missing Info'),
          content: const Text('Please enter a name for the watchlist.'),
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
      await WatchlistRepository.instance.createOrUpdateWatchlist(
        watchlistId: widget.watchlistIdToEdit,
        type: widget.watchlistType,
        title: title,
        locationDisplayName: _locationEnabled ? _locationName : null,
        lat: _locationEnabled ? (_lat ?? LocationService.instance.lat) : null,
        lon: _locationEnabled ? (_lon ?? LocationService.instance.lon) : null,
        radiusKm: _locationEnabled ? _radiusKm : null,
        startDate: _dateEnabled ? _startDate : null,
        endDate: _dateEnabled ? _endDate : null,
        shapeId: _shapeEnabled ? _selectedShapeId : null,
        dateRuleEnabled: _dateEnabled,
        locationRuleEnabled: _locationEnabled,
        shapeRuleEnabled: _shapeEnabled,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Save Failed'),
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteWatchlist() async {
    if (widget.watchlistIdToEdit == null) return;
    await WatchlistRepository.instance.deleteWatchlist(widget.watchlistIdToEdit!);
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _clearWatchlist() async {
    if (widget.watchlistIdToEdit == null) return;
    await WatchlistRepository.instance.clearWatchlist(widget.watchlistIdToEdit!);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Watchlist cleared.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Watchlist' : 'New Watchlist'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: const Text('Save', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Watchlist Name',
              hintText: 'Name of watchlist',
            ),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            title: const Text('Date Range Rule'),
            value: _dateEnabled,
            onChanged: (v) => setState(() => _dateEnabled = v),
          ),
          if (_dateEnabled)
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: const Text('Start Date'),
                    trailing: Text('${_startDate.year}-${_startDate.month}-${_startDate.day}'),
                    onTap: () => _pickDate(true),
                  ),
                  ListTile(
                    title: const Text('End Date'),
                    trailing: Text('${_endDate.year}-${_endDate.month}-${_endDate.day}'),
                    onTap: () => _pickDate(false),
                  ),
                ],
              ),
            ),
          SwitchListTile(
            title: const Text('Location Rule'),
            value: _locationEnabled,
            onChanged: (v) => setState(() => _locationEnabled = v),
          ),
          if (_locationEnabled)
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.location_on),
                    title: Text(_locationName ?? LocationService.instance.locationName),
                    subtitle: Text('Radius: ${_radiusKm.round()} km'),
                    trailing: const Text('Change'),
                    onTap: _pickLocation,
                  ),
                  Slider(
                    value: _radiusKm,
                    min: 5,
                    max: 200,
                    divisions: 39,
                    label: '${_radiusKm.round()} km',
                    onChanged: (v) => setState(() => _radiusKm = v),
                  ),
                ],
              ),
            ),
          SwitchListTile(
            title: const Text('Bird Shape Rule'),
            value: _shapeEnabled,
            onChanged: (v) => setState(() => _shapeEnabled = v),
          ),
          if (_shapeEnabled && _shapes.isNotEmpty)
            SizedBox(
              height: 54,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _shapes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) {
                  final shape = _shapes[index];
                  final selected = shape.birdShapeId == _selectedShapeId;
                  return ChoiceChip(
                    label: Text(shape.name),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedShapeId = shape.birdShapeId),
                  );
                },
              ),
            ),
          if (_isEditing) ...[
            const SizedBox(height: 28),
            OutlinedButton(
              onPressed: _clearWatchlist,
              child: const Text('Clear All Birds'),
            ),
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: _deleteWatchlist,
              child: const Text('Delete Watchlist'),
            ),
          ],
        ],
      ),
    );
  }
}
