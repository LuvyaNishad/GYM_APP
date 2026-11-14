import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/providers/local_date_provider.dart';
import 'package:leon/core/theme/app_colors.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/dashboard/models/daily_telemetry_model.dart';
import 'package:leon/features/dashboard/providers/habit_log_provider.dart';
import 'package:leon/features/dashboard/widgets/activity_metric_card.dart';
import 'package:leon/features/dashboard/widgets/bento_metric_chart.dart';
import 'package:leon/features/dashboard/widgets/steps_bento_card.dart';
import 'package:leon/features/dashboard/widgets/calories_bento_card.dart';
import 'package:leon/features/dashboard/widgets/water_bento_card.dart';
import 'package:leon/features/dashboard/widgets/sleep_bento_card.dart';
import 'package:leon/services/hive_service.dart';
import '../../helpers/memory_hive_service.dart';

BentoMetricPainter painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((w) => w.painter)
    .whereType<BentoMetricPainter>()
    .first;

void main() {
  testWidgets(
    'entrance is once per session, resume and remount retain the final graph',
    (tester) async {
      final session = BentoMotionSession();
      final container = ProviderContainer(
        overrides: [bentoMotionSessionProvider.overrideWithValue(session)],
      );
      Future<void> mount({
        bool shown = true,
        bool enabled = true,
        bool reduced = false,
        double value = .6,
      }) async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: const Size(800, 600),
                  disableAnimations: reduced,
                ),
                child: TickerMode(
                  enabled: enabled,
                  child: Center(
                    child: shown
                        ? SizedBox(
                            width: 52,
                            height: 32,
                            child: BentoMetricChart(
                              data: BentoChartData(BentoChartKind.water, [
                                value,
                              ]),
                              color: AppColors.activityWater,
                              description: 'Water',
                            ),
                          )
                        : const SizedBox(),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      await mount();
      expect(painter(tester).motion.value, 0);
      final firstPainter = painter(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(painter(tester).motion.value, inExclusiveRange(0, 1));
      expect(
        painter(tester),
        same(firstPainter),
        reason: 'Animation repaints the canvas without rebuilding widgets.',
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(painter(tester).motion.value, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(painter(tester).motion.value, 1);
      await mount(shown: false);
      await mount();
      expect(painter(tester).motion.value, 1);
      await mount(value: .8);
      expect(painter(tester).entrance, isFalse);
      expect(painter(tester).from.single, .6);
      await tester.pump(const Duration(milliseconds: 120));
      final before = painter(tester);
      final drawn = BentoMetricPainter.interpolate(
        before.from,
        before.data.values,
        before.motion.value,
        false,
        BentoChartKind.water,
      ).single!;
      await mount(value: .9);
      expect(painter(tester).from.single, closeTo(drawn, .0001));
      await mount(enabled: false, value: 1);
      expect(painter(tester).motion.value, 1);
      await mount(enabled: true, value: 1);
      expect(painter(tester).motion.value, 1);
      await mount(reduced: true, value: .2);
      expect(painter(tester).motion.value, 1);
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    },
  );

  testWidgets(
    'scrolling a chart offscreen settles it and returning does not replay',
    (tester) async {
      final controller = ScrollController();
      final container = ProviderContainer(
        overrides: [
          bentoMotionSessionProvider.overrideWithValue(BentoMotionSession()),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                controller: controller,
                child: Column(
                  children: [
                    SizedBox(
                      width: 52,
                      height: 32,
                      child: BentoMetricChart(
                        data: BentoChartData(BentoChartKind.steps, [
                          2,
                          4,
                          null,
                          6,
                          1,
                          7,
                          5,
                        ]),
                        color: AppColors.activitySteps,
                        description: 'Steps',
                      ),
                    ),
                    const SizedBox(height: 1800),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      controller.jumpTo(600);
      await tester.pump();
      expect(painter(tester).motion.value, 1);
      controller.jumpTo(0);
      await tester.pump();
      expect(painter(tester).motion.value, 1);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      container.dispose();
    },
  );

  test(
    'missing samples stay missing and transitions never overshoot the measurement',
    () {
      for (final kind in BentoChartKind.values) {
        for (var tick = 0; tick <= 100; tick++) {
          final values = BentoMetricPainter.interpolate(
            [0, null, 0],
            [.3, null, .8],
            tick / 100,
            true,
            kind,
          );
          expect(values[0], inInclusiveRange(0, .3));
          expect(values[1], isNull);
          expect(values[2], inInclusiveRange(0, .8));
        }
      }
      expect(
        BentoChartData(BentoChartKind.calories, [double.nan, null, -1]).values,
        [null, null, 0],
      );
    },
  );

  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets('four card grid gives charts room at ${width.toInt()}', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
      for (final family in ['Outfit', 'JetBrainsMono']) {
        final fonts = FontLoader(family);
        for (final weight in ['Regular', 'Medium', 'Bold']) {
          fonts.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
        }
        await fonts.load();
      }
      final now = DateTime(2026, 11, 11);
      final history = {
        for (var i = 0; i < 6; i++)
          habitDateKey(DateTime(2026, 11, 5 + i)): [
            2400,
            6200,
            3900,
            8100,
            5700,
            7000,
          ][i],
      };
      final hive = MemoryHiveService();
      hive.settings[HabitLogNotifier.storageKey] = jsonEncode(
        HabitLog(
          days: {
            for (var i = 0; i < 6; i++)
              habitDateKey(DateTime(2026, 11, 5 + i)): DayHabits(
                calories: [230, 310, 180, 410, 290, 350][i],
                caloriesLogged: true,
              ),
          },
        ).toJson(),
      );
      final data = DailyTelemetry(
        steps: 7842,
        stepsSource: 'Phone',
        historicalDays: history,
        calories: 450,
        waterMl: 1750,
        sleepHours: 7.5,
      );
      final container = ProviderContainer(
        overrides: [
          hiveServiceProvider.overrideWithValue(hive),
          localDateProvider.overrideWithValue(now),
          bentoMotionSessionProvider.overrideWithValue(BentoMotionSession()),
        ],
      );
      final key = GlobalKey();
      Widget grid(List<Widget> cards) => Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 12),
                Expanded(child: cards[1]),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[2]),
                const SizedBox(width: 12),
                Expanded(child: cards[3]),
              ],
            ),
          ),
        ],
      );
      Future<void> mount(List<Widget> cards) => tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.dark,
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 900),
                    textScaler: TextScaler.linear(width == 320 ? 2 : 1),
                  ),
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: BackdropGroup(child: grid(cards)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final cards = <Widget>[
        StepsBentoCard(telemetry: data, onTap: () {}),
        CaloriesBentoCard(telemetry: data, onTap: () {}),
        WaterBentoCard(telemetry: data, onTap: () {}),
        SleepBentoCard(telemetry: data, onTap: () {}),
      ];
      await mount(cards);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final metrics = tester
          .widgetList<ActivityMetricCard>(find.byType(ActivityMetricCard))
          .toList();
      expect(
        metrics.map((c) => c.chart!.kind).toSet(),
        BentoChartKind.values.toSet(),
      );
      final cardFinder = find.byType(ActivityMetricCard);
      for (var i = 0; i < metrics.length; i++) {
        final card = cardFinder.at(i);
        final bounds = tester.getRect(card);
        final chart = tester.getRect(
          find.descendant(of: card, matching: find.byType(BentoMetricChart)),
        );
        final caption = tester.getRect(
          find.descendant(of: card, matching: find.text(metrics[i].caption)),
        );
        expect(chart.top - caption.bottom, greaterThanOrEqualTo(14));
        expect(chart.height, 52);
        expect(chart.width, greaterThan(90));
        expect(bounds.contains(chart.topLeft), isTrue);
        expect(bounds.contains(chart.bottomRight), isTrue);
        if (width == 390) {
          expect(bounds.height / bounds.width, inInclusiveRange(.95, 1.2));
        }
      }
      if (const bool.fromEnvironment('CAPTURE_BENTO')) {
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/bento_spacing/grid_${width.toInt()}.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    });
  }
}
