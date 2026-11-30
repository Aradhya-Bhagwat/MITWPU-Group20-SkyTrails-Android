import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/widgets/bird_network_image.dart';
import '../models/home_models.dart';

/// Spot card matching iOS `SpotsToVisitCollectionViewCell.swift`.
class SpotToVisitCard extends StatelessWidget {
  final PopularSpotUI spot;
  final VoidCallback onTap;

  const SpotToVisitCard({
    super.key,
    required this.spot,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final suffix = spot.speciesCount == 1 ? 'Observation' : 'Observations';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _buildPreview(isDark),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              spot.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                const Icon(Icons.flutter_dash, size: 12, color: Colors.grey),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '${spot.speciesCount} Total $suffix',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(bool isDark) {
    if (spot.latitude != null &&
        spot.longitude != null &&
        (spot.imageName.isEmpty || spot.imageName == 'placeholder_image')) {
      return _mapOrFallback(isDark);
    }
    final fallback = _mapOrFallback(isDark);
    return BirdNetworkImage(
      imageKeys: [spot.imageName],
      width: double.infinity,
      fit: BoxFit.cover,
      loadingPlaceholder: fallback,
      fallback: fallback,
    );
  }

  Widget _mapOrFallback(bool isDark) {
    if (spot.latitude != null && spot.longitude != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          AbsorbPointer(
            child: FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(spot.latitude!, spot.longitude!),
                initialZoom: 13.0,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.none,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
                  userAgentPackageName: 'com.Group20.SkyTrails',
                ),
              ],
            ),
          ),
          Positioned(
            left: 8,
            bottom: 6,
            child: Text(
              'Maps',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 10,
                fontWeight: FontWeight.w700,
                shadows: const [
                  Shadow(color: Colors.black54, blurRadius: 3),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return Container(
      color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7),
      child: const Center(child: Icon(Icons.map_outlined, size: 36, color: Colors.grey)),
    );
  }
}
