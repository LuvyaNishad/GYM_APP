import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:leon/core/utils/measurement_units.dart';
import 'package:leon/features/workout_story/models/story_design.dart';
import 'package:leon/features/workout_story/providers/story_editor_provider.dart';
import 'package:leon/features/workout_story/rendering/story_renderer.dart';
import 'package:leon/features/workout_story/services/story_metrics.dart';
import 'package:leon/features/workout_story/services/story_templates.dart';
import 'package:leon/models/workout_model.dart';

WorkoutModel _workout() => WorkoutModel(
  id: 'session',
  userId: 'guest',
  name: 'An authored workout name',
  date: DateTime(2026, 11, 13),
  durationSeconds: 125,
  notes: 'Private injury notes',
  totalVolumeKg: 999999,
  exercises: const [
    WorkoutExercise(
      exerciseId: 'row',
      exerciseName: 'Single-arm dumbbell row',
      muscleGroup: 'Back',
      sets: [
        WorkoutSet(
          weightKg: 10,
          reps: 8,
          weightKgRight: 12,
          repsRight: 7,
          isPr: true,
        ),
        WorkoutSet(weightKg: 100, reps: 10, isWarmup: true, isPr: true),
      ],
    ),
    WorkoutExercise(
      exerciseId: 'press',
      exerciseName: 'Dumbbell press',
      muscleGroup: 'Chest',
      sets: [WorkoutSet(weightKg: 20, reps: 5)],
    ),
    WorkoutExercise(
      exerciseId: 'warmup',
      exerciseName: 'Warmup exercise',
      muscleGroup: 'Legs',
      isWarmup: true,
      sets: [WorkoutSet(weightKg: 500, reps: 50, isPr: true)],
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'saved metrics exclude warmups, include both sides, ignore cached volume',
    () {
      final metrics = StoryMetrics.fromWorkout(_workout());
      expect(metrics.values[StoryStat.volume], '264.0 kg');
      expect(metrics.values[StoryStat.sets], '2');
      expect(metrics.values[StoryStat.exercises], '2');
      expect(metrics.values[StoryStat.personalRecords], '1');
      expect(metrics.values[StoryStat.duration], '2 min');
      expect(
        StoryMetrics.fromWorkout(
          _workout(),
          units: const MeasurementUnits(weightUnit: 'lbs'),
        ).values[StoryStat.volume],
        '582.0 lbs',
      );
    },
  );

  test(
    'details select actual exercises and retain independent recorded sides',
    () {
      final metrics = StoryMetrics.fromWorkout(_workout());
      const layer = StoryLayer(
        id: 'detail',
        stat: StoryStat.exerciseSummary,
        exerciseIds: ['row'],
        showLabel: false,
      );
      final details = metrics.textFor(layer);
      expect(details, contains('Single-arm dumbbell row'));
      expect(details, contains('L: 10.0 kg × 8 reps / R: 12.0 kg × 7 reps'));
      expect(details, isNot(contains('Dumbbell press')));
      expect(details, isNot(contains('100.0')));
      expect(
        metrics.textFor(layer.copyWith(includeWeights: false)),
        isNot(contains('kg')),
      );
      expect(
        metrics.textFor(layer.copyWith(includeReps: false)),
        isNot(contains('reps')),
      );
      expect(
        metrics.textFor(
          layer.copyWith(includeReps: false, includeWeights: false),
        ),
        contains('1 working set'),
      );
    },
  );

  test(
    'design round-trip retains customization but contains no resolved stats',
    () {
      final design = StoryDesign(
        format: StoryFormat.portrait,
        background: const StoryBackground(
          kind: StoryBackgroundKind.photo,
          photoId: 'local-photo',
          focalX: .2,
          focalY: .8,
          brightness: .7,
          blur: 4,
        ),
        layers: [
          const StoryLayer(
            id: 'volume',
            stat: StoryStat.volume,
            x: .2,
            y: .7,
            width: .4,
            fontFamily: 'SpaceGrotesk',
            fontSize: 42,
            fontWeight: 500,
            color: Colors.white,
            italic: true,
            opacity: .8,
            rotation: .4,
            shadow: true,
            outline: true,
            panel: true,
          ),
          const StoryLayer(id: 'text', text: 'My caption', showLabel: false),
        ],
      );
      final encoded = jsonEncode(design.toJson());
      final restored = StoryDesign.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );
      expect(restored, design);
      expect(restored.layers.first.italic, true);
      expect(encoded, isNot(contains('264.0')));
      expect(encoded, isNot(contains(_workout().name)));
      expect(encoded, isNot(contains(_workout().notes!)));
      final translucent = design.copyWith(
        background: design.background.copyWith(
          color: Colors.white.withValues(alpha: .5),
        ),
      );
      final reopened = StoryDesign.fromJson(translucent.toJson());
      expect(reopened, translucent);
      expect(reopened.hashCode, translucent.hashCode);
    },
  );

  test(
    'bad serialized dimensions are bounded and future schemas are rejected',
    () {
      final layer = StoryLayer.fromJson({
        'id': 'x',
        'font_size': -1,
        'x': double.nan,
        'y': 99,
        'rotation': double.infinity,
        'width': 8,
        'opacity': -2,
      });
      expect(layer.fontSize, 18);
      expect(layer.x, .5);
      expect(layer.y, 1);
      expect(layer.width, 1);
      expect(layer.opacity, 0);
      expect(layer.rotation, 0);
      expect(
        () => StoryDesign.fromJson({'version': 2, 'layers': []}),
        throwsFormatException,
      );
      expect(() => StoryDesign(layers: [layer, layer]), throwsFormatException);
      expect(
        () => StoryDesign(
          layers: List.generate(41, (i) => layer.copyWith(id: '$i')),
        ),
        throwsFormatException,
      );
    },
  );

  test('one direct-manipulation gesture creates one reversible edit', () {
    final initial = StoryDesign(
      layers: const [StoryLayer(id: 'x', text: 'Hello')],
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final provider = storyEditorProvider(initial);
    final subscription = container.listen(provider, (_, __) {});
    addTearDown(subscription.close);
    final notifier = container.read(provider.notifier);
    notifier.select('x');
    notifier.beginGesture();
    notifier.updateLayer(initial.layers.first.copyWith(x: .6));
    notifier.updateLayer(initial.layers.first.copyWith(x: .7, rotation: .2));
    notifier.endGesture();
    expect(container.read(provider).dirty, true);
    notifier.undo();
    expect(container.read(provider).design, initial);
    expect(container.read(provider).dirty, false);
    expect(container.read(provider).canUndo, false);
    notifier.redo();
    expect(container.read(provider).selectedLayer!.x, .7);
    notifier.markSaved();
    expect(container.read(provider).dirty, false);
    notifier.delete('x');
    expect(container.read(provider).selectedLayer, null);
    notifier.undo();
    expect(container.read(provider).design.layers.length, 1);
    expect(container.read(provider).dirty, false);
  });

  test(
    'saving an older snapshot retains later edits and active gesture undo',
    () {
      final initial = StoryDesign(
        layers: const [StoryLayer(id: 'x', text: 'Hello')],
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final provider = storyEditorProvider(initial);
      final subscription = container.listen(provider, (_, __) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);
      notifier.beginGesture();
      notifier.updateLayer(initial.layers.first.copyWith(x: .6));
      final pendingSnapshot = container.read(provider).design;
      notifier.updateLayer(initial.layers.first.copyWith(x: .7));
      notifier.markSaved(pendingSnapshot);
      expect(notifier.isInteracting, true);
      expect(container.read(provider).design.layers.first.x, .7);
      expect(container.read(provider).dirty, true);
      notifier.endGesture();
      notifier.undo();
      expect(container.read(provider).design, initial);
      expect(container.read(provider).dirty, true);
      notifier.redo();
      final latest = container.read(provider).design;
      notifier.markSaved(latest);
      expect(container.read(provider).dirty, false);
    },
  );

  test(
    'duplicate layers have unique IDs and ordering is independently editable',
    () {
      final initial = StoryDesign(
        layers: const [
          StoryLayer(id: 'one', text: 'One'),
          StoryLayer(id: 'two', stat: StoryStat.sets),
        ],
      );
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final provider = storyEditorProvider(initial);
      final subscription = container.listen(provider, (_, __) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);
      notifier.duplicate('one');
      final copy = container.read(provider).selectedLayer!;
      expect(copy.id, isNot('one'));
      expect(copy.text, 'One');
      notifier.moveLayer(copy.id, -2);
      expect(container.read(provider).design.layers.first.id, copy.id);
      notifier.undo();
      expect(container.read(provider).design.layers.last.id, copy.id);
    },
  );

  test('six templates bind metrics without exposing saved name/date/notes', () {
    expect(StoryTemplates.all.length, 6);
    for (final template in StoryTemplates.all) {
      expect(template.design.layers.any((layer) => layer.stat != null), true);
      expect(
        template.design.layers.any(
          (layer) =>
              layer.stat == StoryStat.workoutName ||
              layer.stat == StoryStat.date,
        ),
        false,
      );
      expect(StoryDesign.fromJson(template.design.toJson()), template.design);
    }
  });

  test(
    'preset format adaptation retains the text floor and separates rows',
    () async {
      await StoryRenderer.ensureFonts();
      final metrics = StoryMetrics.fromWorkout(_workout());
      for (final template in StoryTemplates.all) {
        for (final format in StoryFormat.values) {
          final design = StoryTemplates.create(template.id, format: format);
          final renderer = StoryRenderer(design, metrics);
          expect(
            renderer.hasOverflow,
            false,
            reason: '${template.id}/${format.name}',
          );
          final bounds = design.layers.map(renderer.boundsFor).toList();
          for (var i = 0; i < bounds.length; i++) {
            expect(design.layers[i].fontSize, greaterThanOrEqualTo(18));
            for (var j = i + 1; j < bounds.length; j++) {
              expect(
                bounds[i].overlaps(bounds[j]),
                false,
                reason:
                    '${template.id}/${format.name}: ${design.layers[i].id} ${bounds[i]}/${design.layers[j].id} ${bounds[j]}',
              );
            }
          }
        }
      }
    },
  );

  test(
    'hit testing follows rotation and painter invalidation isolates backgrounds',
    () {
      final metrics = StoryMetrics.fromWorkout(_workout());
      const layer = StoryLayer(
        id: 'x',
        text: 'Hello',
        x: .5,
        y: .5,
        width: .2,
        rotation: math.pi / 2,
      );
      final design = StoryDesign(layers: const [layer]);
      final renderer = StoryRenderer(design, metrics);
      expect(renderer.hitTest(const Offset(180, 320))?.id, 'x');
      expect(renderer.hitTest(const Offset(0, 0)), null);
      final changed = StoryRenderer(
        design.copyWith(layers: [layer.copyWith(x: .6)]),
        metrics,
      );
      expect(
        StoryBackgroundPainter(
          changed,
        ).shouldRepaint(StoryBackgroundPainter(renderer)),
        false,
      );
      expect(
        StoryLayersPainter(changed).shouldRepaint(StoryLayersPainter(renderer)),
        true,
      );
      final bgChanged = StoryRenderer(
        design.copyWith(background: design.background.copyWith(glow: false)),
        metrics,
      );
      expect(
        StoryLayersPainter(
          bgChanged,
        ).shouldRepaint(StoryLayersPainter(renderer)),
        false,
      );
      expect(
        StoryBackgroundPainter(
          bgChanged,
        ).shouldRepaint(StoryBackgroundPainter(renderer)),
        true,
      );
    },
  );

  test(
    'overflow is visible to editor and missing-photo exports fail explicitly',
    () async {
      final metrics = StoryMetrics.fromWorkout(_workout());
      final renderer = StoryRenderer(
        StoryDesign(
          layers: const [StoryLayer(id: 'x', text: 'Long caption', x: 0)],
        ),
        metrics,
      );
      expect(renderer.hasOverflow, true);
      final missingPhoto = StoryRenderer(
        StoryDesign(
          background: const StoryBackground(
            kind: StoryBackgroundKind.photo,
            photoId: 'missing',
          ),
        ),
        metrics,
      );
      await expectLater(missingPhoto.png(), throwsStateError);
    },
  );
}
