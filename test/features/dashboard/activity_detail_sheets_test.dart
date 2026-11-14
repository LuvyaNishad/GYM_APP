import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/dashboard/models/daily_telemetry_model.dart';
import 'package:leon/features/dashboard/providers/habit_log_provider.dart';
import 'package:leon/features/dashboard/widgets/telemetry_detail_sheets.dart';
import 'package:leon/services/hive_service.dart';

import '../../helpers/memory_hive_service.dart';

class _SettingsStore extends MemoryHiveService {
  Completer<void>? gate;

  @override
  Future<void> putSettingChecked(String key, Object? value) async {
    if (gate != null) await gate!.future;
    await super.putSettingChecked(key, value);
  }
}

_SettingsStore _store() {
  final now = DateUtils.dateOnly(DateTime.now());
  return _SettingsStore()
    ..settings[HabitLogNotifier.storageKey] = jsonEncode(
      HabitLog(
        days: {
          habitDateKey(now): DayHabits(
            water: [WaterEntry(id: 'first', ml: 500, time: now)],
            sleepHours: 7.5,
            sleepLogged: true,
            feeling: 'Rested',
          ),
        },
      ).toJson(),
    );
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  _SettingsStore store, {
  required bool sleep,
  double scale = 1,
}) async {
  final container = ProviderContainer(
    overrides: [hiveServiceProvider.overrideWithValue(store)],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.dark,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => sleep
                  ? showSleepDetailSheet(context, const DailyTelemetry())
                  : showHydrationDetailSheet(context, const DailyTelemetry()),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump();
  });
  return container;
}

Future<void> _loadFonts(WidgetTester tester) => tester.runAsync(() async {
  for (final family in ['Outfit', 'JetBrainsMono']) {
    final loader = FontLoader(family);
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
    }
    await loader.load();
  }
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
});

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

ButtonStyleButton _button(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      ),
    );

Finder get _close => find.byWidgetPredicate(
  (widget) => widget is IconButton && widget.tooltip == 'Close',
);

void main() {
  testWidgets('Hydration stays usable at 320 and 200% text with add and undo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _loadFonts(tester);
    final container = await _open(tester, _store(), sleep: false, scale: 2);
    expect(tester.takeException(), isNull);

    await _tap(tester, find.text('+250 ml'));
    expect(container.read(habitLogProvider).day(DateTime.now()).waterMl, 750);
    await _tap(tester, find.text('Undo last 250 ml'));
    final day = container.read(habitLogProvider).day(DateTime.now());
    expect(day.waterMl, 500);
    expect(day.water.single.id, 'first');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hydration keeps entries during pending and failed saves', (
    tester,
  ) async {
    final store = _store();
    final container = await _open(tester, store, sleep: false);
    store.gate = Completer<void>();
    await _tap(tester, find.text('+500 ml'));
    expect(_button(tester, '+500 ml').onPressed, isNull);
    expect(_button(tester, 'Undo last 500 ml').onPressed, isNull);
    expect(tester.widget<IconButton>(_close).onPressed, isNull);
    expect(container.read(habitLogProvider).day(DateTime.now()).waterMl, 500);

    await Navigator.of(tester.element(_close)).maybePop();
    await tester.pump();
    expect(find.text('Hydration'), findsOneWidget);
    store.failSettings = true;
    store.gate!.complete();
    store.gate = null;
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save. Your entries have not changed. Try again.'),
      findsOneWidget,
    );
    expect(container.read(habitLogProvider).day(DateTime.now()).waterMl, 500);
    expect(_button(tester, '+500 ml').onPressed, isNotNull);
    store.failSettings = false;
    await _tap(tester, find.text('+500 ml'));
    expect(container.read(habitLogProvider).day(DateTime.now()).waterMl, 1000);
    expect(find.textContaining('Could not save.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Sleep duration can be edited and saved above a keyboard at 200%',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await _loadFonts(tester);
      final container = await _open(tester, _store(), sleep: true, scale: 2);
      expect(tester.takeException(), isNull);
      final field = find.byType(TextField);
      await tester.ensureVisible(field);
      await tester.tap(field);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pump();
      await tester.enterText(field, '6.25');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('SAVE SLEEP'));
      expect(
        tester.getBottomRight(find.text('SAVE SLEEP')).dy,
        lessThanOrEqualTo(520),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('SAVE SLEEP'));
      await tester.pumpAndSettle();
      final day = container.read(habitLogProvider).day(DateTime.now());
      expect(day.sleepHours, 6.25);
      expect(day.bedtime, isNull);
      expect(day.wakeTime, isNull);
      expect(day.feeling, 'Rested');
      expect(find.text('Log sleep'), findsNothing);
    },
  );

  testWidgets('Sleep pending and failed save retain the duration for retry', (
    tester,
  ) async {
    final store = _store();
    final container = await _open(tester, store, sleep: true);
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, '6.75');
    store.gate = Completer<void>();
    await _tap(tester, find.text('SAVE SLEEP'));
    expect(tester.widget<TextField>(field).enabled, isFalse);
    expect(tester.widget<IconButton>(_close).onPressed, isNull);
    expect(
      container.read(habitLogProvider).day(DateTime.now()).sleepHours,
      7.5,
    );
    await Navigator.of(tester.element(_close)).maybePop();
    await tester.pump();
    expect(find.text('Log sleep'), findsOneWidget);
    store.failSettings = true;
    store.gate!.complete();
    store.gate = null;
    await tester.pumpAndSettle();
    expect(
      find.text('Could not save sleep. Your entry is still here; try again.'),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(field).controller!.text, '6.75');
    expect(tester.widget<TextField>(field).enabled, isTrue);
    expect(
      container.read(habitLogProvider).day(DateTime.now()).sleepHours,
      7.5,
    );
    store.failSettings = false;
    await _tap(tester, find.text('SAVE SLEEP'));
    expect(
      container.read(habitLogProvider).day(DateTime.now()).sleepHours,
      6.75,
    );
    expect(find.text('Log sleep'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pasted invalid sleep durations remain editable without saving', (
    tester,
  ) async {
    final container = await _open(tester, _store(), sleep: true);
    final field = find.byType(TextField);
    for (final invalid in ['NaN', 'Infinity', '0', '25']) {
      await tester.ensureVisible(field);
      await tester.enterText(field, invalid);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('SAVE SLEEP'));
      expect(
        find.text('Enter a duration greater than 0 and up to 24 hours.'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(field).controller!.text, invalid);
      expect(
        container.read(habitLogProvider).day(DateTime.now()).sleepHours,
        7.5,
      );
      expect(find.text('Log sleep'), findsOneWidget);
    }
    await tester.ensureVisible(field);
    await tester.enterText(field, '8');
    await _tap(tester, find.text('SAVE SLEEP'));
    expect(container.read(habitLogProvider).day(DateTime.now()).sleepHours, 8);
    expect(find.text('Log sleep'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
