import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:leon/core/constants/app_constants.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/history/providers/history_provider.dart';
import 'package:leon/features/history/screens/history_screen.dart';
import 'package:leon/features/workout_builder/models/split_model.dart';
import 'package:leon/features/workout_builder/providers/splits_provider.dart';
import 'package:leon/features/workout_builder/screens/workout_builder_screen.dart';
import 'package:leon/features/workout_session/providers/active_session_provider.dart';
import 'package:leon/features/workout_session/screens/workout_session_screen.dart';
import 'package:leon/features/workout_completion/screens/workout_finish_screen.dart';
import 'package:leon/services/hive_service.dart';
import '../../helpers/memory_hive_service.dart';

void main() {
  testWidgets(
    'saved routine starts, logs, pauses for recap and saves into history',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final hive = MemoryHiveService();
      final container = ProviderContainer(
        overrides: [hiveServiceProvider.overrideWithValue(hive)],
      );
      const routine = TrainingSplitModel(
        id: 'custom_flow',
        name: 'Flow test routine',
        shortName: 'Flow',
        daysPerWeek: 1,
        description: '',
        isCustom: true,
        plannedMuscleSets: {'Chest': 1},
        workouts: [
          SplitWorkoutDay(
            id: 'flow_day',
            name: 'Bench day',
            targetMuscles: ['Chest'],
            exercises: [
              PlannedExercise(
                exerciseId: 'barbell-bench-press',
                exerciseName: 'Barbell Bench Press',
                muscleGroup: 'Chest',
                targetSets: 1,
                repRange: '10',
                targetWeightKg: 40,
              ),
            ],
          ),
        ],
      );
      await container.read(splitsProvider.notifier).saveCustomSplit(routine);
      await container
          .read(splitsProvider.notifier)
          .switchActiveSplit(routine.id);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const WorkoutBuilderScreen()),
          GoRoute(
            path: AppConstants.routeWorkoutSession,
            builder: (_, _) => const WorkoutSessionScreen(),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bench day').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('START WORKOUT').last);
      await tester.tap(find.text('START WORKOUT').last);
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutSessionScreen), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Log set'));
      await tester.tap(find.byTooltip('Log set'));
      await tester.pump();
      expect(container.read(activeSessionProvider).completedSetCount, 1);
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(container.read(activeSessionProvider).isPaused, isTrue);
      await tester.ensureVisible(find.text('SAVE WORKOUT'));
      await tester.tap(find.text('SAVE WORKOUT'));
      await tester.pumpAndSettle();
      expect(container.read(activeSessionProvider).isActive, isFalse);
      final saved = container.read(historyWorkoutsProvider).single;
      expect(saved.exercises.single.sets.single.weightKg, 40);
      expect(saved.totalVolumeKg, 400);
      expect(find.byType(WorkoutFinishScreen), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutSessionScreen), findsNothing);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: AppTheme.dark, home: const HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(saved.name), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      router.dispose();
      container.dispose();
    },
  );
}
