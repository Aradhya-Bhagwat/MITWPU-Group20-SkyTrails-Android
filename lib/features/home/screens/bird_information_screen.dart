import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/bird_network_image.dart';
import '../../../core/widgets/in_app_browser_screen.dart';
import '../../watchlist/screens/unobserved_detail_screen.dart';
import '../../watchlist/services/watchlist_repository.dart';
import '../models/home_models.dart';
import '../services/home_repository.dart';
import '../services/skytrails_api_service.dart';
import '../widgets/geojson_range_helper.dart';

/// Field guide & range view matching iOS `BirdInformationViewController.swift`.
class BirdInformationScreen extends StatefulWidget {
  final String birdName;
  final String? speciesCode;
  final String? imageName;

  const BirdInformationScreen({
    super.key,
    required this.birdName,
    this.speciesCode,
    this.imageName,
  });

  @override
  State<BirdInformationScreen> createState() => _BirdInformationScreenState();
}

class _BirdInformationScreenState extends State<BirdInformationScreen> {
  final MapController _mapController = MapController();
  BirdReferenceInfo? _info;
  bool _loadingInfo = true;
  bool _loadingRange = false;
  late int _selectedWeek;
  List<Polygon> _rangePolygons = const [];

  @override
  void initState() {
    super.initState();
    _selectedWeek = HomeRepository.instance.currentWeekOfYear();
    _loadData();
  }

  Future<void> _loadData() async {
    final info = await HomeRepository.instance.getBirdReferenceInfo(
      commonName: widget.birdName,
      speciesCode: widget.speciesCode,
      imageName: widget.imageName,
    );
    if (!mounted) return;
    setState(() {
      _info = info;
      _loadingInfo = false;
    });
    await _loadRangeForWeek(_selectedWeek);
  }

  Future<void> _loadRangeForWeek(int week) async {
    final code = _info?.ebirdSpeciesCode ?? widget.speciesCode;
    if (code == null || code.isEmpty) return;
    setState(() => _loadingRange = true);
    final raw = await SkyTrailsApiService.instance.fetchSpeciesRange(
      ebirdSpeciesCode: code,
      weekNumber: week,
    );
    final polys = parseGeoJsonToPolygons(raw);
    if (!mounted) return;
    setState(() {
      _rangePolygons = polys;
      _loadingRange = false;
    });
    if (polys.isNotEmpty) {
      final bounds = boundsForLatLngs(polys.expand((p) => p.points).toList());
      if (bounds != null) {
        _mapController.fitCamera(
          CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(24)),
        );
      }
    }
  }

  Future<void> _openAddToWatchlist() async {
    final bird = await WatchlistRepository.instance.findOrCreateBirdByName(
      _info?.commonName ?? widget.birdName,
    );
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UnobservedDetailScreen(
          bird: bird,
          shouldUseRuleMatching: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final info = _info;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.birdName),
        actions: [
          IconButton(
            tooltip: 'Add to Watchlist',
            onPressed: _openAddToWatchlist,
            icon: const Icon(Icons.bookmark_add_outlined),
          ),
        ],
      ),
      body: _loadingInfo
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                // Hero Photo
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 230,
                    width: double.infinity,
                    child: Container(
                      color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7),
                      child: BirdNetworkImage(
                        imageKeys: [
                          info?.imageName ?? widget.imageName ?? widget.birdName,
                          widget.birdName,
                          info?.ebirdSpeciesCode ?? widget.speciesCode,
                          info?.imageUrl,
                        ],
                        fit: BoxFit.cover,
                        fallback: const Center(
                          child: Icon(Icons.flutter_dash, size: 64, color: Colors.grey),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Title & Scientific Name
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            info?.commonName ?? widget.birdName,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (info?.scientificName != null &&
                              info!.scientificName!.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              info.scientificName!,
                              style: TextStyle(
                                fontSize: 16,
                                fontStyle: FontStyle.italic,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (info?.conservationStatus != null &&
                        info!.conservationStatus!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.systemGreen.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          info.conservationStatus!,
                          style: const TextStyle(
                            color: AppTheme.systemGreen,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),

                // Profile Card
                if (_hasProfileFields(info)) ...[
                  _SectionCard(
                    title: 'Profile',
                    cardColor: cardColor,
                    child: Column(
                      children: [
                        if (info?.family != null && info!.family!.isNotEmpty)
                          _KeyValueRow(label: 'Family', value: info.family!),
                        if (info?.orderName != null && info!.orderName!.isNotEmpty)
                          _KeyValueRow(label: 'Order', value: info.orderName!),
                        if (info?.ebirdSpeciesCode != null &&
                            info!.ebirdSpeciesCode!.isNotEmpty)
                          _KeyValueRow(
                            label: 'Species Code',
                            value: info.ebirdSpeciesCode!,
                          ),
                        if (info?.migrationStrategy != null &&
                            info!.migrationStrategy!.isNotEmpty)
                          _KeyValueRow(
                            label: 'Migration Strategy',
                            value: info.migrationStrategy!,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Descriptive Field Guide Sections
                for (final sec in [
                  (title: 'Description', body: info?.description),
                  (title: 'Field Marks', body: info?.fieldMarks),
                  (title: 'Habitat', body: info?.habitat),
                  (title: 'Behavior', body: info?.behavior),
                  (title: 'Similar Species', body: info?.similarSpecies),
                  (title: 'Notes', body: info?.notes),
                ])
                  if (sec.body != null && sec.body!.trim().isNotEmpty) ...[
                    _SectionCard(
                      title: sec.title,
                      cardColor: cardColor,
                      child: Text(
                        sec.body!.trim(),
                        style: const TextStyle(fontSize: 15, height: 1.45),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                // Seasonal GeoJSON Range Map
                if ((info?.ebirdSpeciesCode ?? widget.speciesCode)?.isNotEmpty == true) ...[
                  _SectionCard(
                    title: 'Seasonal Range (Week $_selectedWeek)',
                    cardColor: cardColor,
                    trailing: _loadingRange
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            height: 220,
                            child: FlutterMap(
                              mapController: _mapController,
                              options: const MapOptions(
                                initialCenter: LatLng(20.5, 78.9),
                                initialZoom: 3.5,
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.Group20.SkyTrails',
                                ),
                                if (_rangePolygons.isNotEmpty)
                                  PolygonLayer(polygons: _rangePolygons),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Text('Week 1', style: TextStyle(fontSize: 12)),
                            Expanded(
                              child: Slider(
                                value: _selectedWeek.toDouble(),
                                min: 1,
                                max: 52,
                                divisions: 51,
                                activeColor: AppTheme.systemTeal,
                                onChanged: (val) =>
                                    setState(() => _selectedWeek = val.round()),
                                onChangeEnd: (val) =>
                                    _loadRangeForWeek(val.round()),
                              ),
                            ),
                            const Text('Week 52', style: TextStyle(fontSize: 12)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Source Link
                if (info?.sourceUrl != null && info!.sourceUrl!.isNotEmpty)
                  _SectionCard(
                    title: 'Reference',
                    cardColor: cardColor,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.public, color: AppTheme.systemTeal),
                      title: const Text(
                        'View Reference Article',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        info.sourceUrl!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => InAppBrowserScreen(
                            url: info.sourceUrl!,
                            title: info.commonName,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  bool _hasProfileFields(BirdReferenceInfo? info) {
    if (info == null) return false;
    return [
      info.family,
      info.orderName,
      info.ebirdSpeciesCode,
      info.migrationStrategy,
    ].any((e) => e != null && e.trim().isNotEmpty);
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Color cardColor;
  final Widget child;
  final Widget? trailing;

  const _SectionCard({
    required this.title,
    required this.cardColor,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  final String label;
  final String value;

  const _KeyValueRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.6),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
