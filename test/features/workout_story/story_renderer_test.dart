import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:leon/core/theme/app_colors.dart';
import 'package:leon/features/workout_story/models/story_design.dart';
import 'package:leon/features/workout_story/rendering/story_renderer.dart';
import 'package:leon/features/workout_story/services/story_metrics.dart';
import 'package:leon/features/workout_story/services/story_templates.dart';
import 'package:leon/models/workout_model.dart';

void main() {
  testWidgets(
    'actual PNGs render all templates, formats and a transformed photo design',
    (tester) async {
      final workout = WorkoutModel(
        id: 'render',
        userId: 'fixture',
        name: 'Evening strength',
        date: DateTime(2026, 11, 13),
        durationSeconds: 3120,
        exercises: const [
          WorkoutExercise(
            exerciseId: 'bench',
            exerciseName: 'Bench press',
            muscleGroup: 'Chest',
            sets: [
              WorkoutSet(weightKg: 70, reps: 8, isPr: true),
              WorkoutSet(weightKg: 70, reps: 8),
              WorkoutSet(weightKg: 70, reps: 8),
            ],
          ),
        ],
      );
      final metrics = StoryMetrics.fromWorkout(workout);
      final output = Directory('build/story_core');
      await tester.runAsync(() async {
        await output.create(recursive: true);
        await StoryRenderer.ensureFonts();
        for (final template in StoryTemplates.all) {
          final renderer = StoryRenderer(template.design, metrics);
          final png = await renderer.png();
          expect(png.length, greaterThan(10000));
          final header = ByteData.sublistView(png);
          expect(header.getUint32(16), 1080);
          expect(header.getUint32(20), 1920);
          await File('${output.path}/${template.id}.png').writeAsBytes(png);
        }
        for (final format in [StoryFormat.square, StoryFormat.portrait]) {
          final renderer = StoryRenderer(
            StoryTemplates.create('sage', format: format),
            metrics,
          );
          final png = await renderer.png();
          final header = ByteData.sublistView(png);
          expect(header.getUint32(20), format.pixelHeight);
          await File('${output.path}/${format.name}.png').writeAsBytes(png);
        }
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 500, 700),
          Paint()
            ..shader = const LinearGradient(
              colors: [AppColors.primary, AppColors.onyx],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(const Rect.fromLTWH(0, 0, 500, 700)),
        );
        final picture = recorder.endRecording();
        final photo = await picture.toImage(500, 700);
        try {
          final design = StoryDesign(
            background: const StoryBackground(
              kind: StoryBackgroundKind.photo,
              photoId: 'fixture',
              blur: 2,
              focalX: .3,
              zoom: 1.2,
            ),
            layers: const [
              StoryLayer(
                id: 'text',
                text: 'Élan — stronger today',
                x: .5,
                y: .32,
                width: .85,
                fontFamily: 'PlusJakartaSans',
                italic: true,
                rotation: -.15,
                shadow: true,
                outline: true,
                panel: true,
              ),
              StoryLayer(
                id: 'volume',
                stat: StoryStat.volume,
                y: .75,
                fontFamily: 'SpaceGrotesk',
                fontSize: 36,
              ),
            ],
          );
          final png = await StoryRenderer(design, metrics, photo: photo).png();
          expect(png.length, greaterThan(10000));
          await File('${output.path}/photo.png').writeAsBytes(png);
        } finally {
          photo.dispose();
          picture.dispose();
        }
      });
    },
  );
}
