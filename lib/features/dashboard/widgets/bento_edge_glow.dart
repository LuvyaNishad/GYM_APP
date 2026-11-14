import 'dart:math' as math;
import 'package:flutter/material.dart';

/// The existing four grid positions share bottom lighting, with a slight
/// offset in each column to keep the light naturally asymmetric.
enum BentoGlowPlacement {
  nearLeft(Offset(.38, 1.05)),
  nearRight(Offset(.62, 1.05)),
  farLeft(Offset(.38, 1.05)),
  farRight(Offset(.62, 1.05)),
  bottomCenter(Offset(.5, 1.05));

  const BentoGlowPlacement(this.center);
  final Offset center;
}

/// Two gradient draws, clipped by the existing card: no blur or extra layer.
class BentoEdgeGlowPainter extends CustomPainter {
  const BentoEdgeGlowPainter({
    required this.placement,
    required this.color,
    this.radius = 20,
    this.intensity = 1,
    this.heightFraction = .67,
    this.drawRim = true,
    this.preserveColor = false,
    this.maxGlowHeight = double.infinity,
  });

  final BentoGlowPlacement placement;
  final Color color;
  final double radius;
  final double intensity;
  final double heightFraction;
  final bool drawRim;
  final bool preserveColor;
  final double maxGlowHeight;
  static const _unitRect = Rect.fromLTRB(-1, -1, 1, 1);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (drawRim) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          Radius.circular(radius - .5),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: .12),
      );
    }
    if (intensity <= 0) return;
    final light = preserveColor
        ? color
        : HSLColor.fromColor(
            color,
          ).withSaturation(.82).withLightness(.5).toColor();
    final center = Offset(
      size.width * placement.center.dx,
      size.height * placement.center.dy,
    );

    // Concentrated bottom light fades before the text. No animated blur,
    // mask filter or additional saveLayer; the card already clips the paint.
    final wash = Paint()
      ..shader = RadialGradient(
        colors: [
          light.withValues(alpha: .94 * intensity),
          light.withValues(alpha: .58 * intensity),
          light.withValues(alpha: .10 * intensity),
          light.withValues(alpha: 0),
        ],
        stops: const [0, .28, .62, 1],
      ).createShader(_unitRect);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(
      size.width * .9,
      math.min(size.height * heightFraction, maxGlowHeight),
    );
    canvas.drawCircle(Offset.zero, 1, wash);
    canvas.restore();

    if (!drawRim) return;
    // A local inner rim catches the same light without a full glowing outline.
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: .85 * intensity),
          color.withValues(alpha: .30 * intensity),
          color.withValues(alpha: 0),
        ],
        stops: const [0, .42, 1],
      ).createShader(Rect.fromCircle(center: center, radius: size.width * .78));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(.65),
        Radius.circular((radius - .65).clamp(0, radius)),
      ),
      rim,
    );
  }

  @override
  bool shouldRepaint(covariant BentoEdgeGlowPainter oldDelegate) =>
      placement != oldDelegate.placement ||
      color != oldDelegate.color ||
      radius != oldDelegate.radius ||
      intensity != oldDelegate.intensity ||
      heightFraction != oldDelegate.heightFraction ||
      drawRim != oldDelegate.drawRim ||
      preserveColor != oldDelegate.preserveColor ||
      maxGlowHeight != oldDelegate.maxGlowHeight;
}
