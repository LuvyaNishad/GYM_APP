import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/constants/app_constants.dart';
import 'package:leon/core/providers/local_date_provider.dart';
import 'package:leon/core/theme/app_colors.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/dashboard/providers/dashboard_provider.dart';
import 'package:leon/features/dashboard/providers/home_workout_view_provider.dart';
import 'package:leon/features/dashboard/providers/workout_rotation_provider.dart';
import 'package:leon/features/dashboard/widgets/retractable_calendar_header.dart';
import 'package:leon/features/dashboard/widgets/bento_edge_glow.dart';
import 'package:leon/features/history/providers/history_provider.dart';
import 'package:leon/features/workout_builder/models/split_model.dart';
import 'package:leon/features/workout_builder/models/training_schedule.dart';
import 'package:leon/features/workout_builder/providers/splits_provider.dart';
import 'package:leon/models/workout_model.dart';
import 'package:leon/services/hive_service.dart';
import '../../helpers/memory_hive_service.dart';

const recoverySplit = TrainingSplitModel(
  id: 'recovery',
  name: 'Recovery split',
  shortName: 'REC',
  daysPerWeek: 2,
  description: '',
  plannedMuscleSets: {},
  workouts: [
    SplitWorkoutDay(id: 'push', name: 'Push', targetMuscles: ['Chest']),
    SplitWorkoutDay(
      id: 'rest',
      name: 'Recovery',
      targetMuscles: [],
      isRestDay: true,
    ),
    SplitWorkoutDay(id: 'pull', name: 'Pull', targetMuscles: ['Back']),
  ],
);

const pplSplit = TrainingSplitModel(
  id: 'custom_ppl',
  name: 'My PPL',
  shortName: 'MY PPL',
  daysPerWeek: 5,
  description: '',
  plannedMuscleSets: {},
  workouts: [
    SplitWorkoutDay(id: 'push', name: 'Push', targetMuscles: ['Chest']),
    SplitWorkoutDay(id: 'pull', name: 'Pull', targetMuscles: ['Back']),
    SplitWorkoutDay(id: 'legs', name: 'Legs', targetMuscles: ['Legs']),
    SplitWorkoutDay(
      id: 'rest',
      name: 'Recovery',
      targetMuscles: [],
      isRestDay: true,
    ),
  ],
);

class _PplSplits extends SplitsNotifier {
  @override
  SplitsState build() => SplitsState(
    splits: [pplSplit],
    activeSplitId: pplSplit.id,
    loggedVolume: {},
    // Reproduce the old calendar incorrectly starting at Push on October 28.
    schedules: [TrainingSchedule.fromSplit(pplSplit, DateTime(2026, 10, 28))],
  );
}

class _History extends HistoryWorkoutsNotifier {
  _History(this.workouts);
  final List<WorkoutModel> workouts;
  @override
  List<WorkoutModel> build() => workouts;
}

Finder dayTile(DateTime date) => find.byKey(
  ValueKey(
    'activity-day-${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
  ),
);
Color? dayColor(WidgetTester tester, DateTime date) => tester
    .widgetList<CustomPaint>(
      find.descendant(of: dayTile(date), matching: find.byType(CustomPaint)),
    )
    .map((w) => w.painter)
    .whereType<BentoEdgeGlowPainter>()
    .firstOrNull
    ?.color;
Color? dayBorder(WidgetTester tester, DateTime date) =>
    ((tester.widget<AnimatedContainer>(dayTile(date)).foregroundDecoration
                    as BoxDecoration)
                .border
            as Border)
        .top
        .color;

void main() {
  test(
    'October 29 Legs aligns Home and calendar; recovery expires at midnight',
    () async {
      var today = DateTime(2026, 10, 30);
      final legs = WorkoutModel(
        id: 'legs',
        userId: 'guest',
        name: 'MY PPL · Legs',
        date: DateTime(2026, 10, 29, 20),
        trainingPlan: {'splitId': pplSplit.id, 'dayId': 'legs'},
      );
      final hive = MemoryHiveService();
      final pull = WorkoutModel(
        id: 'pull',
        userId: 'guest',
        name: 'MY PPL · Pull',
        date: DateTime(2026, 10, 28, 20),
      );
      // Mutation checks must reload the same records from actual storage.
      for (final workout in [pull, legs]) {
        await hive.put(
          AppConstants.hiveBoxWorkouts,
          workout.id,
          workout.toJson(),
        );
      }
      final c = ProviderContainer(
        overrides: [
          hiveServiceProvider.overrideWithValue(hive),
          localDateProvider.overrideWith((ref) => today),
          splitsProvider.overrideWith(_PplSplits.new),
          historyWorkoutsProvider.overrideWith(() => _History([pull, legs])),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(homeWorkoutViewProvider).day!.id, 'rest');
      expect(
        c.read(scheduledWorkoutDatesProvider),
        contains(DateTime(2026, 10, 29)),
      );
      expect(c.read(scheduledWorkoutDatesProvider), isNot(contains(today)));
      expect(
        c.read(scheduledWorkoutDatesProvider),
        contains(DateTime(2026, 10, 31)),
      );

      c
          .read(selectedCalendarDateProvider.notifier)
          .select(DateTime(2026, 10, 29));
      expect(c.read(homeWorkoutViewProvider).logged.single, legs);
      c.read(selectedCalendarDateProvider.notifier).clear();
      c.read(workoutRotationProvider.notifier).selectDayByIndex(1);
      today = DateTime(2026, 10, 31);
      c.invalidate(localDateProvider);
      expect(c.read(homeWorkoutViewProvider).day!.id, 'push');
      expect(c.read(workoutRotationProvider).isManuallyOverridden, isFalse);
      expect(
        c.read(scheduledWorkoutDatesProvider),
        isNot(contains(DateTime(2026, 10, 30))),
      );
      c
          .read(selectedCalendarDateProvider.notifier)
          .select(DateTime(2026, 10, 30));
      expect(c.read(homeWorkoutViewProvider).day!.isRestDay, isTrue);

      // An edited/backdated session changes both surfaces immediately.
      await c
          .read(historyWorkoutsProvider.notifier)
          .updateWorkout(legs.copyWith(date: DateTime(2026, 10, 30, 20)));
      c.read(selectedCalendarDateProvider.notifier).clear();
      expect(c.read(homeWorkoutViewProvider).day!.id, 'rest');
      expect(c.read(scheduledWorkoutDatesProvider), isNot(contains(today)));
      await c.read(historyWorkoutsProvider.notifier).deleteWorkout('legs');
      expect(c.read(homeWorkoutViewProvider).day!.id, 'legs');
      expect(c.read(scheduledWorkoutDatesProvider), contains(today));
    },
  );

  test('legacy middle-dot Pull log anchors the correct first day', () {
    final schedule = TrainingSchedule.fromLegacy(pplSplit, [
      WorkoutModel(
        id: 'pull',
        userId: 'guest',
        name: 'MY PPL · Pull',
        date: DateTime(2026, 10, 28, 20),
      ),
    ], DateTime(2026, 10, 30));
    expect(schedule.startIndex, 1);
    expect(schedule.isTrainingDay(DateTime(2026, 10, 30)), isFalse);
  });

  test(
    'A schedule starting on the 28th never schedules the 26th or 27th and preserves recovery',
    () {
      final schedule = TrainingSchedule.fromSplit(
        recoverySplit,
        DateTime(2026, 10, 28, 18),
      );
      expect(schedule.isTrainingDay(DateTime(2026, 10, 26)), isFalse);
      expect(schedule.isTrainingDay(DateTime(2026, 10, 27)), isFalse);
      expect(schedule.isTrainingDay(DateTime(2026, 10, 28)), isTrue);
      expect(schedule.isTrainingDay(DateTime(2026, 10, 29)), isFalse);
      expect(schedule.isTrainingDay(DateTime(2026, 10, 30)), isTrue);
    },
  );

  test(
    'Workout-only plans include rest days from the weekly target; switches preserve past dates',
    () {
      final weekly = recoverySplit.copyWith(
        id: 'weekly',
        daysPerWeek: 5,
        workouts: [recoverySplit.workouts.first],
      );
      final started = TrainingSchedule.fromSplit(
        weekly,
        DateTime(2026, 10, 28),
      );
      expect(started.isTrainingDay(DateTime(2026, 11, 1)), isTrue);
      expect(started.isTrainingDay(DateTime(2026, 11, 2)), isFalse);
      expect(started.isTrainingDay(DateTime(2026, 11, 3)), isFalse);
      final timeline = startTrainingSchedule(
        [started],
        recoverySplit,
        DateTime(2026, 11, 4),
      );
      final saved = TrainingSchedule.decode(TrainingSchedule.encode(timeline));
      expect(isScheduledTrainingDay(saved, DateTime(2026, 11, 2)), isFalse);
      expect(isScheduledTrainingDay(saved, DateTime(2026, 11, 4)), isTrue);
      expect(isScheduledTrainingDay(saved, DateTime(2026, 11, 5)), isFalse);
    },
  );

  testWidgets(
    'Legacy start is migrated from actual history and survives restart and split switches',
    (tester) async {
      final now = scheduleDate(DateTime.now());
      final started = DateTime(now.year, now.month, now.day - 1);
      final store = MemoryHiveService();
      final container = ProviderContainer(
        overrides: [
          hiveServiceProvider.overrideWithValue(store),
          localDateProvider.overrideWithValue(now),
          historyWorkoutsProvider.overrideWith(
            () => _History([
              WorkoutModel(
                id: 'first',
                userId: 'local',
                name: 'Push Day A',
                date: started,
              ),
            ]),
          ),
        ],
      );
      final initial = container.read(splitsProvider);
      expect(initial.schedules.single.startedOn, started);
      expect(store.settings[AppConstants.settingTrainingSchedules], isNotNull);
      expect(
        isScheduledTrainingDay(
          initial.schedules,
          DateTime(started.year, started.month, started.day - 1),
        ),
        isFalse,
      );
      final weekly = container.read(scheduledWorkoutDatesProvider);
      for (final day in weekly) {
        expect(day.isBefore(started), isFalse);
      }
      await container
          .read(splitsProvider.notifier)
          .switchActiveSplit('split_upper_lower');
      final switched = container.read(splitsProvider);
      expect(switched.schedules.first.startedOn, started);
      expect(switched.schedules.last.startedOn, now);
      container.dispose();
      final restored = ProviderContainer(
        overrides: [
          hiveServiceProvider.overrideWithValue(store),
          historyWorkoutsProvider.overrideWith(() => _History([])),
        ],
      );
      expect(restored.read(splitsProvider).schedules.first.startedOn, started);
      expect(restored.read(splitsProvider).activeSplitId, 'split_upper_lower');
      restored.dispose();
      await tester.pump();
    },
  );

  testWidgets(
    'Only missed scheduled past days are red; rest and before-start stay neutral',
    (tester) async {
      final today = scheduleDate(DateTime.now());
      final monday = DateTime(
        today.year,
        today.month,
        today.day - today.weekday + 1,
      );
      DateTime at(int day) =>
          DateTime(monday.year, monday.month, monday.day + day);
      // Display last week: completed Monday, rest Tuesday, missed Wednesday,
      // and unscheduled Thursday-Sunday. Selecting an unscheduled day remains amber.
      final previousMonday = DateTime(
        monday.year,
        monday.month,
        monday.day - 7,
      );
      DateTime previous(int day) => DateTime(
        previousMonday.year,
        previousMonday.month,
        previousMonday.day + day,
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: RetractableCalendarHeader(
                userName: 'Leon',
                selectedDate: previous(6),
                loggedWorkoutDates: {previous(0)},
                scheduledWorkoutDates: {previous(0), previous(2), previous(3)},
                pausedWorkoutDates: {previous(3)},
              ),
            ),
          ),
        ),
      );
      expect(dayColor(tester, previous(0)), AppColors.activitySteps);
      expect(dayColor(tester, previous(1)), isNull);
      expect(dayColor(tester, previous(2)), AppColors.activityMissed);
      expect(dayColor(tester, previous(3)), isNull);
      expect(dayColor(tester, previous(6)), isNull);
      expect(dayBorder(tester, previous(6)), AppColors.warning);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: RetractableCalendarHeader(
                userName: 'Leon',
                selectedDate: today,
                scheduledWorkoutDates: {today, at(6)},
              ),
            ),
          ),
        ),
      );
      expect(dayColor(tester, today), isNull);
      expect(dayBorder(tester, today), AppColors.warning);
      if (at(6).isAfter(today)) {
        expect(dayColor(tester, at(6)), isNull);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
