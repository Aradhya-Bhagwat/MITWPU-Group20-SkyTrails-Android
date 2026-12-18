import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/bird_network_image.dart';
import '../models/home_models.dart';

/// "Your Area" migration card matching iOS `NewMigrationCollectionViewCell.swift`
/// and `SubcardViewCell.swift`.
class YourAreaCard extends StatelessWidget {
  final HotspotPrediction hotspot;
  final VoidCallback? onCardTap;
  final Set<String> favoriteBirdNames;
  final ValueChanged<BirdSpeciesDisplay>? onToggleFavorite;
  final ValueChanged<BirdSpeciesDisplay>? onBirdTap;

  const YourAreaCard({
    super.key,
    required this.hotspot,
    this.onCardTap,
    this.favoriteBirdNames = const {},
    this.onToggleFavorite,
    this.onBirdTap,
  });

  Future<void> _openInMaps() async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${hotspot.lat},${hotspot.lon}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _terrainAsset(String terrainTag) {
    switch (terrainTag) {
      case 'Urban':
        return 'assets/images/terrain_residential.png';
      case 'Wetlands':
      case 'Coastal Area':
        return 'assets/images/terrain_freshwater.png';
      case 'Nature Reserve':
        return 'assets/images/terrain_wilderness.png';
      case 'Remote Area':
        return 'assets/images/terrain_remote.png';
      default:
        return 'assets/images/terrain_land.png';
    }
  }

  String _currentWeekDateRange() {
    if (hotspot.dateRange.contains('–') || hotspot.dateRange.contains('-')) {
      return hotspot.dateRange;
    }
    final now = DateTime.now();
    final weekday = now.weekday % 7; // Sunday = 0
    final start = now.subtract(Duration(days: weekday));
    final end = start.add(const Duration(days: 6));
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[start.month - 1]} ${start.day} – ${months[end.month - 1]} ${end.day}';
  }

  ({IconData icon, Color color}) _seasonAppearance(String season) {
    switch (season) {
      case 'Summer':
        return (icon: Icons.wb_sunny, color: AppTheme.systemYellow);
      case 'Rainy':
        return (icon: Icons.umbrella_rounded, color: AppTheme.systemTeal);
      case 'Winter':
        return (icon: Icons.ac_unit, color: AppTheme.systemBlue);
      case 'Autumn':
        return (icon: Icons.eco, color: AppTheme.systemOrange);
      case 'Spring':
        return (icon: Icons.local_florist, color: AppTheme.systemPink);
      default:
        return (icon: Icons.circle, color: Colors.grey);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final borderColor = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.08);
    final season = _seasonAppearance(hotspot.seasonTag);
    final activityTitle = hotspot.speciesCount > 25
        ? 'High'
        : (hotspot.speciesCount > 12 ? 'Moderate' : 'Steady');
    final activityColor = hotspot.speciesCount > 25
        ? AppTheme.systemTeal
        : (hotspot.speciesCount > 12
              ? AppTheme.systemYellow
              : AppTheme.systemGreen);

    return GestureDetector(
      onTap: onCardTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        height: 480,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // Top 52% Map + Overlays
            Expanded(
              flex: 52,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AbsorbPointer(
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: LatLng(hotspot.lat, hotspot.lon),
                        initialZoom: 13.0,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.none,
                        ),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.Group20.SkyTrails',
                        ),
                        CircleLayer(
                          circles: [
                            CircleMarker(
                              point: LatLng(hotspot.lat, hotspot.lon),
                              radius: hotspot.pinRadiusKm * 1000,
                              useRadiusInMeter: true,
                              color: AppTheme.systemTeal.withValues(
                                alpha: 0.14,
                              ),
                              borderColor: AppTheme.systemTeal.withValues(
                                alpha: 0.75,
                              ),
                              borderStrokeWidth: 2,
                            ),
                          ],
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(hotspot.lat, hotspot.lon),
                              width: 30,
                              height: 30,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppTheme.systemPink,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.28,
                                      ),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.push_pin,
                                  color: Colors.white,
                                  size: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.34),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.12),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 16,
                    right: 16,
                    child: InkWell(
                      onTap: _openInMaps,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        height: 28,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.navigation,
                              size: 12,
                              color: Colors.white,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Maps',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 20,
                    left: 20,
                    right: 100,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'YOUR AREA',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hotspot.placeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            shadows: [
                              Shadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                offset: const Offset(0, 2),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 26,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Image.asset(
                                  _terrainAsset(hotspot.terrainTag),
                                  width: 18,
                                  height: 18,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                hotspot.terrainTag,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 4),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 14,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Container(
                          height: 64,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.black : Colors.white)
                                .withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _InfoBlock(
                                  icon: season.icon,
                                  iconColor: season.color,
                                  title: '${hotspot.seasonTag} Migration',
                                  subtitle: 'Active',
                                  subtitleColor: AppTheme.systemGreen,
                                ),
                              ),
                              Expanded(
                                child: _InfoBlock(
                                  icon: Icons.show_chart,
                                  iconColor: AppTheme.systemTeal,
                                  title: 'Peak Activity',
                                  subtitle: activityTitle,
                                  subtitleColor: activityColor,
                                ),
                              ),
                              Expanded(
                                child: _InfoBlock(
                                  icon: Icons.calendar_today,
                                  iconColor: AppTheme.systemPurple,
                                  title: _currentWeekDateRange(),
                                  subtitle: hotspot.weekNumber,
                                  subtitleColor: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Bottom 48% "Birds in Your Area"
            Expanded(
              flex: 48,
              child: Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Icon(
                            Icons.flutter_dash,
                            color: AppTheme.systemTeal,
                            size: 22,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Birds in Your Area',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: hotspot.birdSpecies.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (_, index) {
                          final bird = hotspot.birdSpecies[index];
                          final isFav = favoriteBirdNames.contains(
                            bird.birdName.toLowerCase(),
                          );
                          return _AreaBirdSubcard(
                            bird: bird,
                            isFavorite: isFav,
                            onTap: onBirdTap != null
                                ? () => onBirdTap!(bird)
                                : null,
                            onToggleFavorite: onToggleFavorite != null
                                ? () => onToggleFavorite!(bird)
                                : null,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Empty-state card rendered in the "Your Area" section when OS location
/// permission is denied/permanently denied/restricted and no manual city was picked,
/// matching iOS `NewMigrationCollectionViewCell.configureForLocationDenied`.
class YourAreaLocationDeniedCard extends StatelessWidget {
  final VoidCallback onEnableLocation;
  final VoidCallback onSearchLocation;

  const YourAreaLocationDeniedCard({
    super.key,
    required this.onEnableLocation,
    required this.onSearchLocation,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final borderColor = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.08);
    final secondaryColor = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.65);

    return GestureDetector(
      onTap: onEnableLocation,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 340),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: borderColor),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppTheme.systemTeal.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.location_off_rounded,
                size: 30,
                color: AppTheme.systemTeal,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Location Access Needed',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Enable location to view awesome birds in your area.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: secondaryColor,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onEnableLocation,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.systemTeal,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
              ),
              icon: const Icon(Icons.near_me_rounded, size: 18),
              label: const Text(
                'Enable Location',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: onSearchLocation,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.systemTeal.withValues(alpha: 0.14),
                foregroundColor: AppTheme.systemTeal,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
              ),
              icon: const Icon(Icons.search_rounded, size: 18),
              label: const Text(
                'Search Location',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Color subtitleColor;

  const _InfoBlock({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: subtitleColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AreaBirdSubcard extends StatefulWidget {
  final BirdSpeciesDisplay bird;
  final bool isFavorite;
  final VoidCallback? onTap;
  final VoidCallback? onToggleFavorite;

  const _AreaBirdSubcard({
    required this.bird,
    this.isFavorite = false,
    this.onTap,
    this.onToggleFavorite,
  });

  @override
  State<_AreaBirdSubcard> createState() => _AreaBirdSubcardState();
}

class _AreaBirdSubcardState extends State<_AreaBirdSubcard> {
  late bool _isFavorite;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.isFavorite;
  }

  @override
  void didUpdateWidget(covariant _AreaBirdSubcard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isFavorite != widget.isFavorite) {
      _isFavorite = widget.isFavorite;
    }
  }

  ({String tag, Color color}) _badge(int prob) {
    if (prob >= 70) return (tag: 'Common', color: AppTheme.systemGreen);
    if (prob >= 40) return (tag: 'Uncommon', color: AppTheme.systemBlue);
    if (prob >= 15) return (tag: 'Rare', color: AppTheme.systemOrange);
    return (tag: 'Very Rare', color: AppTheme.systemPink);
  }

  @override
  Widget build(BuildContext context) {
    final badge = _badge(widget.bird.sightabilityPercent);

    return GestureDetector(
      onTap: widget.onTap,
      child: AspectRatio(
        aspectRatio: 1.15,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF2C2C2E),
            borderRadius: BorderRadius.circular(22),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              BirdNetworkImage(
                imageKeys: [
                  widget.bird.birdImageName,
                  widget.bird.birdName,
                  widget.bird.ebirdSpeciesCode,
                ],
                fit: BoxFit.cover,
                fallback: const Center(
                  child: Icon(
                    Icons.flutter_dash,
                    size: 42,
                    color: Colors.white54,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.35, 1.0],
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.85),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badge.color.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badge.tag,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => _isFavorite = !_isFavorite);
                    widget.onToggleFavorite?.call();
                  },
                  icon: Icon(
                    _isFavorite ? Icons.favorite : Icons.favorite_border,
                    color: _isFavorite ? AppTheme.systemPink : Colors.white,
                    size: 20,
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      widget.bird.birdName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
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
