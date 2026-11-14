import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../dashboard/widgets/bento_edge_glow.dart';
import '../models/workout_completion_report.dart';
import '../widgets/achievement_emblem.dart';

/// Earned dates and progress are derived from the current saved history, so
/// editing or deleting a workout cannot leave stale rewards behind.
class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key, required this.achievements});

  final List<WorkoutAchievement> achievements;

  @override
  Widget build(BuildContext context) {
    final earned = achievements.where((badge) => badge.isEarned).length;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 23;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Achievements')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1024),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Built one workout at a time.',
                    style: AppTypography.displayMedium.copyWith(
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 5,
                    children: [
                      Text(
                        '$earned / ${achievements.length}',
                        style: AppTypography.monoMedium.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                      const Text(
                        'badges earned',
                        style: AppTypography.bodyMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Milestones come from your saved workouts. Training weeks include rest days; active weeks do not need to be consecutive.',
                    style: AppTypography.bodySmall,
                  ),
                  const SizedBox(height: 26),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = largeText || constraints.maxWidth < 520
                          ? 1
                          : constraints.maxWidth < 850
                          ? 2
                          : 3;
                      final width =
                          (constraints.maxWidth - (columns - 1) * 14) / columns;
                      return Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: [
                          for (final badge in achievements)
                            SizedBox(
                              width: width,
                              child: _AchievementCard(badge: badge),
                            ),
                        ],
                      );
                    },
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

class _AchievementCard extends StatelessWidget {
  const _AchievementCard({required this.badge});
  final WorkoutAchievement badge;

  String get _progressUnit => switch (badge.kind) {
    AchievementKind.firstWorkout ||
    AchievementKind.tenWorkouts ||
    AchievementKind.twentyFiveWorkouts => 'workouts',
    AchievementKind.firstPersonalBest => 'personal best',
    AchievementKind.threeDayWeek => 'training days in a week',
    AchievementKind.fourActiveWeeks => 'active weeks',
  };

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: GlassCard(
      blur: true,
      border: false,
      boxShadow: const [],
      backgroundColor: AppColors.background,
      padding: const EdgeInsets.all(18),
      surfacePainter: BentoEdgeGlowPainter(
        placement: BentoGlowPlacement.bottomCenter,
        color: badge.isEarned ? AppColors.primary : AppColors.platinum,
        intensity: MediaQuery.highContrastOf(context)
            ? 0
            : badge.isEarned
            ? .3
            : .1,
        maxGlowHeight: 72,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AchievementEmblem(
                kind: badge.kind,
                size: 72,
                earned: badge.isEarned,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      badge.title,
                      style: AppTypography.headlineSmall.copyWith(
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      badge.isEarned ? 'Earned' : 'In progress',
                      style: AppTypography.bodySmall.copyWith(
                        color: badge.isEarned
                            ? AppColors.primary
                            : AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(badge.description, style: AppTypography.bodySmall),
          const SizedBox(height: 16),
          if (badge.isEarned)
            Text(_earnedDate(badge.earnedAt!), style: AppTypography.monoSmall)
          else ...[
            LinearProgressIndicator(
              value: badge.progressFraction,
              minHeight: 4,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: AppColors.steel,
              color: AppColors.primary,
            ),
            const SizedBox(height: 9),
            Text(
              '${badge.progress} / ${badge.target} $_progressUnit',
              style: AppTypography.bodySmall,
            ),
          ],
        ],
      ),
    ),
  );
}

String _earnedDate(DateTime date) {
  final local = date.toLocal();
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
  return 'Earned ${local.day} ${months[local.month - 1]} ${local.year}';
}
