import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/app_tour/models/app_tour_step.dart';
import 'package:leon/features/app_tour/widgets/app_tour_overlay.dart';
import 'package:leon/features/app_tour/widgets/app_tour_preview.dart';
import 'package:leon/features/app_tour/widgets/app_tour_choice.dart';
import 'package:leon/features/app_tour/models/app_tour_mode.dart';

Widget tourTestApp(
  Widget overlay, {
  double scale = 1,
  bool reduced = false,
  bool contrast = false,
  Widget? background,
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
  home: Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [background ?? const SizedBox.shrink(), overlay],
    ),
  ),
);

void main() {
  testWidgets(
    'tour choice offers both paths and stays readable at double text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      AppTourMode? selected;
      await tester.pumpWidget(
        tourTestApp(
          AppTourChoice(onChoose: (mode) => selected = mode, onSkip: () {}),
          scale: 2,
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('tour-choice-detailed')),
      );
      await tester.tap(find.byKey(const ValueKey('tour-choice-detailed')));
      expect(selected, AppTourMode.detailed);
      await tester.ensureVisible(
        find.byKey(const ValueKey('tour-choice-overview')),
      );
      await tester.tap(find.byKey(const ValueKey('tour-choice-overview')));
      expect(selected, AppTourMode.overview);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'all detailed stops retain fixed controls and scrollable read-only examples',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (var step = 0; step < detailedAppTourSteps.length; step++) {
        await tester.pumpWidget(
          tourTestApp(
            AppTourOverlay(
              mode: AppTourMode.detailed,
              step: step,
              targetRect: const Rect.fromLTWH(8, 568, 58, 64),
              onNext: () {},
              onBack: () {},
              onSkip: () {},
            ),
            scale: 2,
            reduced: true,
          ),
        );
        await tester.pumpAndSettle();
        final next = tester.getRect(find.byKey(const ValueKey('tour-next')));
        expect(next.bottom, lessThanOrEqualTo(568));
        await tester.drag(
          find.byKey(ValueKey('tour-body-$step')),
          const Offset(0, -2500),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byKey(const ValueKey('tour-next'))), next);
        if (detailedAppTourSteps[step].isPreview) {
          expect(find.text('EXAMPLE · READ ONLY'), findsOneWidget);
          await tester.ensureVisible(
            find.text('Explore these tools after the tour.'),
          );
        }
        expect(tester.takeException(), isNull, reason: 'detailed step $step');
      }
    },
  );

  testWidgets('tour has a named semantic route and readable progress', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      tourTestApp(
        AppTourOverlay(step: 0, onNext: () {}, onBack: () {}, onSkip: () {}),
      ),
    );
    await tester.pumpAndSettle();
    final route = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.scopesRoute == true &&
          widget.properties.label == 'App tour',
    );
    expect(route, findsOneWidget);
    expect(tester.widget<Semantics>(route).explicitChildNodes, isTrue);
    expect(find.bySemanticsLabel(RegExp(r'1 of 7')), findsWidgets);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('seven stops expose progress and only meaningful navigation', (
    tester,
  ) async {
    var next = 0;
    var back = 0;
    var skip = 0;
    for (var step = 0; step < appTourSteps.length; step++) {
      await tester.pumpWidget(
        tourTestApp(
          AppTourOverlay(
            step: step,
            onNext: () => next++,
            onBack: () => back++,
            onSkip: () => skip++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('${step + 1} of 7'), findsOneWidget);
      expect(find.text(appTourSteps[step].title), findsOneWidget);
      final backButton = tester.widget<TextButton>(
        find.byKey(const ValueKey('tour-back')),
      );
      expect(backButton.onPressed == null, step == 0);
      expect(find.text(step == 6 ? 'Finish tour' : 'Next'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tour-next')));
      if (step > 0) await tester.tap(find.byKey(const ValueKey('tour-back')));
      await tester.tap(find.byKey(const ValueKey('tour-skip')));
      expect(tester.takeException(), isNull);
    }
    expect(next, 7);
    expect(back, 6);
    expect(skip, 7);
  });

  testWidgets('busy disables callbacks and error retry stays usable', (
    tester,
  ) async {
    var calls = 0;
    Widget overlay({required bool busy}) => AppTourOverlay(
      step: 1,
      busy: busy,
      error: 'Your progress could not be saved. Try again.',
      onNext: () => calls++,
      onBack: () => calls++,
      onSkip: () => calls++,
      onRetry: () => calls++,
    );
    await tester.pumpWidget(tourTestApp(overlay(busy: true)));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    for (final key in ['tour-next', 'tour-back', 'tour-skip', 'tour-retry']) {
      await tester.tap(find.byKey(ValueKey(key)));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(calls, 0);
    await tester.pumpWidget(tourTestApp(overlay(busy: false)));
    await tester.pumpAndSettle();
    expect(
      find.text('Your progress could not be saved. Try again.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('tour-retry')));
    expect(calls, 1);
  });

  testWidgets('spotlight and scrim block taps on the live page', (
    tester,
  ) async {
    var pageTaps = 0;
    await tester.pumpWidget(
      tourTestApp(
        AppTourOverlay(
          step: 0,
          targetRect: const Rect.fromLTWH(20, 20, 160, 60),
          onNext: () {},
          onBack: () {},
          onSkip: () {},
        ),
        background: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => pageTaps++,
          child: const ColoredBox(color: Colors.blueGrey),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(50, 45));
    await tester.tapAt(const Offset(780, 25));
    expect(pageTaps, 0);
    expect(
      find.descendant(
        of: find.byType(AppTourOverlay),
        matching: find.byType(ModalBarrier),
      ),
      findsOneWidget,
    );
  });

  testWidgets('previews are clearly read only and have no working actions', (
    tester,
  ) async {
    for (final step in [2, 5]) {
      await tester.pumpWidget(
        tourTestApp(
          AppTourOverlay(
            step: step,
            onNext: () {},
            onBack: () {},
            onSkip: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final preview = find.byKey(ValueKey('app-tour-preview-$step'));
      await tester.ensureVisible(preview);
      expect(preview, findsOneWidget);
      expect(find.text('EXAMPLE · READ ONLY'), findsOneWidget);
      expect(
        find.descendant(of: preview, matching: find.byType(ButtonStyleButton)),
        findsNothing,
      );
      expect(
        find.descendant(of: preview, matching: find.byType(GestureDetector)),
        findsNothing,
      );
      expect(
        find.descendant(of: preview, matching: find.byType(IgnorePointer)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('keyboard navigation and focus stay in the tour', (tester) async {
    var next = 0;
    var back = 0;
    var skip = 0;
    await tester.pumpWidget(
      tourTestApp(
        AppTourOverlay(
          step: 1,
          onNext: () => next++,
          onBack: () => back++,
          onSkip: () => skip++,
        ),
        background: TextButton(
          onPressed: () {},
          child: const Text('Underlying action'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect([next, back, skip], [1, 1, 1]);
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focusContext = FocusManager.instance.primaryFocus!.context!;
      expect(
        focusContext.findAncestorWidgetOfExactType<AppTourOverlay>(),
        isNotNull,
      );
    }
  });

  testWidgets('all stops fit 320 by 640 at double text with fixed controls', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (var step = 0; step < appTourSteps.length; step++) {
      await tester.pumpWidget(
        tourTestApp(
          AppTourOverlay(
            step: step,
            targetRect: const Rect.fromLTWH(8, 568, 58, 64),
            onNext: () {},
            onBack: () {},
            onSkip: () {},
          ),
          scale: 2,
          reduced: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'step $step must fit');
      final next = tester.getRect(find.byKey(const ValueKey('tour-next')));
      final skip = tester.getRect(find.byKey(const ValueKey('tour-skip')));
      expect(next.bottom, lessThanOrEqualTo(568));
      expect(skip.top, greaterThanOrEqualTo(0));
      final before = next;
      await tester.drag(
        find.byKey(ValueKey('tour-body-$step')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(const ValueKey('tour-next'))), before);
      if (appTourSteps[step].isPreview) {
        expect(find.byType(AppTourPreview), findsOneWidget);
        await tester.ensureVisible(
          find.text('Explore these tools after the tour.'),
        );
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('coach card reserves highlights above and below it', (
    tester,
  ) async {
    for (final target in [
      const Rect.fromLTWH(20, 20, 120, 60),
      const Rect.fromLTWH(20, 520, 120, 60),
    ]) {
      await tester.pumpWidget(
        tourTestApp(
          AppTourOverlay(
            step: 0,
            targetRect: target,
            onNext: () {},
            onBack: () {},
            onSkip: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      final card = tester.getRect(
        find.byKey(const ValueKey('tour-coach-card')),
      );
      expect(card.overlaps(target), isFalse);
      expect(card.width, lessThanOrEqualTo(480));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('transitions finish and reduced motion removes the transition', (
    tester,
  ) async {
    for (final reduced in [false, true]) {
      for (var step = 0; step < 2; step++) {
        await tester.pumpWidget(
          tourTestApp(
            AppTourOverlay(
              step: step,
              onNext: () {},
              onBack: () {},
              onSkip: () {},
            ),
            reduced: reduced,
          ),
        );
        await tester.pump();
      }
      final switcher = tester.widget<AnimatedSwitcher>(
        find.byType(AnimatedSwitcher),
      );
      expect(
        switcher.duration,
        reduced ? Duration.zero : const Duration(milliseconds: 180),
      );
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    }
  });
}
