import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../models/workout_completion_report.dart';

/// Machined medals share AEON's plate silhouette and restrained sage light.
/// Their glyphs are paths, so earned and locked versions stay crisp at any size.
class AchievementEmblem extends StatelessWidget {
  const AchievementEmblem({
    super.key,
    required this.kind,
    this.size = 80,
    this.earned = true,
  });

  final AchievementKind kind;
  final double size;
  final bool earned;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _EmblemPainter(
            kind: kind,
            earned: earned,
            highContrast: MediaQuery.highContrastOf(context),
          ),
        ),
      ),
    ),
  );
}

class _EmblemPainter extends CustomPainter {
  const _EmblemPainter({
    required this.kind,
    required this.earned,
    required this.highContrast,
  });

  final AchievementKind kind;
  final bool earned, highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final side = math.min(size.width, size.height);
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / 100);
    final accent = earned ? AppColors.primary : AppColors.platinum;
    const rect = Rect.fromLTWH(10, 8, 80, 80);
    const center = Offset(50, 48);

    if (!highContrast) {
      canvas.drawOval(
        const Rect.fromLTWH(17, 76, 66, 14),
        Paint()
          ..color = Colors.black.withValues(alpha: .5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
    // The lower edge exposes thickness; the face sits above it.
    canvas.drawCircle(
      const Offset(50, 52),
      40,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: earned
              ? [const Color(0xFF6A7970), const Color(0xFF303F3A)]
              : [AppColors.steel, AppColors.background],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      40,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: earned
              ? [
                  const Color(0xFFF0F3EB),
                  const Color(0xFFB6C2B9),
                  const Color(0xFF677B70),
                ]
              : [AppColors.platinum, const Color(0xFF707782), AppColors.steel],
          stops: const [0, .43, 1],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      36.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0x00808080), Color(0xFF53695D)],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      32,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.5, -.7),
          radius: 1.25,
          colors: earned
              ? [const Color(0xFF293B32), AppColors.background]
              : [const Color(0xFF2C3038), AppColors.background],
        ).createShader(rect),
    );
    canvas.drawCircle(
      center,
      31.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.background, accent.withValues(alpha: .6)],
        ).createShader(rect),
    );
    // Small machined ticks keep the face recognizably related to a weight plate.
    final tick = Paint()
      ..color = AppColors.background.withValues(alpha: .65)
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawLine(
        center + Offset(math.cos(a), math.sin(a)) * 37.6,
        center + Offset(math.cos(a), math.sin(a)) * 39,
        tick,
      );
    }
    final glyph = _glyph();
    // Offset cut and highlight make a raised, enamel-like glyph.
    canvas.drawPath(
      glyph.shift(const Offset(0, 1.5)),
      Paint()..color = AppColors.pureBlack.withValues(alpha: .8),
    );
    canvas.drawPath(
      glyph,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            earned ? const Color(0xFFEAF4E3) : AppColors.textMuted,
            accent,
          ],
        ).createShader(const Rect.fromLTWH(30, 30, 40, 37)),
    );
    canvas.restore();
  }

  Path _glyph() {
    final path = Path();
    switch (kind) {
      case AchievementKind.firstWorkout:
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(29, 39, 7, 19),
            const Radius.circular(2),
          ),
        );
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(36, 34, 7, 29),
            const Radius.circular(2),
          ),
        );
        path.addRect(const Rect.fromLTWH(43, 45, 14, 7));
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(57, 34, 7, 29),
            const Radius.circular(2),
          ),
        );
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(64, 39, 7, 19),
            const Radius.circular(2),
          ),
        );
      case AchievementKind.firstPersonalBest:
        path.moveTo(38, 31);
        path.lineTo(62, 31);
        path.lineTo(60, 46);
        path.quadraticBezierTo(59, 53, 53, 55);
        path.lineTo(53, 62);
        path.lineTo(61, 62);
        path.lineTo(61, 66);
        path.lineTo(39, 66);
        path.lineTo(39, 62);
        path.lineTo(47, 62);
        path.lineTo(47, 55);
        path.quadraticBezierTo(41, 53, 40, 46);
        path.close();
        path.addPath(_cupHandle(false), Offset.zero);
        path.addPath(_cupHandle(true), Offset.zero);
      case AchievementKind.tenWorkouts:
      case AchievementKind.twentyFiveWorkouts:
        final count = kind == AchievementKind.tenWorkouts ? 3 : 4;
        for (var i = 0; i < count; i++) {
          final y = 34.0 + i * 8;
          path.addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(34 + i * 1.0, y, 32 - i * 2.0, 5),
              const Radius.circular(2),
            ),
          );
        }
      case AchievementKind.threeDayWeek:
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(32, 34, 36, 5),
            const Radius.circular(2),
          ),
        );
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(32, 39, 4, 24),
            const Radius.circular(1),
          ),
        );
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(64, 39, 4, 24),
            const Radius.circular(1),
          ),
        );
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(32, 60, 36, 4),
            const Radius.circular(1),
          ),
        );
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(39, 29, 4, 12),
            const Radius.circular(2),
          ),
        );
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(57, 29, 4, 12),
            const Radius.circular(2),
          ),
        );
        for (var i = 0; i < 3; i++) {
          path.addOval(
            Rect.fromCircle(center: Offset(41 + i * 9.0, 50), radius: 2.6),
          );
        }
      case AchievementKind.fourActiveWeeks:
        for (var i = 0; i < 4; i++) {
          final angle = -math.pi / 2 + i * math.pi / 2;
          final ring = Path()
            ..addArc(const Rect.fromLTWH(31, 29, 38, 38), angle + .12, 1.12);
          // Filled ring sections keep the glyph visible at small sizes.
          final inner = Path()
            ..addArc(const Rect.fromLTWH(36, 34, 28, 28), angle + 1.24, -1.12);
          ring.lineTo(
            50 + math.cos(angle + 1.24) * 14,
            48 + math.sin(angle + 1.24) * 14,
          );
          ring.addPath(inner, Offset.zero);
          ring.lineTo(
            50 + math.cos(angle + .12) * 19,
            48 + math.sin(angle + .12) * 19,
          );
          ring.close();
          path.addPath(ring, Offset.zero);
        }
        path.addOval(const Rect.fromLTWH(46.5, 44.5, 7, 7));
    }
    return path;
  }

  Path _cupHandle(bool right) {
    final path = Path()
      ..moveTo(38, 35)
      ..lineTo(30, 35)
      ..lineTo(30, 42)
      ..quadraticBezierTo(30, 51, 41, 52)
      ..lineTo(40, 48)
      ..quadraticBezierTo(34, 47, 34, 42)
      ..lineTo(34, 39)
      ..lineTo(39, 39)
      ..close();
    if (!right) return path;
    return path
        .transform(Matrix4.diagonal3Values(-1, 1, 1).storage)
        .shift(const Offset(100, 0));
  }

  @override
  bool shouldRepaint(covariant _EmblemPainter oldDelegate) =>
      kind != oldDelegate.kind ||
      earned != oldDelegate.earned ||
      highContrast != oldDelegate.highContrast;
}
