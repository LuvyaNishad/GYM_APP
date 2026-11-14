import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/providers/local_date_provider.dart';
import 'package:leon/features/history/providers/history_provider.dart';
import 'package:leon/features/workout_completion/models/workout_completion_report.dart';
import 'package:leon/features/workout_completion/providers/workout_achievement_provider.dart';
import 'package:leon/features/workout_completion/services/workout_achievement_service.dart';
import 'package:leon/models/workout_model.dart';
import 'package:leon/services/hive_service.dart';
import 'package:leon/services/workout_service.dart';

const _service = WorkoutAchievementService();
final _now = DateTime(2026, 12, 31);

WorkoutModel _workout(
  String id,
  DateTime date, {
  String userId = 'owner',
  List<WorkoutSet>? sets,
  bool exerciseWarmup = false,
  String exerciseId = 'row',
}) => WorkoutModel(
  id: id,
  userId: userId,
  name: 'Pull day',
  date: date,
  totalVolumeKg: 999999,
  exercises: [
    WorkoutExercise(
      exerciseId: exerciseId,
      exerciseName: 'Dumbbell row',
      muscleGroup: 'Back',
      isWarmup: exerciseWarmup,
      sets: sets ?? const [WorkoutSet(weightKg: 50, reps: 8)],
    ),
  ],
);

WorkoutAchievement _badge(
  Iterable<WorkoutModel> history,
  AchievementKind kind, {
  String? userId,
}) => _service
    .evaluate(history: history, now: _now, userId: userId)
    .firstWhere((badge) => badge.kind == kind);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('first workout is a baseline, ignoring fabricated draft PR flags', () {
    final first = _workout(
      'first',
      DateTime(2026, 11, 2),
      sets: const [WorkoutSet(weightKg: 50, reps: 8, isPr: true)],
    );
    final report = _service.buildReport(
      workout: first,
      history: [first],
      now: _now,
    );
    expect(report.records, isEmpty);
    expect(report.personalRecordCount, 0);
    expect(report.newlyEarned.map((badge) => badge.kind), [
      AchievementKind.firstWorkout,
    ]);
    expect(
      _badge([first], AchievementKind.firstPersonalBest).isEarned,
      isFalse,
    );
  });

  test('weight and estimated strength records show actual previous values', () {
    final previous = _workout('old', DateTime(2026, 11, 2));
    final saved = _workout(
      'new',
      DateTime(2026, 11, 3),
      sets: const [WorkoutSet(weightKg: 55, reps: 8)],
    );
    final report = _service.buildReport(
      workout: saved,
      history: [previous, saved],
      now: _now,
    );
    expect(report.personalRecordCount, 1);
    expect(report.records.map((record) => record.kind), [
      WorkoutRecordKind.weight,
      WorkoutRecordKind.oneRm,
    ]);
    final weight = report.records.first;
    expect(weight.previousBest, 50);
    expect(weight.value, 55);
    expect(weight.reps, 8);
    expect(report.newlyEarned.single.kind, AchievementKind.firstPersonalBest);
  });

  test(
    'rep record compares the candidate load with previously recorded loads',
    () {
      final previous = _workout('old', DateTime(2026, 11, 2));
      final saved = _workout(
        'new',
        DateTime(2026, 11, 3),
        sets: const [WorkoutSet(weightKg: 50, reps: 10)],
      );
      final report = _service.buildReport(
        workout: saved,
        history: [previous],
        now: _now,
      );
      final reps = report.records.singleWhere(
        (record) => record.kind == WorkoutRecordKind.reps,
      );
      expect(reps.previousBest, 8);
      expect(reps.value, 10);
      expect(reps.weightKg, 50);
      expect(
        report.records.any((record) => record.kind == WorkoutRecordKind.weight),
        isFalse,
      );
    },
  );

  test('matching or lower performance does not fabricate a personal best', () {
    final baseline = _workout('a', DateTime(2026, 11, 2));
    for (final weight in [50.0, 45.0]) {
      final saved = _workout(
        'b',
        DateTime(2026, 11, 3),
        sets: [WorkoutSet(weightKg: weight, reps: 8, isPr: true)],
      );
      expect(
        _service
            .buildReport(workout: saved, history: [baseline], now: _now)
            .records,
        isEmpty,
      );
    }
  });

  test('multiple record sets on one exercise do not inflate the PR count', () {
    final saved = _workout(
      'b',
      DateTime(2026, 11, 3),
      sets: const [
        WorkoutSet(weightKg: 55, reps: 8),
        WorkoutSet(weightKg: 60, reps: 8),
        WorkoutSet(weightKg: 55, reps: 10),
      ],
    );
    final report = _service.buildReport(
      workout: saved,
      history: [_workout('a', DateTime(2026, 11, 2))],
      now: _now,
    );
    expect(report.personalRecordCount, 1);
    expect(report.records.length, 2);
    expect(report.records.first.value, 60);
    expect(report.workingSets, 3);
    expect(report.exerciseCount, 1);
    expect(report.totalVolumeKg, 1470);
  });

  test('unilateral records use an independent right-side baseline', () {
    final old = _workout(
      'a',
      DateTime(2026, 11, 2),
      sets: const [
        WorkoutSet(weightKg: 20, reps: 8, weightKgRight: 15, repsRight: 8),
      ],
    );
    final saved = _workout(
      'b',
      DateTime(2026, 11, 3),
      sets: const [
        WorkoutSet(weightKg: 20, reps: 8, weightKgRight: 17.5, repsRight: 8),
      ],
    );
    final report = _service.buildReport(
      workout: saved,
      history: [old],
      now: _now,
    );
    expect(
      report.records.every((record) => record.sideLabel == 'Right'),
      isTrue,
    );
    expect(report.records.first.previousBest, 15);
    expect(report.records.first.value, 17.5);
    expect(report.totalVolumeKg, 300);
    expect(report.workingSets, 1);
  });

  test('new unilateral side is a baseline rather than a first-time record', () {
    final baseline = _workout('a', DateTime(2026, 11, 2));
    final saved = _workout(
      'b',
      DateTime(2026, 11, 3),
      sets: const [
        WorkoutSet(weightKg: 50, reps: 8, weightKgRight: 70, repsRight: 8),
      ],
    );
    expect(
      _service
          .buildReport(workout: saved, history: [baseline], now: _now)
          .records,
      isEmpty,
    );
  });

  test('summary ignores cached totals, warmups and invalid sides', () {
    final saved = _workout(
      'a',
      DateTime(2026, 11, 2),
      sets: [
        const WorkoutSet(weightKg: 100, reps: 20, isWarmup: true),
        const WorkoutSet(weightKg: -1, reps: 10),
        const WorkoutSet(weightKg: 100, reps: 0),
        WorkoutSet(weightKg: double.nan, reps: 10),
        WorkoutSet(
          weightKg: double.infinity,
          reps: 10,
          weightKgRight: 10,
          repsRight: 8,
        ),
        const WorkoutSet(weightKg: 0, reps: 10),
      ],
    );
    final report = _service.buildReport(
      workout: saved,
      history: const [],
      now: _now,
    );
    expect(report.totalVolumeKg, 80);
    expect(report.workingSets, 2);
    expect(report.exerciseCount, 1);
    expect(report.records, isEmpty);
  });

  test('warmup-only and invalid-only entries do not earn workout badges', () {
    final warmup = _workout('a', DateTime(2026, 11, 2), exerciseWarmup: true);
    final invalid = _workout(
      'b',
      DateTime(2026, 11, 3),
      sets: const [WorkoutSet(weightKg: 100, reps: 0, isPr: true)],
    );
    final badges = _service.evaluate(history: [warmup, invalid], now: _now);
    expect(
      badges.every((badge) => !badge.isEarned && badge.progress == 0),
      isTrue,
    );
  });

  test('future history and other owners never block the actual owner PR', () {
    final old = _workout('a', DateTime(2026, 11, 2));
    final saved = _workout(
      'b',
      DateTime(2026, 11, 3),
      sets: const [WorkoutSet(weightKg: 55, reps: 8)],
    );
    final future = _workout(
      'future',
      DateTime(2027, 1, 1),
      sets: const [WorkoutSet(weightKg: 1000, reps: 100)],
    );
    final other = _workout(
      'other',
      DateTime(2026, 11, 1),
      userId: 'someone-else',
      sets: const [WorkoutSet(weightKg: 1000, reps: 100)],
    );
    final report = _service.buildReport(
      workout: saved,
      history: [old, future, other],
      now: _now,
    );
    expect(report.personalRecordCount, 1);
    expect(report.records.first.previousBest, 50);
    final count = _badge(
      [old, saved, future, other],
      AchievementKind.tenWorkouts,
      userId: 'owner',
    );
    expect(count.progress, 2);
  });

  test(
    'three-day week counts distinct local dates, not multiple daily sessions',
    () {
      final history = [
        _workout('a', DateTime(2026, 11, 2, 8)),
        _workout('b', DateTime(2026, 11, 2, 18)),
        _workout('c', DateTime(2026, 11, 3)),
      ];
      expect(_badge(history, AchievementKind.threeDayWeek).progress, 2);
      final thirdDay = _workout('d', DateTime(2026, 11, 4));
      final report = _service.buildReport(
        workout: thirdDay,
        history: history,
        now: _now,
      );
      expect(report.newlyEarned.single.kind, AchievementKind.threeDayWeek);
      expect(report.newlyEarned.single.earnedAt, thirdDay.date);
      expect(
        _badge([...history, thirdDay], AchievementKind.tenWorkouts).progress,
        4,
      );
    },
  );

  test('Monday starts a new week; active weeks need not be consecutive', () {
    final crossBoundary = [
      _workout('a', DateTime(2026, 11, 7)),
      _workout('b', DateTime(2026, 11, 8)),
      _workout('c', DateTime(2026, 11, 9)),
    ];
    expect(
      _badge(crossBoundary, AchievementKind.threeDayWeek).isEarned,
      isFalse,
    );
    final weeks = [
      _workout('a', DateTime(2026, 11, 2)),
      _workout('b', DateTime(2026, 11, 16)),
      _workout('c', DateTime(2026, 11, 30)),
      _workout('d', DateTime(2026, 12, 14)),
    ];
    final badge = _badge(weeks, AchievementKind.fourActiveWeeks);
    expect(badge.isEarned, isTrue);
    expect(badge.earnedAt, weeks.last.date);
    expect(badge.progressFraction, 1);
  });

  test('10 and 25 workouts use distinct saved session ids', () {
    final workouts = [
      for (var i = 0; i < 25; i++)
        _workout('session-$i', DateTime(2026, 11, 2, 12, i)),
    ];
    expect(_badge(workouts.take(9), AchievementKind.tenWorkouts).progress, 9);
    expect(
      _badge(workouts.take(10), AchievementKind.tenWorkouts).isEarned,
      isTrue,
    );
    expect(
      _badge([
        ...workouts,
        workouts.last,
      ], AchievementKind.twentyFiveWorkouts).earnedAt,
      workouts.last.date,
    );
    expect(_badge(workouts, AchievementKind.threeDayWeek).progress, 1);
  });

  test(
    'editing or deleting the baseline rebuilds records and badge progress',
    () {
      final baseline = _workout('a', DateTime(2026, 11, 2));
      final later = _workout(
        'b',
        DateTime(2026, 11, 3),
        sets: const [WorkoutSet(weightKg: 55, reps: 8, isPr: true)],
      );
      expect(
        _badge([baseline, later], AchievementKind.firstPersonalBest).isEarned,
        isTrue,
      );
      expect(
        _badge([later], AchievementKind.firstPersonalBest).isEarned,
        isFalse,
      );
      final edited = _workout(
        baseline.id,
        baseline.date,
        sets: const [WorkoutSet(weightKg: 60, reps: 8)],
      );
      expect(
        _badge([edited, later], AchievementKind.firstPersonalBest).isEarned,
        isFalse,
      );
      expect(_badge([later], AchievementKind.tenWorkouts).progress, 1);
    },
  );

  test(
    'completion only announces newly reached badges, not historical rewards',
    () {
      final first = _workout('a', DateTime(2026, 11, 2));
      final firstPr = _workout(
        'b',
        DateTime(2026, 11, 3),
        sets: const [WorkoutSet(weightKg: 55, reps: 8)],
      );
      final newPr = _workout(
        'c',
        DateTime(2026, 11, 4),
        sets: const [WorkoutSet(weightKg: 60, reps: 8)],
      );
      final report = _service.buildReport(
        workout: newPr,
        history: [first, firstPr, newPr],
        now: _now,
      );
      expect(report.personalRecordCount, 1);
      expect(report.newlyEarned.map((badge) => badge.kind), [
        AchievementKind.threeDayWeek,
      ]);
      expect(report.achievements.where((badge) => badge.isEarned).length, 3);
      expect(() => report.records.clear(), throwsUnsupportedError);
    },
  );

  test(
    'real saved badges reload and provider updates after edits/deletes',
    () async {
      final directory = await Directory.systemTemp.createTemp('aeon_badges_');
      ProviderContainer? container;
      try {
        await HiveService.init(storagePath: directory.path);
        const hive = HiveService();
        const workouts = WorkoutService(hive);
        final first = _workout('a', DateTime(2026, 11, 2));
        final improved = _workout(
          'b',
          DateTime(2026, 11, 3),
          sets: const [WorkoutSet(weightKg: 55, reps: 8)],
        );
        await workouts.saveWorkout(first);
        await workouts.saveWorkout(improved);
        ProviderContainer openContainer(HiveService workspace) =>
            ProviderContainer(
              overrides: [
                hiveServiceProvider.overrideWithValue(workspace),
                localDateProvider.overrideWithValue(_now),
              ],
            );
        WorkoutAchievement personalBest(ProviderContainer scope) => scope
            .read(workoutAchievementsProvider)
            .firstWhere(
              (badge) => badge.kind == AchievementKind.firstPersonalBest,
            );
        container = openContainer(hive);
        expect(personalBest(container).earnedAt, improved.date);
        container.dispose();
        container = null;
        await HiveService.close();
        await HiveService.init(storagePath: directory.path);
        container = openContainer(hive);
        expect(personalBest(container).earnedAt, improved.date);
        await container
            .read(historyWorkoutsProvider.notifier)
            .updateWorkout(
              _workout(
                first.id,
                first.date,
                sets: const [WorkoutSet(weightKg: 60, reps: 8)],
              ),
            );
        expect(personalBest(container).isEarned, isFalse);
        await container
            .read(historyWorkoutsProvider.notifier)
            .deleteWorkout(improved.id);
        expect(
          container
              .read(workoutAchievementsProvider)
              .firstWhere((badge) => badge.kind == AchievementKind.tenWorkouts)
              .progress,
          1,
        );
        final isolatedHive = await HiveService.openWorkspace('guest_isolated');
        final isolated = openContainer(isolatedHive);
        try {
          expect(
            isolated
                .read(workoutAchievementsProvider)
                .every((badge) => !badge.isEarned && badge.progress == 0),
            isTrue,
          );
        } finally {
          isolated.dispose();
        }
      } finally {
        container?.dispose();
        await HiveService.close();
        expect(
          directory.absolute.path.startsWith(
            '${Directory.systemTemp.absolute.path}${Platform.pathSeparator}',
          ),
          isTrue,
        );
        await directory.delete(recursive: true);
      }
    },
  );
}
