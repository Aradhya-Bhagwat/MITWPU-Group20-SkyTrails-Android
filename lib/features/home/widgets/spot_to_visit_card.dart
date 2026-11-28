import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/services/image_service.dart';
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
    final imageUrl = ImageService.instance.resolveImageUrl(spot.imageName);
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
                child: _buildPreview(isDark, imageUrl),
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
                const Icon(Icons.eco, size: 12, color: Colors.grey),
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

  Widget _buildPreview(bool isDark, String? imageUrl) {
    if (imageUrl != null) {
      return Image.network(
        imageUrl,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _mapOrFallback(isDark),
      );
    }
    return _mapOrFallback(isDark);
  }

  Widget _mapOrFallback(bool isDark) {
    if (spot.latitude != null && spot.longitude != null) {
      return AbsorbPointer(
        child: FlutterMap(
          options: MapOptions(
            initialCenter: LatLng(spot.latitude!, spot.longitude!),
            initialZoom: 12.5,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.Group20.SkyTrails',
            ),
            MarkerLayer(
              markers: [
                Marker(
                  point: LatLng(spot.latitude!, spot.longitude!),
                  width: 24,
                  height: 24,
                  child: const Icon(Icons.location_on, color: Colors.red, size: 22),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return Container(
      color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7),
      child: const Center(child: Icon(Icons.map_outlined, size: 36, color: Colors.grey)),
    );
  }
}
