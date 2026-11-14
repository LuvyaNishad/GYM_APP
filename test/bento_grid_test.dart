import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/theme/app_colors.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/dashboard/models/daily_telemetry_model.dart';
import 'package:leon/features/dashboard/widgets/calories_bento_card.dart';
import 'package:leon/features/dashboard/widgets/bento_edge_glow.dart';
import 'package:leon/features/dashboard/widgets/daily_workout_bento_card.dart';
import 'package:leon/features/dashboard/widgets/gym_contribution_chart.dart';
import 'package:leon/features/dashboard/widgets/retractable_calendar_header.dart';
import 'package:leon/features/dashboard/widgets/sleep_bento_card.dart';
import 'package:leon/features/dashboard/widgets/steps_bento_card.dart';
import 'package:leon/features/dashboard/widgets/water_bento_card.dart';
import 'package:leon/features/dashboard/providers/workout_rotation_provider.dart';
import 'package:leon/shared/widgets/glass_card.dart';

void main() {
  group('Dashboard Bento Grid & Retractable Header', () {
    testWidgets(
      'RetractableCalendarHeader renders greeting and date actions without a weekly summary row',
      (WidgetTester tester) async {
        DateTime? selectedDate;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: RetractableCalendarHeader(
                  userName: 'Leon',
                  initialExpanded: true,
                  onDateSelected: (d) => selectedDate = d,
                ),
              ),
            ),
          ),
        );

        // Verify branding and greeting
        expect(find.text('AEON'), findsOneWidget);
        expect(find.textContaining('Leon'), findsOneWidget);

        // Verify account circle is removed, calendar month button is present
        expect(find.byIcon(Icons.account_circle_outlined), findsNothing);
        expect(find.byIcon(Icons.calendar_month_outlined), findsOneWidget);

        // Keep the day picker visible without the weekly summary row.
        expect(find.textContaining('THIS WEEK'), findsNothing);
        expect(find.text('M'), findsWidgets);

        // Tap a day capsule to select date
        await tester.tap(find.text('M').first);
        await tester.pumpAndSettle();
        expect(selectedDate, isNotNull);
      },
    );

    testWidgets(
      'RetractableCalendarHeader highlights selected day in amber and marks logged sessions',
      (WidgetTester tester) async {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final loggedYesterday = today.subtract(const Duration(days: 1));

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: RetractableCalendarHeader(
                  userName: 'Leon',
                  initialExpanded: true,
                  loggedWorkoutDates: {loggedYesterday},
                ),
              ),
            ),
          ),
        );

        // Verify today's number is present
        expect(find.text('${today.day}'), findsOneWidget);

        final selectedBadges = tester
            .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
            .where(
              (c) =>
                  c.foregroundDecoration is BoxDecoration &&
                  ((c.foregroundDecoration as BoxDecoration).border as Border?)
                          ?.top
                          .color ==
                      AppColors.warning,
            );
        expect(selectedBadges, hasLength(1));
        expect(find.byIcon(Icons.check_rounded), findsNothing);
        if (today.weekday > 1) {
          final glows = tester
              .widgetList<CustomPaint>(find.byType(CustomPaint))
              .map((c) => c.painter)
              .whereType<BentoEdgeGlowPainter>();
          expect(glows.single.color, AppColors.activitySteps);
        }
      },
    );

    testWidgets(
      'RetractableCalendarHeader keeps attendance glow when selecting a completed day',
      (WidgetTester tester) async {
        final today = DateUtils.dateOnly(DateTime.now());
        final monday = today.subtract(Duration(days: today.weekday + 6));
        final missed = monday.add(const Duration(days: 1));
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: RetractableCalendarHeader(
                  userName: 'Leon',
                  selectedDate: monday,
                  loggedWorkoutDates: {monday},
                  scheduledWorkoutDates: {monday, missed},
                ),
              ),
            ),
          ),
        );
        expect(find.byIcon(Icons.check_rounded), findsNothing);
        final glows = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((c) => c.painter)
            .whereType<BentoEdgeGlowPainter>();
        expect(
          glows.map((p) => p.color),
          containsAll([AppColors.activitySteps, AppColors.activityMissed]),
        );
        final selected = tester
            .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
            .singleWhere(
              (c) =>
                  c.foregroundDecoration is BoxDecoration &&
                  ((c.foregroundDecoration as BoxDecoration).border as Border?)
                          ?.top
                          .color ==
                      AppColors.warning,
            );
        expect(
          (selected.decoration as BoxDecoration).color,
          AppColors.background,
        );
        final selectedGlow = tester
            .widgetList<CustomPaint>(
              find.descendant(
                of: find.byWidget(selected),
                matching: find.byType(CustomPaint),
              ),
            )
            .map((c) => c.painter)
            .whereType<BentoEdgeGlowPainter>()
            .single;
        expect(selectedGlow.color, AppColors.activitySteps);
        expect(selectedGlow.intensity, lessThan(1));
      },
    );

    testWidgets('GymContributionChart renders heatmap and day labels', (
      WidgetTester tester,
    ) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final loggedYesterday = today.subtract(const Duration(days: 1));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: GymContributionChart(
              loggedWorkoutDates: {loggedYesterday},
              weeksCount: 12,
            ),
          ),
        ),
      );

      // Verify activity header and day labels
      expect(find.text('WORKOUT ACTIVITY'), findsOneWidget);
      expect(find.text('1 gym day in the last 12 weeks'), findsOneWidget);
      expect(find.text('Mon'), findsOneWidget);
      expect(find.text('Wed'), findsOneWidget);
      expect(find.text('Fri'), findsOneWidget);
      expect(find.text('No workout'), findsOneWidget);
      expect(find.text('Gym day'), findsOneWidget);
      expect(find.text('Today'), findsNothing);
    });

    testWidgets('StepsBentoCard renders minimal step count and triggers tap', (
      WidgetTester tester,
    ) async {
      const telemetry = DailyTelemetry(
        steps: 8420,
        distanceKm: 6.12,
        hourlySteps: [100, 200, 500, 3902, 300, 400],
      );

      var tapped = false;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: StepsBentoCard(
                telemetry: telemetry,
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Steps'), findsOneWidget);
      expect(find.text('8420'), findsOneWidget);

      await tester.tap(find.text('Steps'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });

    testWidgets(
      'CaloriesBentoCard, WaterBentoCard, and SleepBentoCard render metrics and tap',
      (WidgetTester tester) async {
        const telemetry = DailyTelemetry(
          calories: 2390,
          caloriesGoal: 3000,
          waterMl: 2750,
          waterGoalMl: 3500,
          sleepHours: 7.5,
          sleepGoalHours: 8.0,
        );

        var calTapped = false;
        var waterTapped = false;
        var sleepTapped = false;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: Column(
                  children: [
                    CaloriesBentoCard(
                      telemetry: telemetry,
                      onTap: () => calTapped = true,
                    ),
                    WaterBentoCard(
                      telemetry: telemetry,
                      onTap: () => waterTapped = true,
                    ),
                    SleepBentoCard(
                      telemetry: telemetry,
                      onTap: () => sleepTapped = true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('Calories'), findsOneWidget);
        expect(find.text('2390 kcal'), findsOneWidget);
        expect(find.text('Active burn · Manual log'), findsOneWidget);
        expect(find.text('Water'), findsOneWidget);
        expect(find.text('2750 ml'), findsOneWidget);
        expect(find.text('of 3500 ml today'), findsOneWidget);
        expect(find.text('Sleep'), findsOneWidget);
        expect(find.text('7.5 h'), findsOneWidget);
        expect(find.text('Manual log · last night'), findsOneWidget);

        await tester.tap(find.text('Calories'));
        await tester.pumpAndSettle();
        expect(calTapped, isTrue);

        await tester.tap(find.text('Water'));
        await tester.pumpAndSettle();
        expect(waterTapped, isTrue);

        await tester.tap(find.text('Sleep'));
        await tester.pumpAndSettle();
        expect(sleepTapped, isTrue);
      },
    );

    testWidgets('Tapping StepsBentoCard opens StepsDetailSheet modal', (
      WidgetTester tester,
    ) async {
      const telemetry = DailyTelemetry(
        steps: 8420,
        distanceKm: 6.12,
        hourlySteps: [100, 200, 500, 3902, 300, 400],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(body: StepsBentoCard(telemetry: telemetry)),
          ),
        ),
      );

      await tester.tap(find.text('Steps'));
      await tester.pumpAndSettle();

      expect(find.text('Steps'), findsWidgets);
      expect(find.text('Edit step goal'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('7d'), findsOneWidget);
      expect(find.text('30d'), findsOneWidget);
    });

    testWidgets(
      'DailyWorkoutBentoCard is clutter-free and opens detail modal on tap',
      (WidgetTester tester) async {
        var commenced = false;

        final container = ProviderContainer();
        container.read(workoutRotationProvider.notifier).selectDayByIndex(0);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.dark,
              home: Scaffold(
                body: DailyWorkoutBentoCard(
                  onStartWorkout: () => commenced = true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('NEXT WORKOUT'), findsOneWidget);
        expect(find.text('Push Day A'), findsOneWidget);
        expect(find.textContaining('5 exercises'), findsOneWidget);
        expect(find.text('START WORKOUT'), findsOneWidget);
        expect(find.textContaining('TARGET RPE'), findsNothing);
        expect(find.textContaining('5 EXERCISES'), findsNothing);

        // Tap START WORKOUT directly from card
        await tester.tap(find.text('START WORKOUT'));
        await tester.pumpAndSettle();
        expect(commenced, isTrue);

        // Tap card body to open detail sheet
        await tester.tap(find.text('Push Day A'));
        await tester.pumpAndSettle();

        expect(find.text('EDIT'), findsOneWidget);
        expect(find.text('Barbell Bench Press'), findsOneWidget);
        expect(find.textContaining('3 sets ×'), findsWidgets);
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      },
    );

    testWidgets(
      'DailyWorkoutBentoCard uses a static thin rim and shared glass blur',
      (WidgetTester tester) async {
        final container = ProviderContainer();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.dark,
              home: const Scaffold(body: DailyWorkoutBentoCard()),
            ),
          ),
        );

        final glassCard = tester.widget<GlassCard>(
          find.byType(GlassCard).first,
        );
        expect(glassCard.border, isFalse);
        expect(glassCard.blur, isTrue);
        expect(glassCard.sharedBackdrop, isTrue);
        expect(glassCard.repaintBoundary, isTrue);
        expect(glassCard.glowColor, isNull);
        expect(glassCard.surfacePainter, isA<BentoEdgeGlowPainter>());

        final customPaints = tester.widgetList<CustomPaint>(
          find.byType(CustomPaint),
        );
        expect(
          customPaints.any(
            (cp) => cp.foregroundPainter is AcrylicStreakPainter,
          ),
          isFalse,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      },
    );
  });
}
