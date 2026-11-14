import '../../../state/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/raised_button_surface.dart';
import '../../../models/split_model.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/immediate_press_feedback.dart';
import '../../workout_session/providers/active_session_provider.dart';
import '../providers/home_workout_view_provider.dart';
import '../providers/workout_rotation_provider.dart';
import 'bento_edge_glow.dart';
import 'workout_detail_sheet.dart';
import 'training_pause_sheet.dart';
import '../../history/providers/history_provider.dart';
import '../../app_tour/widgets/app_tour_anchor.dart';
import '../../app_tour/models/app_tour_step.dart';

class DailyWorkoutBentoCard extends ConsumerWidget {
  const DailyWorkoutBentoCard({
    super.key,
    this.activeSplit,
    this.muscleGroups = const [],
    this.exerciseCount = 0,
    this.estimatedMinutes = 0,
    this.targetRpe = '',
    this.onStartWorkout,
    this.onTap,
    this.useCalendarDate = true,
    this.compact = false,
  });
  final SplitModel? activeSplit;
  final List<String> muscleGroups;
  final int exerciseCount;
  final int estimatedMinutes;
  final String targetRpe;
  final VoidCallback? onStartWorkout;
  final VoidCallback? onTap;
  final bool useCalendarDate;
  final bool compact;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final view = ref.watch(homeWorkoutViewProvider);
    final rotation = ref.watch(workoutRotationProvider);
    final active = ref.watch(
      activeSessionProvider.select(
        (s) => (s.isActive, s.splitName, s.completedSetCount, s.totalSetCount),
      ),
    );
    final day = useCalendarDate ? view.day : rotation.selectedDay;
    final showActive = active.$1 && (!useCalendarDate || view.isToday);
    final past = useCalendarDate && view.isPast;
    final paused = useCalendarDate ? view.isPaused : rotation.isTrainingPaused;
    // Keep Workouts' Active Plan as its single lit focal point. Historical,
    // recovery and paused Home cards retain the same surface with a neutral rim.
    final lightWorkout =
        useCalendarDate &&
        !MediaQuery.highContrastOf(context) &&
        (showActive || (!past && !paused && day != null && !day.isRestDay));
    final surface = BentoEdgeGlowPainter(
      placement: BentoGlowPlacement.bottomCenter,
      color: colors.primary,
      intensity: lightWorkout ? .28 : 0,
      heightFraction: .5,
      maxGlowHeight: 80,
      preserveColor: true,
    );
    final buttonStyle =
        FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: colors.onPrimary,
        ).copyWith(
          backgroundBuilder: plainButtonBackground,
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return colors.onSurface.withValues(alpha: .12);
            }
            return states.contains(WidgetState.pressed)
                ? Color.alphaBlend(
                    Colors.black.withValues(alpha: .12),
                    colors.primary,
                  )
                : colors.primary;
          }),
          // Match ImmediatePressFeedback on the first pointer frame.
          animationDuration: Duration.zero,
          elevation: const WidgetStatePropertyAll(0),
          shadowColor: const WidgetStatePropertyAll(Colors.transparent),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        );
    if (paused && !showActive && view.logged.isEmpty) {
      return GlassCard(
        sharedBackdrop: true,
        repaintBoundary: true,
        blur: true,
        border: false,
        gradient: const LinearGradient(
          colors: [AppColors.background, AppColors.background],
        ),
        surfacePainter: surface,
        boxShadow: const [],
        padding: EdgeInsets.all(compact ? 12 : 16),
        onTap: () => showTrainingPauseSheet(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.pause_circle_outline_rounded,
                  size: 20,
                  color: AppColors.platinum,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'TRAINING BREAK',
                    style: AppTypography.monoSmall.copyWith(
                      color: AppColors.platinum,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.platinum,
                ),
              ],
            ),
            SizedBox(height: compact ? 6 : 12),
            Text(
              'Training paused',
              style: AppTypography.headlineSmall.copyWith(
                fontSize: compact ? 20 : 22,
                letterSpacing: 1.5,
                height: 1.2,
              ),
            ),
            SizedBox(height: compact ? 4 : 8),
            Text(
              past
                  ? 'Training was paused on this date. This day does not count as a missed workout.'
                  : compact
                  ? (rotation.resumeOn == null
                        ? 'Your next workout stays queued.'
                        : 'Return: ${MaterialLocalizations.of(context).formatMediumDate(rotation.resumeOn!)}')
                  : rotation.resumeOn == null
                  ? 'Take the time you need. Your next workout stays queued until you resume.'
                  : 'Return date: ${MaterialLocalizations.of(context).formatFullDate(rotation.resumeOn!)}. You can extend your break or resume earlier.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.platinum,
                fontSize: compact ? 12 : 14,
              ),
            ),
            SizedBox(height: compact ? 10 : 16),
            ImmediatePressFeedback(
              builder: (context, statesController) => FilledButton.icon(
                statesController: statesController,
                onPressed: past
                    ? () => ref
                          .read(selectedCalendarDateProvider.notifier)
                          .clear()
                    : () => showTrainingPauseSheet(context),
                icon: Icon(
                  past ? Icons.today_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(past ? 'BACK TO TODAY' : 'RESUME TRAINING'),
                style: buttonStyle,
              ),
            ),
          ],
        ),
      );
    }
    final pastRecovery = past && view.logged.isEmpty && day?.isRestDay == true;
    final title = showActive
        ? active.$2
        : pastRecovery
        ? day!.name
        : past
        ? (view.logged.isEmpty
              ? 'No workout logged'
              : '${view.logged.length} workout${view.logged.length == 1 ? '' : 's'} logged')
        : day?.name ?? 'Rest day';
    final dateLabel = MaterialLocalizations.of(
      context,
    ).formatMediumDate(view.date);
    void details() {
      if (onTap != null) {
        onTap!();
        return;
      }
      showWorkoutDetailSheet(
        context,
        initialDay: day,
        date: useCalendarDate ? view.date : DateTime.now(),
        loggedWorkouts: past ? view.logged : const [],
      );
    }

    void start() {
      if (rotation.isTrainingPaused && !active.$1) {
        showTrainingPauseSheet(context);
        return;
      }
      if (onStartWorkout != null) {
        onStartWorkout!();
        return;
      }
      if (active.$1) {
        context.push(AppConstants.routeWorkoutSession);
        return;
      }
      if (day == null || day.isRestDay) {
        details();
        return;
      }
      ref
          .read(activeSessionProvider.notifier)
          .startSession(
            splitName: '${rotation.split.shortName} · ${day.name}',
            initialExercises: day.exercises
                .map(
                  (e) => e.toActiveExerciseState(
                    defaultRestSeconds:
                        ref.read(userProfileProvider)?.defaultRestSeconds ?? 90,
                  ),
                )
                .toList(),
          );
      context.push(AppConstants.routeWorkoutSession);
    }

    return GlassCard(
      sharedBackdrop: true,
      repaintBoundary: true,
      padding: EdgeInsets.all(compact ? 12 : 16),
      border: false,
      blur: true,
      gradient: const LinearGradient(
        colors: [AppColors.background, AppColors.background],
      ),
      surfacePainter: surface,
      boxShadow: const [],
      onTap: details,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                showActive
                    ? Icons.play_circle_outline_rounded
                    : past
                    ? Icons.history_rounded
                    : Icons.fitness_center_rounded,
                size: 18,
                color: showActive ? colors.primary : AppColors.platinum,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  showActive
                      ? 'WORKOUT IN PROGRESS'
                      : (!useCalendarDate || view.isToday)
                      ? (day?.isRestDay == true
                            ? 'RECOVERY DAY'
                            : 'NEXT WORKOUT')
                      : dateLabel.toUpperCase(),
                  style: AppTypography.monoSmall.copyWith(
                    color: AppColors.platinum,
                    fontSize: compact ? 11 : 13,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.platinum,
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 10),
          Text(
            title,
            maxLines: compact ? 1 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            style: AppTypography.headlineSmall.copyWith(
              fontSize: compact ? 20 : 22,
              letterSpacing: 1.5,
              height: 1.2,
            ),
          ),
          SizedBox(height: compact ? 4 : 6),
          Text(
            showActive
                ? '${active.$3} of ${active.$4} sets logged'
                : pastRecovery
                ? 'Scheduled recovery after your previous workout.'
                : past
                ? (view.logged.isEmpty
                      ? 'No session was recorded for this date.'
                      : view.logged.map((w) => w.name).join(' · '))
                : day == null || day.isRestDay
                ? 'Take time to recover, or choose another workout.'
                : '${day.exercises.length} exercises · ${day.totalSets} sets · ~${day.estimatedDurationMinutes} min',
            maxLines: compact ? 2 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.platinum,
              fontSize: compact ? 12 : 14,
            ),
          ),
          if (!compact &&
              !past &&
              !showActive &&
              day != null &&
              day.exercises.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              day.exercises.take(3).map((e) => e.exerciseName).join('  /  '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.platinum,
                height: 1.4,
              ),
            ),
          ],
          if (useCalendarDate && !view.isToday && !past) ...[
            const SizedBox(height: 8),
            Text(
              'Rotation preview · starting logs a workout today.',
              style: AppTypography.bodySmall.copyWith(color: AppColors.warning),
            ),
          ],
          SizedBox(height: compact ? 10 : 14),
          if (!past)
            KeyedSubtree(
              key: useCalendarDate
                  ? ref
                        .watch(appTourTargetsProvider)
                        .keyFor(AppTourTarget.startWorkout)
                  : null,
              child: ImmediatePressFeedback(
                builder: (context, statesController) => FilledButton.icon(
                  statesController: statesController,
                  onPressed: start,
                  icon: Icon(
                    active.$1
                        ? Icons.play_arrow_rounded
                        : Icons.fitness_center_rounded,
                    size: 19,
                  ),
                  label: Text(
                    active.$1
                        ? 'RESUME WORKOUT'
                        : day?.isRestDay == true
                        ? 'VIEW PLAN'
                        : 'START WORKOUT',
                  ),
                  style: buttonStyle,
                ),
              ),
            )
          else if (view.logged.isNotEmpty)
            OutlinedButton(
              onPressed: details,
              child: const Text('VIEW WORKOUTS'),
            ),
          if (!compact && (!useCalendarDate || view.isToday) && !showActive)
            TextButton.icon(
              onPressed: () => showTrainingPauseSheet(context),
              icon: const Icon(Icons.pause_rounded, size: 18),
              label: Text(
                rotation.isTrainingPaused
                    ? 'MANAGE TRAINING PAUSE'
                    : 'PAUSE TRAINING',
              ),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.platinum,
                minimumSize: const Size.fromHeight(44),
              ),
            ),
          if (useCalendarDate &&
              view.isToday &&
              view.logged.isNotEmpty &&
              !showActive)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '${view.logged.length} workout${view.logged.length == 1 ? '' : 's'} completed today',
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.platinum,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
