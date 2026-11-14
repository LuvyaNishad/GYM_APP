import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/workout_completion/models/workout_completion_report.dart';
import 'package:leon/features/workout_completion/screens/achievements_screen.dart';
import 'package:leon/features/workout_completion/screens/workout_finish_screen.dart';
import 'package:leon/features/workout_completion/widgets/completion_celebration.dart';
import 'package:leon/models/workout_model.dart';

WorkoutCompletionReport completionVisualReport({
  bool records = true,
  bool first = false,
  bool longName = false,
}) {
  final badges = [
    WorkoutAchievement(
      kind: AchievementKind.firstWorkout,
      title: 'First workout',
      description: 'Complete and save your first workout.',
      progress: 1,
      target: 1,
      earnedAt: DateTime(2026, 10, 25),
    ),
    WorkoutAchievement(
      kind: AchievementKind.firstPersonalBest,
      title: 'First personal best',
      description: 'Improve a lift against an earlier saved workout.',
      progress: records ? 1 : 0,
      target: 1,
      earnedAt: records ? DateTime(2026, 11, 14) : null,
    ),
    const WorkoutAchievement(
      kind: AchievementKind.tenWorkouts,
      title: '10 workouts',
      description: 'Build a habit with ten saved workouts.',
      progress: 8,
      target: 10,
    ),
    const WorkoutAchievement(
      kind: AchievementKind.twentyFiveWorkouts,
      title: '25 workouts',
      description: 'Complete twenty-five saved workouts.',
      progress: 8,
      target: 25,
    ),
    WorkoutAchievement(
      kind: AchievementKind.threeDayWeek,
      title: 'Three-day week',
      description: 'Train on three different days in one week.',
      progress: 3,
      target: 3,
      earnedAt: DateTime(2026, 11, 14),
    ),
    const WorkoutAchievement(
      kind: AchievementKind.fourActiveWeeks,
      title: 'Four active weeks',
      description: 'Save a workout in four different weeks.',
      progress: 3,
      target: 4,
    ),
  ];
  return WorkoutCompletionReport(
    workout: WorkoutModel(
      id: 'saved-session',
      userId: 'guest_user',
      name: longName
          ? 'Upper Body Strength • Chest, Back and Shoulders with a Long Custom Workout Name'
          : 'Push Day',
      date: DateTime(2026, 11, 14, 19),
      durationSeconds: 2841,
      exercises: const [],
    ),
    workingSets: first ? 4 : 18,
    exerciseCount: first ? 2 : 6,
    totalVolumeKg: first ? 960 : 4820,
    records: records
        ? const [
            WorkoutPersonalRecord(
              exerciseId: 'bench',
              exerciseName: 'Barbell Bench Press',
              kind: WorkoutRecordKind.weight,
              weightKg: 82.5,
              reps: 8,
              value: 82.5,
              previousBest: 80,
            ),
            WorkoutPersonalRecord(
              exerciseId: 'shoulder',
              exerciseName: 'Dumbbell Shoulder Press',
              kind: WorkoutRecordKind.reps,
              weightKg: 24,
              reps: 10,
              value: 10,
              previousBest: 8,
              sideLabel: 'Right',
            ),
          ]
        : const [],
    newlyEarned: first
        ? [badges.first]
        : records
        ? [badges[1], badges[4]]
        : const [],
    achievements: badges,
  );
}

Widget completionTestApp(
  Widget child, {
  double scale = 1,
  bool reduced = false,
  bool contrast = false,
}) => MaterialApp(
  theme: AppTheme.dark,
  debugShowCheckedModeBanner: false,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(scale),
      disableAnimations: reduced,
      highContrast: contrast,
    ),
    child: child!,
  ),
  home: child,
);

void main() {
  testWidgets(
    'completion feedback runs once; finite reveal does not delay actions',
    (tester) async {
      var sounds = 0, stories = 0, done = 0;
      Widget screen() => completionTestApp(
        WorkoutFinishScreen(
          report: completionVisualReport(),
          onCreateStory: () => stories++,
          onDone: () => done++,
          onFeedback: () => sounds++,
        ),
      );
      await tester.pumpWidget(screen());
      expect(sounds, 1);
      await tester.tap(find.byKey(const ValueKey('finish-create-story')));
      await tester.tap(find.byKey(const ValueKey('finish-done')));
      expect(stories, 1);
      expect(done, 1);
      await tester.pump(const Duration(milliseconds: 1250));
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(sounds, 1);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion and backgrounding settle without replay', (
    tester,
  ) async {
    await tester.pumpWidget(
      completionTestApp(const CompletionCelebration(), reduced: true),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(completionTestApp(const CompletionCelebration()));
    await tester.pump(const Duration(milliseconds: 240));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '320px large text retains long workout and reachable fixed actions',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final report = completionVisualReport(
        records: false,
        first: true,
        longName: true,
      );
      await tester.pumpWidget(
        completionTestApp(
          WorkoutFinishScreen(
            report: report,
            onCreateStory: () {},
            onDone: () {},
          ),
          scale: 2,
          reduced: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(report.workout.name), findsOneWidget);
      expect(find.text('Personal bests'), findsNothing);
      expect(
        tester
            .getRect(find.byKey(const ValueKey('finish-create-story')))
            .bottom,
        lessThanOrEqualTo(720),
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('finish-done'))).bottom,
        lessThanOrEqualTo(720),
      );
      await tester.drag(
        find.byKey(const ValueKey('finish-scroll')),
        const Offset(0, -1400),
      );
      await tester.pumpAndSettle();
      expect(find.text('First workout'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('PR cards show recorded improvement, side, and chosen units', (
    tester,
  ) async {
    await tester.pumpWidget(
      completionTestApp(
        WorkoutFinishScreen(
          report: completionVisualReport(),
          onCreateStory: () {},
          onDone: () {},
          usePounds: true,
        ),
        reduced: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('finish-scroll')),
      const Offset(0, -700),
    );
    await tester.pumpAndSettle();
    expect(find.text('176.4 lb'), findsOneWidget);
    expect(find.text('181.9 lb'), findsOneWidget);
    expect(find.text('Rep record · Right'), findsOneWidget);
    expect(find.text('8 reps'), findsOneWidget);
    expect(find.text('10 reps'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'achievement gallery distinguishes earned dates and incomplete progress',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        completionTestApp(
          AchievementsScreen(
            achievements: completionVisualReport().achievements,
          ),
          scale: 2,
          reduced: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 / 6'), findsOneWidget);
      expect(find.text('Earned 14 Nov 2026'), findsNWidgets(2));
      expect(find.text('8 / 10 workouts'), findsOneWidget);
      expect(find.text('3 / 4 active weeks'), findsOneWidget);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
