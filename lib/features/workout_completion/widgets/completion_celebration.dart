import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../models/workout_completion_report.dart';
import 'achievement_emblem.dart';

/// A single finite medal reveal. Backgrounding settles it; returning never
/// replays the celebration, and accessibility settings remove decorative motion.
class CompletionCelebration extends StatefulWidget {
  const CompletionCelebration({
    super.key,
    this.kind = AchievementKind.firstWorkout,
    this.size = 204,
  });

  final AchievementKind kind;
  final double size;

  @override
  State<CompletionCelebration> createState() => _CompletionCelebrationState();
}

class _CompletionCelebrationState extends State<CompletionCelebration>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _reveal;
  var _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.of(context);
    if (media.disableAnimations ||
        media.accessibleNavigation ||
        media.highContrast ||
        !TickerMode.valuesOf(context).enabled) {
      _started = true;
      _reveal.value = 1;
    } else if (!_started) {
      _started = true;
      _reveal.forward();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _reveal.value = 1;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _reveal,
          child: AchievementEmblem(kind: widget.kind, size: widget.size * .76),
          builder: (context, child) {
            final progress = _reveal.value;
            final arrival = Curves.easeOutQuart.transform(
              (progress / .65).clamp(0, 1),
            );
            return CustomPaint(
              painter: _CelebrationPainter(
                progress,
                MediaQuery.highContrastOf(context),
              ),
              child: Center(
                child: Transform.rotate(
                  angle: -.07 * (1 - arrival),
                  child: Transform.scale(
                    scale: .82 + .18 * arrival,
                    child: child,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _CelebrationPainter extends CustomPainter {
  const _CelebrationPainter(this.progress, this.highContrast);
  final double progress;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || highContrast) return;
    final center = size.center(Offset.zero);
    final radius = size.shortestSide;
    final energy = math.sin(progress * math.pi).clamp(0.0, 1.0);
    canvas.drawCircle(
      center,
      radius * .49,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AppColors.primary.withValues(alpha: .10 + .12 * energy),
            Colors.transparent,
          ],
        ).createShader(Offset.zero & size),
    );
    if (progress >= 1) return;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65
      ..color = AppColors.primary.withValues(alpha: .36 * energy);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * (.37 + .09 * progress)),
      -math.pi / 2 + progress * .3,
      math.pi * 1.55,
      false,
      stroke,
    );
    for (var i = 0; i < 16; i++) {
      final angle = i * math.pi / 8 + .12;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final distance =
          radius * (.34 + .15 * Curves.easeOutCubic.transform(progress));
      final origin = center + direction * distance;
      final length = radius * (i.isEven ? .024 : .014) * energy;
      canvas.drawLine(
        origin,
        origin + direction * length,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = i.isEven ? 1.4 : .9
          ..color = (i.isEven ? AppColors.primary : AppColors.platinum)
              .withValues(alpha: .75 * energy),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CelebrationPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      highContrast != oldDelegate.highContrast;
}
