import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../dashboard/widgets/bento_edge_glow.dart';
import '../models/app_tour_step.dart';
import '../models/app_tour_mode.dart';
import 'app_tour_preview.dart';

/// A modal coach card above the live tab, with no writes or navigation of its own.
class AppTourOverlay extends StatelessWidget {
  const AppTourOverlay({
    super.key,
    required this.step,
    this.targetRect,
    required this.onNext,
    required this.onBack,
    required this.onSkip,
    this.onRetry,
    this.busy = false,
    this.error,
    this.mode = AppTourMode.overview,
  });

  final int step;
  final Rect? targetRect;
  final VoidCallback onNext, onBack, onSkip;
  final VoidCallback? onRetry;
  final bool busy;
  final String? error;
  final AppTourMode mode;

  @override
  Widget build(BuildContext context) {
    final steps = appTourStepsFor(mode);
    final index = step.clamp(0, steps.length - 1);
    final guide = steps[index];
    final media = MediaQuery.of(context);
    final reduced = media.disableAnimations || media.accessibleNavigation;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      namesRoute: true,
      label: 'App tour',
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (!busy) onSkip();
          },
          const SingleActivator(LogicalKeyboardKey.arrowRight): () {
            if (!busy) onNext();
          },
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
            if (!busy && index > 0) onBack();
          },
        },
        child: FocusTraversalGroup(
          child: FocusScope(
            autofocus: true,
            child: Material(
              type: MaterialType.transparency,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ModalBarrier(
                    dismissible: false,
                    color: Colors.transparent,
                  ),
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _SpotlightPainter(
                        targetRect,
                        media.highContrast,
                      ),
                    ),
                  ),
                  SafeArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final localTarget = targetRect?.shift(
                          Offset(0, -media.padding.top),
                        );
                        final above =
                            localTarget != null &&
                            localTarget.center.dy < constraints.maxHeight * .45;
                        final top = above
                            ? math.max(16.0, localTarget.bottom + 12)
                            : 16.0;
                        final bottom = localTarget != null && !above
                            ? math.max(
                                16.0,
                                constraints.maxHeight - localTarget.top + 12,
                              )
                            : 20.0;
                        final available = math.max(
                          160.0,
                          constraints.maxHeight - top - bottom,
                        );
                        return Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            top.clamp(0, constraints.maxHeight * .45),
                            16,
                            bottom.clamp(0, constraints.maxHeight * .45),
                          ),
                          child: Align(
                            alignment: above
                                ? Alignment.topCenter
                                : Alignment.bottomCenter,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: 480,
                                maxHeight: available,
                              ),
                              child: _CoachCard(
                                index: index,
                                guide: guide,
                                count: steps.length,
                                reducedMotion: reduced,
                                busy: busy,
                                error: error,
                                onNext: onNext,
                                onBack: onBack,
                                onSkip: onSkip,
                                onRetry: onRetry,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoachCard extends StatelessWidget {
  const _CoachCard({
    required this.index,
    required this.guide,
    required this.count,
    required this.reducedMotion,
    required this.busy,
    required this.error,
    required this.onNext,
    required this.onBack,
    required this.onSkip,
    required this.onRetry,
  });
  final int index;
  final AppTourStep guide;
  final int count;
  final bool reducedMotion, busy;
  final String? error;
  final VoidCallback onNext, onBack, onSkip;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('tour-coach-card'),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: AppColors.primary.withValues(alpha: .5)),
    ),
    child: GlassCard(
      blur: true,
      repaintBoundary: true,
      border: false,
      borderRadius: 24,
      padding: EdgeInsets.zero,
      boxShadow: const [],
      backgroundColor: AppColors.background,
      surfacePainter: BentoEdgeGlowPainter(
        placement: BentoGlowPlacement.bottomCenter,
        color: AppColors.primary,
        intensity: MediaQuery.highContrastOf(context) ? 0 : .22,
        maxGlowHeight: 90,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 10, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'APP TOUR',
                    style: AppTypography.labelSmall.copyWith(
                      letterSpacing: 2,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                TextButton(
                  key: const ValueKey('tour-skip'),
                  onPressed: busy ? null : onSkip,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    foregroundColor: AppColors.textSecondary,
                  ),
                  child: const Text('Skip'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        '${index + 1} of $count',
                        style: AppTypography.monoSmall.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    Text(guide.section, style: AppTypography.bodySmall),
                  ],
                ),
                const SizedBox(height: 12),
                ExcludeSemantics(
                  child: Row(
                    children: [
                      for (var i = 0; i < count; i++) ...[
                        if (i > 0) const SizedBox(width: 5),
                        Expanded(
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: i <= index
                                  ? AppColors.primary
                                  : AppColors.steel,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (guide.isPreview ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3) ...[
                  const SizedBox(height: 10),
                  Text(
                    guide.isPreview
                        ? 'Scroll to see the example'
                        : 'Scroll to read more',
                    style: AppTypography.labelSmall,
                  ),
                ],
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              key: ValueKey('tour-body-$index'),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: AnimatedSwitcher(
                duration: reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: Column(
                  key: ValueKey(index),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(width: 1),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              guide.title,
                              style: AppTypography.displayMedium,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (guide.highlight != null) ...[
                      Text(
                        'HIGHLIGHT: ${guide.highlight}',
                        style: AppTypography.labelSmall.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(guide.body, style: AppTypography.bodyMedium),
                    if (guide.isPreview) ...[
                      const SizedBox(height: 20),
                      AppTourPreview(step: index, example: guide.example),
                    ],
                    if (error != null) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          error!,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.warning,
                          ),
                        ),
                      ),
                      if (onRetry != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            key: const ValueKey('tour-retry'),
                            onPressed: busy ? null : onRetry,
                            child: const Text('Retry'),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.subtleBorder),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final next = FilledButton.icon(
                  key: const ValueKey('tour-next'),
                  onPressed: busy ? null : onNext,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.primary,
                          ),
                        )
                      : Icon(
                          index == count - 1
                              ? Icons.check_rounded
                              : Icons.arrow_forward_rounded,
                          size: 19,
                        ),
                  label: Text(index == count - 1 ? 'Finish tour' : 'Next'),
                );
                final back = TextButton(
                  key: const ValueKey('tour-back'),
                  onPressed: busy || index == 0 ? null : onBack,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(64, 48),
                    foregroundColor: AppColors.textSecondary,
                  ),
                  child: const Text('Back'),
                );
                if (MediaQuery.textScalerOf(context).scale(14) > 21 ||
                    constraints.maxWidth < 245) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      next,
                      if (index > 0) ...[const SizedBox(height: 4), back],
                    ],
                  );
                }
                return Row(
                  children: [
                    back,
                    const SizedBox(width: 12),
                    Expanded(child: next),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter(this.target, this.highContrast);
  final Rect? target;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final viewport = Offset.zero & size;
    final visible = target?.intersect(viewport.deflate(3));
    final hole = visible != null && !visible.isEmpty
        ? RRect.fromRectAndRadius(visible, const Radius.circular(15))
        : null;
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(viewport);
    if (hole != null) path.addRRect(hole);
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: highContrast ? .88 : .76),
    );
    if (hole != null) {
      canvas.drawRRect(
        hole,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = highContrast ? AppColors.pureWhite : AppColors.primary,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) =>
      target != oldDelegate.target || highContrast != oldDelegate.highContrast;
}
