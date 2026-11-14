import 'dart:async';

import '../providers/rest_timer_provider.dart';
import '../../../state/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../providers/active_session_provider.dart';
import '../widgets/active_session_header.dart';
import '../widgets/exercise_picker_modal.dart';
import '../widgets/exercise_sequence_card.dart';
import '../widgets/floating_rest_timer_bar.dart';
import '../../dashboard/providers/workout_rotation_provider.dart';
import '../widgets/workout_summary_dialog.dart';
import '../../../services/workout_service.dart';
import '../../../core/utils/measurement_units.dart';
import '../../workout_completion/models/workout_completion_report.dart';
import '../../workout_completion/screens/workout_finish_screen.dart';
import '../../workout_completion/screens/workout_achievements_page.dart';
import '../../workout_completion/services/workout_achievement_service.dart';
import '../../workout_completion/services/completion_feedback_service.dart';
import '../../workout_story/screens/workout_story_screen.dart';

/// Active Workout Session screen — "Active Mode."
///
/// Features:
/// - True OLED black canvas (#000000) for maximum battery efficiency and focus
/// - Live ActiveSessionHeader with elapsed stopwatch and progress indicator
/// - Reorderable exercise sequence cards with inline accordion set logging
/// - Action bar for rapidly adding or replacing exercises
/// - Docked floating glass rest countdown timer bar with ±10s controls
class _DraftSaveStatus extends ConsumerWidget {
  const _DraftSaveStatus();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error =
        ref.watch(activeSessionProvider.select((s) => s.persistenceError)) ??
        ref.watch(restTimerProvider.select((s) => s.alertError));
    if (error == null) return const SizedBox.shrink();
    return MaterialBanner(
      content: Text(error),
      actions: [
        TextButton(
          onPressed: () {
            ref.read(activeSessionProvider.notifier).persistInBackground();
            ref.read(restTimerProvider.notifier).retryAlerts();
          },
          child: const Text('Retry'),
        ),
      ],
    );
  }
}

class WorkoutSessionScreen extends ConsumerStatefulWidget {
  const WorkoutSessionScreen({super.key});

  @override
  ConsumerState<WorkoutSessionScreen> createState() =>
      _WorkoutSessionScreenState();
}

class _WorkoutSessionScreenState extends ConsumerState<WorkoutSessionScreen> {
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final session = ref.read(activeSessionProvider);
      if (!session.isActive) {
        final rotation = ref.read(workoutRotationProvider);
        final day = rotation.selectedDay;
        final exercises = day.exercises
            .map(
              (e) => e.toActiveExerciseState(
                defaultRestSeconds:
                    ref.read(userProfileProvider)?.defaultRestSeconds ?? 90,
              ),
            )
            .toList();
        ref
            .read(activeSessionProvider.notifier)
            .startSession(
              splitName:
                  '${rotation.split.shortName} ● ${day.name.toUpperCase()}',
              initialExercises: exercises,
            );
      }
      if (ref.read(activeSessionProvider).exercises.isEmpty) {
        _openAddExerciseModal();
      }
    });
  }

  void _handleCancelWorkout() {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.onyx,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.steel),
        ),
        title: Text(
          'Cancel Workout?',
          style: AppTypography.headlineSmall.copyWith(
            color: AppColors.pureWhite,
          ),
        ),
        content: Text(
          'All sets logged in this workout session will be discarded.',
          style: AppTypography.bodyMedium.copyWith(color: AppColors.platinum),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'KEEP GOING',
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.platinum,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop(true);
              try {
                await ref.read(activeSessionProvider.notifier).discardSession();
                if (mounted) Navigator.of(context).maybePop();
              } catch (_) {
                // The session's persistence banner provides retry feedback.
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: AppColors.onyx,
            ),
            child: Text(
              'DISCARD',
              style: AppTypography.labelSmall.copyWith(
                color: AppColors.onyx,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleFinishWorkout() async {
    if (_finishing) return;
    _finishing = true;
    try {
      await _finishWorkout();
    } finally {
      _finishing = false;
    }
  }

  Future<void> _finishWorkout() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final notifier = ref.read(activeSessionProvider.notifier);
    final wasPaused = ref.read(activeSessionProvider).isPaused;
    if (!wasPaused) notifier.togglePause();
    final session = ref.read(activeSessionProvider);
    var createStory = false;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => WorkoutSummaryDialog(
        session: session,
        onStoryRequested: () => createStory = true,
        onConfirmedSave: () =>
            ref.read(activeSessionProvider.notifier).saveSession(),
      ),
    );
    if (saved != true &&
        mounted &&
        !wasPaused &&
        ref.read(activeSessionProvider).isActive) {
      notifier.togglePause();
    }
    if (saved == true && mounted) {
      final navigator = Navigator.of(context, rootNavigator: true);
      final workouts = ref.read(workoutServiceProvider);
      final cues = ref.read(completionFeedbackServiceProvider);
      final usePounds = ref.read(measurementUnitsProvider).imperialWeight;
      WorkoutCompletionReport? report;
      try {
        final workout = await workouts.fetchWorkout(session.workoutId);
        if (workout != null) {
          report = const WorkoutAchievementService().buildReport(
            workout: workout,
            history: workouts.readWorkouts(),
          );
        }
      } catch (_) {
        // Saving already succeeded. A summary read failure must never cause
        // another save or return to an active session that has been cleared.
      }
      if (!mounted) return;
      await Navigator.of(context).maybePop();
      final completed = report;
      if (completed == null && navigator.mounted) {
        ScaffoldMessenger.maybeOf(navigator.context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Workout saved. Open it in History to review it or create your story.',
            ),
          ),
        );
        return;
      }
      if (completed == null || !navigator.mounted) return;
      void feedback() => unawaited(
        cues
            .celebrate(
              workoutId: completed.workout.id,
              confirmedSaved: true,
              hasPersonalRecords: completed.hasPersonalRecords,
              hasNewAchievements: completed.newlyEarned.isNotEmpty,
            )
            .catchError((Object _) {}),
      );
      if (createStory) {
        feedback();
        await navigator
            .push<void>(
              MaterialPageRoute(
                builder: (_) => WorkoutStoryScreen(workout: completed.workout),
              ),
            )
            .whenComplete(cues.stop);
        return;
      }
      var openingStory = false;
      await navigator
          .push<void>(
            MaterialPageRoute(
              builder: (_) => WorkoutFinishScreen(
                report: completed,
                usePounds: usePounds,
                onFeedback: feedback,
                onDone: () => navigator.maybePop(),
                onViewAchievements: () => navigator.push<void>(
                  MaterialPageRoute(
                    builder: (_) => const WorkoutAchievementsPage(),
                  ),
                ),
                onCreateStory: () async {
                  if (openingStory || !navigator.mounted) return;
                  openingStory = true;
                  try {
                    await navigator.push<void>(
                      MaterialPageRoute(
                        builder: (_) =>
                            WorkoutStoryScreen(workout: completed.workout),
                      ),
                    );
                  } finally {
                    openingStory = false;
                  }
                },
              ),
            ),
          )
          .whenComplete(cues.stop);
    }
  }

  void _openAddExerciseModal() {
    final notifier = ref.read(activeSessionProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => ExercisePickerModal(
        multiSelect: true,
        onExerciseSelected: (newEx) {
          notifier.addExercise(newEx);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exercises = ref.watch(
      activeSessionProvider.select((s) => s.exercises),
    );
    final expandedExerciseId = ref.watch(
      activeSessionProvider.select((s) => s.expandedExerciseId),
    );
    final notifier = ref.read(activeSessionProvider.notifier);

    return Scaffold(
      backgroundColor: Colors.black, // True OLED black
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Stack(
            children: [
              // Main Scrollable Area
              Column(
                children: [
                  // Sticky Active Header with live stats and quick + Add action
                  ActiveSessionHeader(
                    compact: MediaQuery.viewInsetsOf(context).bottom > 0,
                    onFinishPressed: _handleFinishWorkout,
                    onCancelPressed: _handleCancelWorkout,
                    onMinimizePressed: () => Navigator.of(context).maybePop(),
                    onAddExercisePressed: _openAddExerciseModal,
                  ),
                  const _DraftSaveStatus(),

                  // Reorderable Exercise Sequence List — immediately visible with zero vertical buffer
                  Expanded(
                    child: exercises.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'No exercises in workout.\nTap "+ ADD EXERCISE" below.',
                                  style: AppTypography.bodyMedium.copyWith(
                                    color: AppColors.platinum,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 16),
                                FilledButton.icon(
                                  onPressed: _openAddExerciseModal,
                                  icon: const Icon(
                                    Icons.add_rounded,
                                    size: 16,
                                    color: AppColors.onPrimary,
                                  ),
                                  label: Text(
                                    'ADD EXERCISE',
                                    style: AppTypography.bodySmall.copyWith(
                                      fontSize: 12.0,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.onPrimary,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: AppColors.onPrimary,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 10,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ReorderableListView.builder(
                            padding: EdgeInsets.only(
                              top: 8,
                              bottom:
                                  180 + MediaQuery.paddingOf(context).bottom,
                            ),
                            physics: const BouncingScrollPhysics(),
                            itemCount: exercises.length,
                            // ignore: deprecated_member_use
                            onReorder: notifier.reorderExercises,
                            footer: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                32,
                              ),
                              child: OutlinedButton.icon(
                                onPressed: _openAddExerciseModal,
                                icon: const Icon(
                                  Icons.add_rounded,
                                  size: 18,
                                  color: AppColors.pureWhite,
                                ),
                                label: Text(
                                  'ADD EXERCISE',
                                  style: AppTypography.bodySmall.copyWith(
                                    fontSize: 12.0,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.pureWhite,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(
                                    color: AppColors.steel,
                                    width: 1.2,
                                  ),
                                  backgroundColor: AppColors.charcoal
                                      .withValues(alpha: 0.6),
                                  foregroundColor: AppColors.pureWhite,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            itemBuilder: (context, index) {
                              final exercise = exercises[index];
                              final isExpanded =
                                  expandedExerciseId == exercise.exerciseId;
                              final isSuperset =
                                  exercise.supersetGroupId != null;
                              final hasPrevSuperset =
                                  isSuperset &&
                                  index > 0 &&
                                  exercises[index - 1].supersetGroupId ==
                                      exercise.supersetGroupId;

                              return ExerciseSequenceCard(
                                key: ValueKey(exercise.exerciseId),
                                exercise: exercise,
                                index: index,
                                isExpanded: isExpanded,
                                isLinkedWithPrevious: hasPrevSuperset,
                                onToggleExpand: () {
                                  notifier.toggleExerciseExpand(
                                    exercise.exerciseId,
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),

              // Docked Floating Rest Timer Bar at Bottom
              // Leave the numeric fields usable while the keyboard is open.
              // Countdown state and background alerts continue in the provider.
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: FloatingRestTimerBar(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
