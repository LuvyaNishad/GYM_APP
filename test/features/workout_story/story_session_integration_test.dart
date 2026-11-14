import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:leon/core/constants/app_constants.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/workout_session/models/active_session_state.dart';
import 'package:leon/features/workout_session/providers/active_session_provider.dart';
import 'package:leon/features/workout_session/screens/workout_session_screen.dart';
import 'package:leon/features/workout_completion/screens/workout_finish_screen.dart';
import 'package:leon/features/workout_completion/models/workout_completion_report.dart';
import 'package:leon/features/workout_story/models/story_design.dart';
import 'package:leon/features/workout_story/screens/workout_story_screen.dart';
import 'package:leon/features/workout_story/services/story_storage_service.dart';
import 'package:leon/models/workout_model.dart';
import 'package:leon/services/hive_service.dart';
import 'package:leon/services/workout_service.dart';

import '../../helpers/memory_hive_service.dart';

class _WorkoutService extends WorkoutService {
  _WorkoutService(super.hive);
  int saveCalls = 0, fetchCalls = 0;
  bool failSave = false, failFetch = false;
  Completer<void>? saveGate;
  WorkoutModel? submitted;

  @override
  Future<void> saveWorkout(WorkoutModel workout) async {
    saveCalls++;
    submitted = workout;
    await saveGate?.future;
    if (failSave) throw StateError('Workout disk unavailable');
    await super.saveWorkout(workout);
  }

  @override
  Future<WorkoutModel?> fetchWorkout(String workoutId) async {
    fetchCalls++;
    if (failFetch) throw StateError('Read unavailable after successful save');
    return super.fetchWorkout(workoutId);
  }
}

class _DesignStorage extends StoryStorageService {
  _DesignStorage() : super('guest');
  StoryDesign? draft;
  @override
  Future<StoryDesign?> loadDraft(String workoutId) async => StoryDesign(
    layers: const [StoryLayer(id: 'volume', stat: StoryStat.volume)],
  );
  @override
  Future<void> saveDraft(String workoutId, StoryDesign design) async =>
      draft = design;
  @override
  Future<bool> hasPendingPhotoPicker(String? workoutId) async => false;
  @override
  Future<void> pruneUnusedPhotos({
    Set<String> retainPhotoIds = const {},
  }) async {}
}

class _Fixture {
  _Fixture(
    this.container,
    this.router,
    this.hive,
    this.workouts,
    this.workoutId,
  );
  final ProviderContainer container;
  final GoRouter router;
  final MemoryHiveService hive;
  final _WorkoutService workouts;
  final String workoutId;
}

Future<_Fixture> _mount(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final hive = MemoryHiveService();
  final workouts = _WorkoutService(hive);
  final container = ProviderContainer(
    overrides: [
      hiveServiceProvider.overrideWithValue(hive),
      workoutServiceProvider.overrideWithValue(workouts),
      storyStorageServiceProvider.overrideWithValue(_DesignStorage()),
    ],
  );
  container
      .read(activeSessionProvider.notifier)
      .startSession(
        splitName: 'A complete workout title',
        initialExercises: const [
          ActiveExerciseState(
            exerciseId: 'barbell-bench-press',
            name: 'Barbell Bench Press',
            muscleGroup: 'Chest',
            equipment: 'barbell',
            sets: [
              ActiveSetState(
                setNumber: 1,
                weightKg: 20,
                reps: 10,
                isWarmup: true,
                isCompleted: true,
              ),
              ActiveSetState(
                setNumber: 1,
                weightKg: 40,
                reps: 10,
                isCompleted: true,
                isPr: true,
              ),
              ActiveSetState(setNumber: 2, weightKg: 99, reps: 12),
            ],
          ),
        ],
      );
  final workoutId = container.read(activeSessionProvider).workoutId;
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Workout home')),
      ),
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
  router.push<void>(AppConstants.routeWorkoutSession);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Finish'));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Save & create story'));
  await tester.pumpAndSettle();
  return _Fixture(container, router, hive, workouts, workoutId);
}

Future<void> _completeNavigation(WidgetTester tester) async {
  for (var attempt = 0; attempt < 5; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _dispose(WidgetTester tester, _Fixture fixture) async {
  await tester.pumpWidget(const SizedBox());
  fixture.router.dispose();
  fixture.container.dispose();
}

void main() {
  testWidgets(
    'saved workout shows truthful finish rewards and creates a story without saving again',
    (tester) async {
      final fixture = await _mount(tester);
      fixture.workouts.saveGate = Completer<void>();
      await tester.ensureVisible(find.text('SAVE WORKOUT'));
      await tester.tap(find.text('SAVE WORKOUT'));
      await tester.pump();
      expect(find.byType(WorkoutFinishScreen), findsNothing);
      expect(fixture.container.read(activeSessionProvider).isActive, isTrue);
      fixture.workouts.saveGate!.complete();
      await _completeNavigation(tester);
      final finish = tester.widget<WorkoutFinishScreen>(
        find.byType(WorkoutFinishScreen),
      );
      expect(finish.report.workout.id, fixture.workoutId);
      expect(finish.report.workingSets, 1);
      expect(finish.report.totalVolumeKg, 400);
      expect(finish.report.records, isEmpty);
      expect(
        finish.report.newlyEarned.single.kind,
        AchievementKind.firstWorkout,
      );
      expect(fixture.container.read(activeSessionProvider).isActive, isFalse);
      finish.onCreateStory();
      finish.onCreateStory();
      await _completeNavigation(tester);
      expect(find.byType(WorkoutStoryScreen), findsOneWidget);
      expect(fixture.workouts.saveCalls, 1);
      expect(fixture.hive.documentWrites, 1);
      fixture.router.routerDelegate.navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutFinishScreen), findsOneWidget);
      finish.onDone();
      await tester.pumpAndSettle();
      expect(find.text('Workout home'), findsOneWidget);
      expect(find.byType(WorkoutSessionScreen), findsNothing);
      expect(fixture.workouts.saveCalls, 1);
      expect(tester.takeException(), isNull);
      await _dispose(tester, fixture);
    },
  );

  testWidgets(
    'save and create story submits once and opens the normalized saved workout',
    (tester) async {
      final fixture = await _mount(tester);
      fixture.workouts.saveGate = Completer<void>();
      final save = tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Save & create story'),
          )
          .onPressed!;
      save();
      save();
      await tester.pump();
      expect(fixture.workouts.saveCalls, 1);
      expect(fixture.workouts.fetchCalls, 0);
      expect(find.byType(WorkoutStoryScreen), findsNothing);
      expect(find.byType(WorkoutFinishScreen), findsNothing);
      fixture.workouts.saveGate!.complete();
      await _completeNavigation(tester);
      final editor = tester.widget<WorkoutStoryScreen>(
        find.byType(WorkoutStoryScreen),
      );
      expect(editor.workout.id, fixture.workoutId);
      expect(editor.workout.exercises.single.sets, hasLength(2));
      expect(editor.workout.totalVolumeKg, 400);
      // The first session establishes a baseline; persisted history removes a
      // provisional PR flag from the active snapshot before sharing it.
      expect(
        fixture.workouts.submitted!.exercises.single.sets.last.isPr,
        isTrue,
      );
      expect(editor.workout.exercises.single.sets.last.isPr, isFalse);
      expect(fixture.workouts.saveCalls, 1);
      expect(fixture.workouts.fetchCalls, 1);
      expect(fixture.hive.documentWrites, 1);
      expect(fixture.container.read(activeSessionProvider).isActive, isFalse);
      expect(tester.takeException(), isNull);
      await _dispose(tester, fixture);
    },
  );

  testWidgets(
    'failed workout save keeps recap and opens no editor until retry succeeds',
    (tester) async {
      final fixture = await _mount(tester);
      fixture.workouts.failSave = true;
      await tester.tap(find.text('Save & create story'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not save.'), findsOneWidget);
      expect(find.byType(WorkoutStoryScreen), findsNothing);
      expect(fixture.container.read(activeSessionProvider).isActive, isTrue);
      expect(
        fixture.container.read(activeSessionProvider).completedSetCount,
        2,
      );
      expect(fixture.hive.documentWrites, 0);
      expect(fixture.workouts.fetchCalls, 0);
      fixture.workouts.failSave = false;
      await tester.tap(find.text('Save & create story'));
      await _completeNavigation(tester);
      expect(find.byType(WorkoutStoryScreen), findsOneWidget);
      expect(fixture.workouts.saveCalls, 2);
      expect(fixture.hive.documentWrites, 1);
      expect(fixture.workouts.readWorkouts(), hasLength(1));
      expect(tester.takeException(), isNull);
      await _dispose(tester, fixture);
    },
  );

  testWidgets(
    'post-save read failure returns home with recovery feedback and never repeats save',
    (tester) async {
      final fixture = await _mount(tester);
      fixture.workouts.failFetch = true;
      await tester.tap(find.text('Save & create story'));
      await _completeNavigation(tester);
      expect(find.byType(WorkoutStoryScreen), findsNothing);
      expect(find.byType(WorkoutSessionScreen), findsNothing);
      expect(find.text('Workout home'), findsOneWidget);
      expect(find.textContaining('Workout saved.'), findsOneWidget);
      expect(fixture.workouts.saveCalls, 1);
      expect(fixture.workouts.fetchCalls, 1);
      expect(fixture.workouts.readWorkouts(), hasLength(1));
      expect(fixture.container.read(activeSessionProvider).isActive, isFalse);
      expect(tester.takeException(), isNull);
      await _dispose(tester, fixture);
    },
  );
}
