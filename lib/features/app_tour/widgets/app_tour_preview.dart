import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../models/app_tour_step.dart';
import 'app_tour_detailed_example.dart';
import '../../workout_completion/models/workout_completion_report.dart';
import '../../workout_completion/widgets/achievement_emblem.dart';

/// Illustrations only: no workout, media, timer or feedback providers are read.
class AppTourPreview extends StatelessWidget {
  const AppTourPreview({super.key, required this.step, this.example});
  final int step;
  final AppTourExample? example;

  @override
  Widget build(BuildContext context) => Semantics(
    key: ValueKey('app-tour-preview-$step'),
    container: true,
    label: 'Read-only example. No workout data is created.',
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.background,
          border: Border.all(color: AppColors.subtleBorder),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 7,
                runSpacing: 4,
                children: [
                  const Icon(
                    Icons.visibility_outlined,
                    size: 15,
                    color: AppColors.primary,
                  ),
                  Text(
                    'EXAMPLE · READ ONLY',
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              if (example != null)
                AppTourDetailedExample(example: example!)
              else if (step == 2)
                const _LoggingExample()
              else
                const _SharingExample(),
              const SizedBox(height: 12),
              const Text(
                'Explore these tools after the tour.',
                style: AppTypography.bodySmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _LoggingExample extends StatelessWidget {
  const _LoggingExample();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Record each working set', style: AppTypography.headlineSmall),
      const SizedBox(height: 12),
      DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.selectedSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              const Text('Set 1', style: AppTypography.monoSmall),
              const Text('40 kg × 10', style: AppTypography.monoSmall),
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.primary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 13),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: const [
          _ToolLabel(icon: Icons.timer_outlined, label: 'Rest'),
          _ToolLabel(icon: Icons.fitness_center_rounded, label: 'Plates'),
          _ToolLabel(icon: Icons.speed_rounded, label: 'Effort / RPE'),
          _ToolLabel(icon: Icons.graphic_eq_rounded, label: 'Tempo'),
        ],
      ),
    ],
  );
}

class _SharingExample extends StatelessWidget {
  const _SharingExample();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const AchievementEmblem(
            kind: AchievementKind.firstPersonalBest,
            size: 54,
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Workout complete', style: AppTypography.headlineSmall),
                SizedBox(height: 5),
                Text(
                  'Your summary and earned milestones.',
                  style: AppTypography.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width:
                56.0 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.5),
            constraints: const BoxConstraints(minHeight: 86),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: .5),
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.selectedSurface, AppColors.background],
              ),
            ),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 26,
                  color: AppColors.primary,
                ),
                SizedBox(height: 8),
                Text('PNG', style: AppTypography.labelSmall),
              ],
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Create a story', style: AppTypography.headlineSmall),
                SizedBox(height: 5),
                Text(
                  'Choose a template, add a photo and export your design.',
                  style: AppTypography.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    ],
  );
}

class _ToolLabel extends StatelessWidget {
  const _ToolLabel({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppColors.steel),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: AppTypography.labelSmall)),
        ],
      ),
    ),
  );
}
