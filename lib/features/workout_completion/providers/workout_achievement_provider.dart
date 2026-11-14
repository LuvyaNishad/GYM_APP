import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/local_date_provider.dart';
import '../../../services/hive_service.dart';
import '../../history/providers/history_provider.dart';
import '../models/workout_completion_report.dart';
import '../services/workout_achievement_service.dart';

final workoutAchievementServiceProvider = Provider<WorkoutAchievementService>(
  (ref) => const WorkoutAchievementService(),
);

/// History and Hive providers live in the account's ProviderContainer. Derived
/// badges refresh with saves, edits, deletes, restored history and local dates.
final workoutAchievementsProvider = Provider<List<WorkoutAchievement>>((ref) {
  ref.watch(hiveServiceProvider);
  return ref
      .watch(workoutAchievementServiceProvider)
      .evaluate(
        history: ref.watch(historyWorkoutsProvider),
        now: ref.watch(localDateProvider),
      );
});
