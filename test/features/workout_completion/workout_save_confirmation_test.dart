import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/workout_session/models/active_session_state.dart';
import 'package:leon/features/workout_session/widgets/workout_summary_dialog.dart';
import 'package:leon/services/hive_service.dart';

import '../../helpers/memory_hive_service.dart';

void main() {
  testWidgets('confirmation waits for save and retains failure before retry', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    var calls = 0, storyRequests = 0;
    var fail = true;
    var gate = Completer<void>();
    bool? result;
    final session = ActiveSessionState(
      startTime: DateTime(2026, 11, 14),
      workoutId: 'saved_after_confirmation',
      splitName: 'Bench day',
      isActive: true,
      isPaused: true,
      exercises: const [
        ActiveExerciseState(
          exerciseId: 'bench',
          name: 'Barbell Bench Press',
          muscleGroup: 'Chest',
          equipment: 'barbell',
          sets: [
            ActiveSetState(
              setNumber: 1,
              weightKg: 40,
              reps: 10,
              isCompleted: true,
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [hiveServiceProvider.overrideWithValue(MemoryHiveService())],
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showModalBottomSheet<bool>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => WorkoutSummaryDialog(
                      session: session,
                      onStoryRequested: () => storyRequests++,
                      onConfirmedSave: () async {
                        calls++;
                        await gate.future;
                        if (fail) throw StateError('Storage unavailable');
                      },
                    ),
                  );
                },
                child: const Text('Review workout'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Review workout'));
    await tester.pumpAndSettle();
    final save = tester
        .widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Save & create story'),
        )
        .onPressed!;
    save();
    save();
    await tester.pump();
    expect(calls, 1);
    expect(result, isNull);
    expect(storyRequests, 0);
    expect(find.byType(WorkoutSummaryDialog), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not save.'), findsOneWidget);
    expect(result, isNull);
    expect(storyRequests, 0);
    expect(session.completedSetCount, 1);
    fail = false;
    gate = Completer<void>();
    await tester.ensureVisible(find.text('Save & create story'));
    await tester.tap(find.text('Save & create story'));
    await tester.pump();
    expect(calls, 2);
    gate.complete();
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(storyRequests, 1);
    expect(find.byType(WorkoutSummaryDialog), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
