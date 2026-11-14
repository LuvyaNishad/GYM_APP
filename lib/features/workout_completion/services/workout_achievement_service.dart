import '../../../core/utils/strength_math.dart';
import '../../../models/workout_model.dart';
import '../../../services/workout_history.dart';
import '../models/workout_completion_report.dart';

/// Rebuilds achievements from the current saved timeline. No separate unlock
/// ledger can get out of sync after a restore, edit, deletion or account change.
class WorkoutAchievementService {
  const WorkoutAchievementService();

  List<WorkoutAchievement> evaluate({
    required Iterable<WorkoutModel> history,
    DateTime? now,
    String? userId,
  }) => _derive(history, now ?? DateTime.now(), userId: userId).achievements;

  WorkoutCompletionReport buildReport({
    required WorkoutModel workout,
    required Iterable<WorkoutModel> history,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final all = {
      for (final entry in history) entry.id: entry,
      workout.id: workout,
    }.values.toList();
    final currentTimeline = _derive(all, current);
    final throughWorkout = all.where(
      (entry) => _compareWorkouts(entry, workout) <= 0,
    );
    final beforeWorkout = all.where(
      (entry) => _compareWorkouts(entry, workout) < 0,
    );
    final before = _derive(beforeWorkout, current);
    final after = _derive(throughWorkout, current);
    final priorEarned = before.achievements
        .where((badge) => badge.isEarned)
        .map((badge) => badge.kind)
        .toSet();
    final sets = [
      for (final exercise in workout.exercises)
        if (!exercise.isWarmup)
          for (final set in exercise.sets)
            if (!set.isWarmup && _hasRecordedEffort(set)) set,
    ];
    final exerciseIds = {
      for (final exercise in workout.exercises)
        if (!exercise.isWarmup &&
            exercise.sets.any(
              (set) => !set.isWarmup && _hasRecordedEffort(set),
            ))
          exercise.exerciseId,
    };
    return WorkoutCompletionReport(
      workout: workout,
      workingSets: sets.length,
      exerciseCount: exerciseIds.length,
      totalVolumeKg: sets.fold(
        0,
        (total, set) => total + workoutSetVolumeKg(set),
      ),
      records: currentTimeline.recordsByWorkout[workout.id] ?? const [],
      newlyEarned: after.achievements.where(
        (badge) => badge.isEarned && !priorEarned.contains(badge.kind),
      ),
      achievements: currentTimeline.achievements,
    );
  }

  _DerivedTimeline _derive(
    Iterable<WorkoutModel> history,
    DateTime now, {
    String? userId,
  }) {
    final today = _day(now);
    final chronological = {
      for (final workout in history)
        if ((userId == null || workout.userId == userId) &&
            !_day(workout.date).isAfter(today))
          workout.id: workout,
    }.values.toList()..sort(_compareWorkouts);
    final best = <(String, String, bool), _PreviousBests>{};
    final recordsByWorkout = <String, List<WorkoutPersonalRecord>>{};
    final earned = <AchievementKind, DateTime>{};
    final weeks = <DateTime>{};
    final daysByWeek = <DateTime, Set<DateTime>>{};
    var workoutCount = 0;
    var recordExerciseCount = 0;
    var mostDaysInWeek = 0;

    for (final workout in chronological) {
      final pending = <((String, String, bool), double, int)>[];
      final records =
          <(String, WorkoutRecordKind, bool), WorkoutPersonalRecord>{};
      var validWorkingSets = 0;
      for (final exercise in workout.exercises) {
        if (exercise.isWarmup) continue;
        for (final set in exercise.sets) {
          if (set.isWarmup || !_hasRecordedEffort(set)) continue;
          validWorkingSets++;
          final unilateral = set.weightKgRight != null || set.repsRight != null;
          void compareSide(double weight, int reps, bool right) {
            if (!_validSide(weight, reps)) return;
            final key = (workout.userId, exercise.exerciseId, right);
            final previous = best[key];
            pending.add((key, weight, reps));
            // All candidate sets use only earlier workouts, never another set
            // from this session. A new exercise/side establishes a baseline.
            if (previous == null) return;
            void addRecord(
              WorkoutRecordKind kind,
              double value,
              double previousValue,
            ) {
              final recordKey = (exercise.exerciseId, kind, right);
              final existing = records[recordKey];
              if (existing != null && existing.value >= value) return;
              records[recordKey] = WorkoutPersonalRecord(
                exerciseId: exercise.exerciseId,
                exerciseName: exercise.exerciseName,
                kind: kind,
                weightKg: weight,
                reps: reps,
                value: value,
                previousBest: previousValue,
                sideLabel: unilateral ? (right ? 'Right' : 'Left') : null,
              );
            }

            if (_beats(weight, previous.weight)) {
              addRecord(WorkoutRecordKind.weight, weight, previous.weight);
            }
            final comparableReps = previous.repsAtOrAbove(weight);
            // A new weight alone has no rep baseline at that load. Its weight
            // and estimated strength records still celebrate the improvement.
            if (comparableReps > 0 && reps > comparableReps) {
              addRecord(
                WorkoutRecordKind.reps,
                reps.toDouble(),
                comparableReps.toDouble(),
              );
            }
            final oneRm = StrengthMath.calculateEpley1RM(weight, reps);
            if (_beats(oneRm, previous.oneRm)) {
              addRecord(WorkoutRecordKind.oneRm, oneRm, previous.oneRm);
            }
          }

          compareSide(set.weightKg, set.reps, false);
          if (unilateral) {
            compareSide(
              set.weightKgRight ?? set.weightKg,
              set.repsRight ?? set.reps,
              true,
            );
          }
        }
      }
      for (final (key, weight, reps) in pending) {
        (best[key] ??= _PreviousBests()).add(weight, reps);
      }
      recordsByWorkout[workout.id] = List.unmodifiable(records.values);
      if (validWorkingSets == 0) continue;
      workoutCount++;
      recordExerciseCount += records.values
          .map((record) => record.exerciseId)
          .toSet()
          .length;
      final day = _day(workout.date);
      final week = DateTime(day.year, day.month, day.day - day.weekday + 1);
      weeks.add(week);
      final days = daysByWeek.putIfAbsent(week, () => <DateTime>{})..add(day);
      if (days.length > mostDaysInWeek) mostDaysInWeek = days.length;
      void unlock(AchievementKind kind, bool reached) {
        if (reached) earned.putIfAbsent(kind, () => workout.date);
      }

      unlock(AchievementKind.firstWorkout, true);
      unlock(AchievementKind.firstPersonalBest, recordExerciseCount > 0);
      unlock(AchievementKind.tenWorkouts, workoutCount >= 10);
      unlock(AchievementKind.twentyFiveWorkouts, workoutCount >= 25);
      unlock(AchievementKind.threeDayWeek, mostDaysInWeek >= 3);
      unlock(AchievementKind.fourActiveWeeks, weeks.length >= 4);
    }

    WorkoutAchievement badge(
      AchievementKind kind,
      String title,
      String description,
      int progress,
      int target,
    ) => WorkoutAchievement(
      kind: kind,
      title: title,
      description: description,
      progress: progress.clamp(0, target),
      target: target,
      earnedAt: earned[kind],
    );

    return _DerivedTimeline(
      recordsByWorkout,
      List.unmodifiable([
        badge(
          AchievementKind.firstWorkout,
          'First workout',
          'Save your first workout with a working set.',
          workoutCount,
          1,
        ),
        badge(
          AchievementKind.firstPersonalBest,
          'First personal best',
          'Beat a previous best on a recorded exercise.',
          recordExerciseCount,
          1,
        ),
        badge(
          AchievementKind.tenWorkouts,
          '10 workouts',
          'Save 10 workouts with working sets.',
          workoutCount,
          10,
        ),
        badge(
          AchievementKind.twentyFiveWorkouts,
          '25 workouts',
          'Save 25 workouts with working sets.',
          workoutCount,
          25,
        ),
        badge(
          AchievementKind.threeDayWeek,
          'Three-day week',
          'Train on three different days in one Monday-to-Sunday week.',
          mostDaysInWeek,
          3,
        ),
        badge(
          AchievementKind.fourActiveWeeks,
          'Four active weeks',
          'Train in four different weeks. They do not need to be consecutive.',
          weeks.length,
          4,
        ),
      ]),
    );
  }

  static DateTime _day(DateTime date) {
    final local = date.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static int _compareWorkouts(WorkoutModel a, WorkoutModel b) {
    final date = a.date.compareTo(b.date);
    return date != 0 ? date : a.id.compareTo(b.id);
  }

  static bool _validSide(double weight, int reps) =>
      weight.isFinite && weight >= 0 && reps > 0;

  static bool _hasRecordedEffort(WorkoutSet set) =>
      _validSide(set.weightKg, set.reps) ||
      ((set.weightKgRight != null || set.repsRight != null) &&
          _validSide(
            set.weightKgRight ?? set.weightKg,
            set.repsRight ?? set.reps,
          ));

  static bool _beats(double value, double previous) => value > previous + 1e-6;
}

class _DerivedTimeline {
  const _DerivedTimeline(this.recordsByWorkout, this.achievements);

  final Map<String, List<WorkoutPersonalRecord>> recordsByWorkout;
  final List<WorkoutAchievement> achievements;
}

class _PreviousBests {
  double weight = 0;
  double oneRm = 0;
  final repsByWeight = <double, int>{};

  int repsAtOrAbove(double candidateWeight) {
    var previous = 0;
    for (final entry in repsByWeight.entries) {
      if (entry.key >= candidateWeight && entry.value > previous) {
        previous = entry.value;
      }
    }
    return previous;
  }

  void add(double candidateWeight, int reps) {
    if (candidateWeight > weight) weight = candidateWeight;
    final candidateRm = StrengthMath.calculateEpley1RM(candidateWeight, reps);
    if (candidateRm > oneRm) oneRm = candidateRm;
    if (reps > (repsByWeight[candidateWeight] ?? 0)) {
      repsByWeight[candidateWeight] = reps;
    }
  }
}
