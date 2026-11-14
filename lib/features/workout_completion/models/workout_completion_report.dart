import '../../../models/workout_model.dart';

enum AchievementKind {
  firstWorkout,
  firstPersonalBest,
  tenWorkouts,
  twentyFiveWorkouts,
  threeDayWeek,
  fourActiveWeeks,
}

/// Derived from saved activity, so editing or deleting history stays truthful.
class WorkoutAchievement {
  const WorkoutAchievement({
    required this.kind,
    required this.title,
    required this.description,
    required this.progress,
    required this.target,
    this.earnedAt,
  });

  final AchievementKind kind;
  final String title;
  final String description;
  final int progress;
  final int target;
  final DateTime? earnedAt;

  String get id => kind.name;
  bool get isEarned => earnedAt != null;
  double get progressFraction => (progress / target).clamp(0.0, 1.0);
}

enum WorkoutRecordKind { weight, reps, oneRm }

/// One specific improvement, with the exact recorded set and its prior best.
class WorkoutPersonalRecord {
  const WorkoutPersonalRecord({
    required this.exerciseId,
    required this.exerciseName,
    required this.kind,
    required this.weightKg,
    required this.reps,
    required this.value,
    required this.previousBest,
    this.sideLabel,
  });

  final String exerciseId;
  final String exerciseName;
  final WorkoutRecordKind kind;
  final double weightKg;
  final int reps;
  final double value;
  final double previousBest;
  final String? sideLabel;

  String get label => switch (kind) {
    WorkoutRecordKind.weight => 'Heaviest lift',
    WorkoutRecordKind.reps => 'Rep record',
    WorkoutRecordKind.oneRm => 'Estimated 1RM',
  };
}

class WorkoutCompletionReport {
  WorkoutCompletionReport({
    required this.workout,
    required this.workingSets,
    required this.exerciseCount,
    required this.totalVolumeKg,
    required Iterable<WorkoutPersonalRecord> records,
    required Iterable<WorkoutAchievement> newlyEarned,
    required Iterable<WorkoutAchievement> achievements,
  }) : records = List.unmodifiable(records),
       newlyEarned = List.unmodifiable(newlyEarned),
       achievements = List.unmodifiable(achievements);

  final WorkoutModel workout;
  final int workingSets;
  final int exerciseCount;
  final double totalVolumeKg;
  final List<WorkoutPersonalRecord> records;
  final List<WorkoutAchievement> newlyEarned;
  final List<WorkoutAchievement> achievements;

  /// An exercise improved, even if several sets/kinds/sides beat its baseline.
  int get personalRecordCount =>
      records.map((record) => record.exerciseId).toSet().length;
  bool get hasPersonalRecords => records.isNotEmpty;
}
