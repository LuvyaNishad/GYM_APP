import 'package:flutter/material.dart';

import 'app_tour_mode.dart';

enum AppTourTarget {
  routineLibrary,
  startWorkout,
  exerciseSearch,
  historySegments,
}

enum AppTourExample {
  routineName,
  addExercises,
  exerciseTargets,
  saveRoutine,
  openExercise,
  editSet,
  setOptions,
  completeSet,
  restTools,
  finishWorkout,
  sharing,
}

class AppTourStep {
  const AppTourStep({
    required this.section,
    required this.title,
    required this.body,
    required this.tabIndex,
    required this.icon,
    this.isPreview = false,
    this.target,
    this.example,
    this.highlight,
  });

  final String section, title, body;
  final int tabIndex;
  final IconData icon;
  final bool isPreview;
  final AppTourTarget? target;
  final AppTourExample? example;
  final String? highlight;
}

const appTourSteps = <AppTourStep>[
  AppTourStep(
    section: 'Home',
    title: 'Your day, at a glance',
    body:
        'Find your next workout, calendar, recovery and daily activity here. Open an activity card for its history and goals.',
    tabIndex: 0,
    icon: Icons.home_outlined,
  ),
  AppTourStep(
    section: 'Workouts',
    title: 'Build your training',
    body:
        'Choose a training split or build your own routine. Arrange exercises and set the routine you want to follow.',
    tabIndex: 1,
    icon: Icons.fitness_center_rounded,
  ),
  AppTourStep(
    section: 'During a workout',
    title: 'Log a set. Keep moving.',
    body:
        'Record weights, reps and effort as you train. Rest, plate calculations and tempo tools stay close at hand.',
    tabIndex: 1,
    icon: Icons.checklist_rounded,
    isPreview: true,
  ),
  AppTourStep(
    section: 'Exercises',
    title: 'Find your next exercise',
    body:
        'Search the library for exercise guides and alternatives. Save favourites so they are easy to find again.',
    tabIndex: 2,
    icon: Icons.search_rounded,
  ),
  AppTourStep(
    section: 'History & progress',
    title: 'See what is improving',
    body:
        'Review saved sessions, attendance and strength charts. Personal records come from improvements over your earlier workouts.',
    tabIndex: 3,
    icon: Icons.insights_rounded,
  ),
  AppTourStep(
    section: 'Finish & sharing',
    title: 'Keep the moment',
    body:
        'Saving a workout opens your summary, new personal bests and badges. Create an editable story to save or share as a PNG.',
    tabIndex: 3,
    icon: Icons.auto_awesome_outlined,
    isPreview: true,
  ),
  AppTourStep(
    section: 'Account',
    title: 'Make AEON yours',
    body:
        'Adjust goals, units, sound and vibration. Back up your data, view reports and manage sync and privacy here.',
    tabIndex: 4,
    icon: Icons.person_outline_rounded,
  ),
];

const detailedAppTourSteps = <AppTourStep>[
  AppTourStep(
    section: 'Home',
    title: 'Start with your day',
    tabIndex: 0,
    icon: Icons.home_outlined,
    body:
        'Home brings together your next workout, calendar, recovery and daily activity. This tour will show you how to build a routine and log your first session. Examples are read-only: nothing is saved to your workouts.',
  ),
  AppTourStep(
    section: 'Build a workout',
    title: 'Open your routine library',
    tabIndex: 1,
    icon: Icons.folder_open_outlined,
    target: AppTourTarget.routineLibrary,
    highlight: 'Routine library',
    body:
        'In Workouts, open Routine library. Tap CREATE ROUTINE to build from scratch, or expand a template and choose Customize. A routine is your plan; each workout day contains its own exercises.',
  ),
  AppTourStep(
    section: 'Create a routine',
    title: 'Name it and choose your days',
    tabIndex: 1,
    icon: Icons.edit_outlined,
    isPreview: true,
    example: AppTourExample.routineName,
    highlight: 'Routine name and workout day',
    body:
        'Give your routine a name, such as My training. Choose how many days a week you want to train. Open a workout day to rename it, or use ADD WORKOUT DAY for another session. Mark a day as a rest day if needed.',
  ),
  AppTourStep(
    section: 'Build a workout',
    title: 'Add your exercises',
    tabIndex: 1,
    icon: Icons.add_rounded,
    isPreview: true,
    example: AppTourExample.addExercises,
    highlight: 'ADD EXERCISES',
    body:
        'Inside a workout day, tap ADD EXERCISES. Search by exercise, muscle or equipment and select the results you want. Tap ADD at the bottom of the picker to confirm the selected exercises. They are added to that day in your draft.',
  ),
  AppTourStep(
    section: 'Build a workout',
    title: 'Set targets and exercise order',
    tabIndex: 1,
    icon: Icons.tune_rounded,
    isPreview: true,
    example: AppTourExample.exerciseTargets,
    highlight: 'Exercise row and drag handle',
    body:
        'Tap an exercise row in the routine editor to change its set count, rep range, starting weight and rest time. Drag the handle beside an exercise to change its order. These are starting targets; you can adjust actual weights and reps while training.',
  ),
  AppTourStep(
    section: 'Save your routine',
    title: 'Choose the plan Home will use',
    tabIndex: 1,
    icon: Icons.check_circle_outline_rounded,
    isPreview: true,
    example: AppTourExample.saveRoutine,
    highlight: 'Use as my default routine',
    body:
        'Keep Use as my default routine checked and tap SAVE & USE ROUTINE to use this plan for your next workout. Uncheck it to save the routine without changing your current plan. Later, use Use as default in your library or Switch in Workouts.',
  ),
  AppTourStep(
    section: 'Start training',
    title: 'Start the workout you want',
    tabIndex: 0,
    icon: Icons.play_arrow_rounded,
    target: AppTourTarget.startWorkout,
    highlight: 'START WORKOUT / VIEW PLAN',
    body:
        'On a training day, check the workout name on Home and tap START WORKOUT. If it shows VIEW PLAN for a rest day, open the plan and choose a training day instead. Tap the workout card to inspect exercises or choose another day. Start freestyle workout in Workouts starts an unplanned session. The tour will not start a real workout.',
  ),
  AppTourStep(
    section: 'During a workout',
    title: 'Open an exercise to see its sets',
    tabIndex: 1,
    icon: Icons.expand_more_rounded,
    isPreview: true,
    example: AppTourExample.openExercise,
    highlight: 'Exercise heading',
    body:
        'During a session, tap an exercise heading to expand its set table. Each row is one set. Expand the exercise you are doing, and work down its rows. Use ADD EXERCISE at the end of the list to add another movement.',
  ),
  AppTourStep(
    section: 'Change a set',
    title: 'Tap weight or reps to edit',
    tabIndex: 1,
    icon: Icons.edit_note_rounded,
    isPreview: true,
    example: AppTourExample.editSet,
    highlight: 'Weight and reps fields',
    body:
        'Tap the weight field and enter the load you actually used, then tap reps and enter your completed reps. You can change the values before checking the set off. Updating a working weight can prefill untouched later sets; completed or manually edited sets keep their values.',
  ),
  AppTourStep(
    section: 'Set options',
    title: 'Tap the set number for more',
    tabIndex: 1,
    icon: Icons.more_horiz_rounded,
    isPreview: true,
    example: AppTourExample.setOptions,
    highlight: 'Set number',
    body:
        'Tap the set number to open its options. Choose Working, Warmup, Drop set or Failure and optionally record effort using RIR or RPE. RIR means reps you had left; RPE describes how hard the set felt. Use these when they help explain your training.',
  ),
  AppTourStep(
    section: 'Log a set',
    title: 'Check it off when you finish',
    tabIndex: 1,
    icon: Icons.check_rounded,
    isPreview: true,
    example: AppTourExample.completeSet,
    highlight: 'Completion check',
    body:
        'After checking your weight and reps, tap the check at the end of the row to mark the set complete. The completed set contributes to your saved workout. Tap it again to undo completion if you checked the wrong row, then correct its values.',
  ),
  AppTourStep(
    section: 'Rest and tools',
    title: 'Rest, then move to the next set',
    tabIndex: 1,
    icon: Icons.timer_outlined,
    isPreview: true,
    example: AppTourExample.restTools,
    highlight: 'Rest timer and exercise options',
    body:
        'Completing a set starts its rest timer. Use pause, add time or Skip on the timer as needed. Open the exercise options menu for the Plate calculator or Tempo pacer. Your rest duration, sound and vibration preferences are adjustable in Account.',
  ),
  AppTourStep(
    section: 'Finish and save',
    title: 'Review, then save your session',
    tabIndex: 1,
    icon: Icons.done_all_rounded,
    isPreview: true,
    example: AppTourExample.finishWorkout,
    highlight: 'Finish, then Save workout',
    body:
        'After logging your sets, tap Finish at the top of the session. Review the recap, then choose Save workout to keep it in History. You can resume training from the recap if you are not done. Saving opens your summary, personal bests and earned badges.',
  ),
  AppTourStep(
    section: 'Exercise library',
    title: 'Find guides and alternatives',
    tabIndex: 2,
    icon: Icons.search_rounded,
    target: AppTourTarget.exerciseSearch,
    highlight: 'Exercise search',
    body:
        'Search by exercise, muscle or equipment. Tap a result for its guide, and favourite useful exercises for later. During a workout, Exercise options > Replace exercise lets you choose an alternative for that session.',
  ),
  AppTourStep(
    section: 'History and progress',
    title: 'Find what you saved',
    tabIndex: 3,
    icon: Icons.insights_rounded,
    target: AppTourTarget.historySegments,
    highlight: 'Sessions, Overload and Radar',
    body:
        'Sessions shows your saved workouts; select a date in the calendar to filter them. Open a session to inspect or edit its logged sets. Overload shows strength progress and records; Radar shows muscle balance. These views use your saved training data.',
  ),
  AppTourStep(
    section: 'Share a workout',
    title: 'Make a story from your session',
    tabIndex: 3,
    icon: Icons.auto_awesome_outlined,
    isPreview: true,
    example: AppTourExample.sharing,
    highlight: 'Create story',
    body:
        'Choose Create story after saving, or from a saved workout in History. Pick a template, edit the layout or add a photo, then preview and save or share the PNG. Story design edits do not change your workout history.',
  ),
  AppTourStep(
    section: 'Account',
    title: 'Set it up for the way you train',
    tabIndex: 4,
    icon: Icons.person_outline_rounded,
    body:
        'Account holds your goals, units, rest preferences, sound, vibration, backup and sync controls. You can replay either tour from Help & Privacy > App tour whenever you need a reminder. You are ready to build and log your own workout.',
  ),
];

List<AppTourStep> appTourStepsFor(AppTourMode? mode) =>
    mode == AppTourMode.detailed ? detailedAppTourSteps : appTourSteps;
