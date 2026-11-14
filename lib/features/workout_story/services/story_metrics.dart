import '../../../core/utils/measurement_units.dart';
import '../../../models/workout_model.dart';
import '../../../services/workout_service.dart';
import '../models/story_design.dart';

/// Resolved values live outside a design so reusable templates hold no stats.
class StoryMetrics {
  StoryMetrics._(this.workout, this.units, this.values, this.exercises);

  factory StoryMetrics.fromWorkout(
    WorkoutModel workout, {
    MeasurementUnits units = const MeasurementUnits(),
    int? personalRecords,
  }) {
    final exercises = workout.exercises
        .where(
          (exercise) =>
              !exercise.isWarmup && exercise.sets.any((set) => !set.isWarmup),
        )
        .toList();
    final sets = exercises.fold<int>(
      0,
      (sum, exercise) =>
          sum + exercise.sets.where((set) => !set.isWarmup).length,
    );
    final prs =
        personalRecords ??
        exercises.fold<int>(
          0,
          (sum, exercise) =>
              sum +
              exercise.sets.where((set) => !set.isWarmup && set.isPr).length,
        );
    final seconds = workout.durationSeconds < 0 ? 0 : workout.durationSeconds;
    final duration = seconds >= 3600
        ? '${seconds ~/ 3600} h ${(seconds % 3600) ~/ 60} min'
        : seconds >= 60
        ? '${seconds ~/ 60} min'
        : '$seconds s';
    final date = workout.date.toLocal();
    return StoryMetrics._(
      workout,
      units,
      Map.unmodifiable({
        StoryStat.duration: duration,
        StoryStat.sets: '$sets',
        StoryStat.exercises: '${exercises.length}',
        StoryStat.volume: units.weight(WorkoutService.totalVolumeKg(workout)),
        StoryStat.personalRecords: '${prs < 0 ? 0 : prs}',
        StoryStat.workoutName: workout.name,
        StoryStat.date: '${date.day} ${_months[date.month - 1]} ${date.year}',
        StoryStat.exerciseList: exercises
            .map((exercise) => exercise.exerciseName)
            .join('\n'),
      }),
      List.unmodifiable(exercises),
    );
  }

  static const _months = [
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
  final WorkoutModel workout;
  final MeasurementUnits units;
  final Map<StoryStat, String> values;
  final List<WorkoutExercise> exercises;

  String textFor(StoryLayer layer) {
    final stat = layer.stat;
    if (stat == null) return layer.text;
    final value = switch (stat) {
      StoryStat.exerciseList => _selected(
        layer,
      ).map((exercise) => exercise.exerciseName).join('\n'),
      StoryStat.exerciseSummary => _details(layer),
      _ => values[stat] ?? '—',
    };
    if (!layer.showLabel) {
      return value;
    }
    final label = layer.label ?? stat.label;
    return label.isEmpty ? value : '$value\n$label';
  }

  List<WorkoutExercise> _selected(StoryLayer layer) => layer.exerciseIds.isEmpty
      ? exercises
      : exercises
            .where(
              (exercise) => layer.exerciseIds.contains(exercise.exerciseId),
            )
            .toList();

  String _details(StoryLayer layer) => _selected(layer)
      .map((exercise) {
        final sets = exercise.sets.where((set) => !set.isWarmup).toList();
        final entries = sets
            .map((set) {
              if (!layer.includeWeights && !layer.includeReps) return '';
              String side(double weight, int reps) => [
                if (layer.includeWeights) units.weight(weight),
                if (layer.includeReps) '$reps reps',
              ].join(' × ');
              final left = side(set.weightKg, set.reps);
              if (set.weightKgRight != null || set.repsRight != null) {
                return 'L: $left / R: ${side(set.weightKgRight ?? set.weightKg, set.repsRight ?? set.reps)}';
              }
              return left;
            })
            .where((entry) => entry.isNotEmpty)
            .join(' · ');
        final setLabel =
            '${sets.length} working ${sets.length == 1 ? 'set' : 'sets'}';
        return '${exercise.exerciseName}\n${entries.isEmpty ? setLabel : entries}';
      })
      .join('\n\n');
}
