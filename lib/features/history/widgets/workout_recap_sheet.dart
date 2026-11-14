import 'package:flutter/material.dart';

import '../../../models/workout_model.dart';
import '../../workout_story/screens/workout_story_screen.dart';

/// Retains the existing History entry point while opening the full editor.
Future<void> showWorkoutRecapSheet(
  BuildContext context,
  WorkoutModel workout,
) => showWorkoutStoryEditor(context, workout);
