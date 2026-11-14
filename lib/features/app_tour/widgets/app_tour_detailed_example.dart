import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../models/app_tour_step.dart';

/// Non-interactive illustrations of the actual editor/session controls.
class AppTourDetailedExample extends StatelessWidget {
  const AppTourDetailedExample({super.key, required this.example});
  final AppTourExample example;

  @override
  Widget build(BuildContext context) {
    final parts = switch (example) {
      AppTourExample.routineName => [
        _field('Routine name', 'My training', true),
        _line('Workout day', 'Push day', Icons.expand_more_rounded, true),
        _action('ADD WORKOUT DAY', Icons.add_rounded),
      ],
      AppTourExample.addExercises => [
        _line('Push day', 'No exercises yet', Icons.fitness_center_rounded),
        _action('ADD EXERCISES', Icons.add_rounded, true),
        _field('Search exercises', 'Bench press', false),
        _line(
          'Bench press',
          'Chest · Barbell',
          Icons.check_circle_outline_rounded,
        ),
        _action('ADD 1 EXERCISE', Icons.add_rounded, true),
      ],
      AppTourExample.exerciseTargets => [
        _line(
          'Bench press',
          '3 sets × 8–12 reps · 90s rest',
          Icons.drag_indicator_rounded,
          true,
        ),
        _field('Sets', '3', true),
        _field('Rep range', '8–12', true),
        _field('Starting weight / rest', '40 kg / 90 seconds', true),
      ],
      AppTourExample.saveRoutine => [
        _line(
          'Use as my default routine',
          'Home and Start Workout will use this routine.',
          Icons.check_box_rounded,
          true,
        ),
        _action('SAVE & USE ROUTINE', Icons.check_rounded, true),
      ],
      AppTourExample.openExercise => [
        _line(
          'Bench press',
          'Tap this heading to expand the set table.',
          Icons.expand_more_rounded,
          true,
        ),
        const _SetExample(),
        _action('ADD EXERCISE', Icons.add_rounded),
      ],
      AppTourExample.editSet => [const _SetExample(edit: true)],
      AppTourExample.setOptions => [
        const _SetExample(options: true),
        _line(
          'Set type',
          'Working · Warmup · Drop set · Failure',
          Icons.tune_rounded,
        ),
        _line('Optional effort', '2 RIR / RPE 8', Icons.speed_rounded),
      ],
      AppTourExample.completeSet => [const _SetExample(complete: true)],
      AppTourExample.restTools => [
        _field('Rest remaining', '01:30', true),
        _action('Pause · Add time · Skip', Icons.timer_outlined, true),
        _line(
          'Exercise options',
          'Plate calculator · Tempo pacer',
          Icons.more_vert_rounded,
          true,
        ),
      ],
      AppTourExample.finishWorkout => [
        _action('Finish', Icons.done_all_rounded, true),
        _line(
          'Workout recap',
          'Review your completed sets before saving.',
          Icons.fact_check_outlined,
        ),
        _action('Save workout', Icons.save_outlined, true),
        _action('Resume workout', Icons.play_arrow_rounded),
      ],
      AppTourExample.sharing => [
        _line(
          'Workout complete',
          'Your saved summary and earned milestones.',
          Icons.emoji_events_outlined,
        ),
        _action('Create story', Icons.auto_awesome_outlined, true),
        _line(
          'Preview your design',
          'Save or share a PNG after editing.',
          Icons.image_outlined,
        ),
      ],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          parts[i],
        ],
      ],
    );
  }
}

Widget _field(String label, String value, bool highlight) => _frame(
  highlight: highlight,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppTypography.bodySmall),
      const SizedBox(height: 6),
      Text(
        value,
        style: AppTypography.monoSmall.copyWith(color: AppColors.textPrimary),
      ),
    ],
  ),
);

Widget _action(String label, IconData icon, [bool highlight = false]) =>
    _line(label, null, icon, highlight);

Widget _line(
  String title,
  String? subtitle,
  IconData icon, [
  bool highlight = false,
]) => _frame(
  highlight: highlight,
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Icon(
        icon,
        size: 22,
        color: highlight ? AppColors.primary : AppColors.textSecondary,
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 5),
              Text(subtitle, style: AppTypography.bodySmall),
            ],
          ],
        ),
      ),
    ],
  ),
);

Widget _frame({required Widget child, bool highlight = false}) => DecoratedBox(
  decoration: BoxDecoration(
    color: highlight ? AppColors.selectedSurface : AppColors.background,
    borderRadius: BorderRadius.circular(10),
    border: Border.all(
      color: highlight ? AppColors.primary : AppColors.subtleBorder,
      width: highlight ? 1.5 : 1,
    ),
  ),
  child: Padding(padding: const EdgeInsets.all(12), child: child),
);

class _SetExample extends StatelessWidget {
  const _SetExample({
    this.edit = false,
    this.options = false,
    this.complete = false,
  });
  final bool edit, options, complete;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth >= 260 &&
          MediaQuery.textScalerOf(context).scale(1) <= 1.3) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 80,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 50,
                    child: _frame(
                      highlight: options,
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('SET', style: AppTypography.labelSmall),
                          SizedBox(height: 6),
                          Text('1', style: AppTypography.monoSmall),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: _field('Weight (kg)', '40', edit)),
                  const SizedBox(width: 8),
                  Expanded(child: _field('Reps', '10', edit)),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 50,
                    child: _frame(
                      highlight: complete,
                      child: Center(
                        child: Icon(
                          complete
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 22,
                          color: complete
                              ? AppColors.primary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              edit
                  ? 'Edit the weight and reps in this row.'
                  : options
                  ? 'Tap the set number to choose type or effort.'
                  : complete
                  ? 'Tap the check at the end of this row.'
                  : 'One row contains one set: weight, reps and a completion check.',
              style: AppTypography.bodySmall,
            ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _line(
            'Set 1',
            options ? 'Tap the set number for its options.' : 'Working set',
            Icons.tag_rounded,
            options,
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final sideBySide =
                  constraints.maxWidth >= 260 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.3;
              final width = sideBySide
                  ? (constraints.maxWidth - 8) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: width,
                    child: _field('Weight (kg)', '40', edit),
                  ),
                  SizedBox(width: width, child: _field('Reps', '10', edit)),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          _line(
            'Completion check',
            complete
                ? 'Tap after entering your actual weight and reps.'
                : 'Not completed yet',
            complete
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            complete,
          ),
        ],
      );
    },
  );
}
