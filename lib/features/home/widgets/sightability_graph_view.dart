import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../../../core/theme/app_theme.dart';

/// Circular sightability percentage ring matching iOS `SpotsToVisitOutputCollectionViewCell`.
class SightabilityRing extends StatelessWidget {
  final int percent;
  final double size;
  final double strokeWidth;

  const SightabilityRing({
    super.key,
    required this.percent,
    this.size = 48,
    this.strokeWidth = 4.5,
  });

  Color _ringColor(int p) {
    if (p >= 70) return AppTheme.systemGreen;
    if (p >= 40) return AppTheme.systemOrange;
    return AppTheme.systemPink;
  }

  @override
  Widget build(BuildContext context) {
    final clamped = percent.clamp(0, 100);
    final color = _ringColor(clamped);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _RingPainter(
              progress: clamped / 100.0,
              color: color,
              trackColor: color.withValues(alpha: 0.16),
              strokeWidth: strokeWidth,
            ),
          ),
          Text(
            '$clamped%',
            style: TextStyle(
              fontSize: size * 0.27,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      2 * pi * progress,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// 52-week sightability chart matching iOS `SightabilityGraphView.swift`.
class SightabilityGraphView extends StatelessWidget {
  final List<int> scores;
  final int currentWeek;

  const SightabilityGraphView({
    super.key,
    required this.scores,
    required this.currentWeek,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normalized = List<int>.generate(
      52,
      (i) => i < scores.length ? scores[i].clamp(0, 100) : 0,
    );
    final clampedWeek = currentWeek.clamp(1, 52);
    final currentScore = normalized[clampedWeek - 1];
    final labelColor = Theme.of(context)
        .colorScheme
        .onSurface
        .withValues(alpha: 0.55);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF6F8FA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '52-Week Sightability',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              Text(
                'Week $clampedWeek: $currentScore%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.systemTeal,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 92,
            child: CustomPaint(
              painter: _GraphPainter(
                scores: normalized,
                currentWeek: clampedWeek,
                lineColor: AppTheme.systemTeal,
                gridColor: labelColor.withValues(alpha: 0.25),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final m in const ['Jan', 'Apr', 'Jul', 'Oct', 'Dec'])
                Text(m, style: TextStyle(fontSize: 10, color: labelColor)),
            ],
          ),
        ],
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  final List<int> scores;
  final int currentWeek;
  final Color lineColor;
  final Color gridColor;

  _GraphPainter({
    required this.scores,
    required this.currentWeek,
    required this.lineColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.8;

    // Horizontal guide lines (0%, 50%, 100%)
    for (final frac in const [0.0, 0.5, 1.0]) {
      final y = size.height * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final points = <Offset>[];
    for (var i = 0; i < 52; i++) {
      final x = (i / 51.0) * size.width;
      final y = size.height * (1.0 - (scores[i].clamp(0, 100) / 100.0));
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final prev = points[i - 1];
      final curr = points[i];
      final midX = (prev.dx + curr.dx) / 2;
      linePath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.28),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, strokePaint);

    // Current week vertical marker and dot
    final idx = (currentWeek - 1).clamp(0, 51);
    final marker = points[idx];
    final guidePaint = Paint()
      ..color = AppTheme.systemOrange.withValues(alpha: 0.65)
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(marker.dx, 0),
      Offset(marker.dx, size.height),
      guidePaint,
    );
    canvas.drawCircle(
      marker,
      4.5,
      Paint()..color = AppTheme.systemOrange,
    );
    canvas.drawCircle(
      marker,
      2.0,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _GraphPainter oldDelegate) =>
      oldDelegate.currentWeek != currentWeek || oldDelegate.scores != scores;
}
