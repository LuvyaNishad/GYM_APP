import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/workout_achievement_provider.dart';
import 'achievements_screen.dart';

/// Rebuilds earned dates and progress from the current account's saved history.
class WorkoutAchievementsPage extends ConsumerWidget {
  const WorkoutAchievementsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      AchievementsScreen(achievements: ref.watch(workoutAchievementsProvider));
}
