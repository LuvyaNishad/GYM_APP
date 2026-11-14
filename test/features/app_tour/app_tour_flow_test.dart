import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:leon/core/constants/app_constants.dart';
import 'package:leon/core/providers/local_date_provider.dart';
import 'package:leon/core/router/app_router.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/app_tour/models/app_tour_step.dart';
import 'package:leon/features/app_tour/providers/app_tour_provider.dart';
import 'package:leon/features/app_tour/services/app_tour_storage.dart';
import 'package:leon/features/app_tour/widgets/app_tour_overlay.dart';
import 'package:leon/features/app_tour/widgets/app_tour_choice.dart';
import 'package:leon/features/app_tour/widgets/app_tour_anchor.dart';
import 'package:leon/features/authentication/providers/auth_provider.dart';
import 'package:leon/features/dashboard/screens/dashboard_screen.dart';
import 'package:leon/features/onboarding/providers/onboarding_provider.dart';
import 'package:leon/features/profile/screens/profile_screen.dart';
import 'package:leon/features/workout_completion/services/completion_feedback_service.dart';
import 'package:leon/features/workout_session/models/active_session_state.dart';
import 'package:leon/features/workout_session/providers/active_session_provider.dart';
import 'package:leon/features/workout_session/providers/rest_timer_provider.dart';
import 'package:leon/features/workout_story/services/story_storage_service.dart';
import 'package:leon/models/workout_model.dart';
import 'package:leon/services/hive_service.dart';
import 'package:leon/services/pedometer_service.dart';
import 'package:leon/services/workout_service.dart';
import 'package:leon/shared/widgets/app_shell.dart';
import 'package:leon/shared/widgets/glass_nav_pill.dart';
import 'package:leon/state/app_providers.dart';

import '../../helpers/memory_hive_service.dart';

class _QuietPedometer extends PedometerService {
  _QuietPedometer(super.ref);

  @override
  Future<void> initialize() async {}

  @override
  void dispose() {}
}

class _GuestAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(status: AuthStatus.unauthenticated);
}

class _NamedAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
    status: AuthStatus.authenticated,
    userId: 'signed-in-lifter',
    email: 'lifter@example.com',
  );
}

class _CountingHive extends MemoryHiveService {
  int tourSaveAttempts = 0;
  bool failTourWrites = false;

  @override
  Future<void> putSettingChecked(String key, Object? value) async {
    if (key == AppTourStorage.key) {
      tourSaveAttempts++;
      if (failTourWrites) throw StateError('Tour settings unavailable');
    }
    await super.putSettingChecked(key, value);
  }
}

class _TourFixture {
  _TourFixture(
    this.hive, {
    String initialLocation = '/',
    bool namedAccount = false,
  }) {
    container = ProviderContainer(
      overrides: [
        hiveServiceProvider.overrideWithValue(hive),
        localDateProvider.overrideWithValue(DateTime(2026, 11, 15)),
        authProvider.overrideWith(
          namedAccount ? _NamedAuth.new : _GuestAuth.new,
        ),
        pedometerServiceProvider.overrideWith(_QuietPedometer.new),
        storyStorageServiceProvider.overrideWith((ref) {
          storyAccesses++;
          throw StateError('A tour preview must not access story storage.');
        }),
        completionFeedbackServiceProvider.overrideWith((ref) {
          completionFeedbackAccesses++;
          throw StateError(
            'A tour preview must not celebrate a saved workout.',
          );
        }),
      ],
    );
    container.read(appBootstrappedProvider.notifier).markReady();
    router = AppRouter.build(initialLocation: initialLocation);
  }

  final MemoryHiveService hive;
  late final ProviderContainer container;
  late final GoRouter router;
  int storyAccesses = 0, completionFeedbackAccesses = 0;
  bool _closed = false;

  AppTourState get tour => container.read(appTourProvider);
  AppTourNotifier get controller => container.read(appTourProvider.notifier);
  String get path => router.routeInformationProvider.value.uri.path;

  Future<void> mount(WidgetTester tester, {bool chooseOverview = true}) async {
    addTearDown(() => close(tester));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.dark,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
        ),
      ),
    );
    await _settleTour(tester);
    if (chooseOverview && tour.isChoosing) {
      await tester.tap(find.byKey(const ValueKey('tour-choice-overview')));
      await _settleTour(tester);
    }
  }

  Future<void> close(WidgetTester tester) async {
    if (_closed) return;
    _closed = true;
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    container.dispose();
  }
}

MemoryHiveService _storage({
  AppTourStatus? status,
  int step = 0,
  bool accountChoicePending = false,
}) {
  final hive = MemoryHiveService();
  hive.settings[AppConstants.settingOnboardingComplete] = true;
  hive.settings[AppConstants.settingAccountChoicePending] =
      accountChoicePending;
  if (status != null) {
    hive.settings[AppTourStorage.key] = jsonEncode(
      AppTourState(status: status, step: step, registered: true).toJson(),
    );
  }
  return hive;
}

Future<void> _settleTour(WidgetTester tester) async {
  // Host initialization, checked writes and retained-tab selection each
  // reconcile after a frame. Avoid waiting on background screen animations.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _press(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await _settleTour(tester);
}

void main() {
  setUpAll(() async {
    if (const bool.fromEnvironment('TOUR_SKIP_FONT_LOADING')) {
      return;
    }
    for (final family in ['Outfit', 'JetBrainsMono']) {
      await (FontLoader(family)
            ..addFont(rootBundle.load('assets/fonts/$family-Regular.ttf'))
            ..addFont(rootBundle.load('assets/fonts/$family-Medium.ttf'))
            ..addFont(rootBundle.load('assets/fonts/$family-Bold.ttf')))
          .load();
    }
  });

  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets(
    'detailed choice visits basics, highlights real controls and keeps all workout data read-only',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final hive = _storage(status: AppTourStatus.eligible);
      final fixture = _TourFixture(hive);
      await fixture.mount(tester, chooseOverview: false);
      expect(find.byType(AppTourChoice), findsOneWidget);
      expect(fixture.tour.isChoosing, isTrue);
      final documents = jsonEncode(hive.documents);
      final writes = hive.documentWrites;
      final session = fixture.container.read(activeSessionProvider);
      final timer = fixture.container.read(restTimerProvider);
      await _press(tester, 'tour-choice-detailed');
      for (var step = 0; step < detailedAppTourSteps.length; step++) {
        final guide = detailedAppTourSteps[step];
        expect(fixture.tour.mode, AppTourMode.detailed);
        expect(fixture.tour.step, step);
        expect(find.text(guide.title), findsOneWidget);
        if (guide.target != null) {
          final key = fixture.container
              .read(appTourTargetsProvider)
              .keyFor(guide.target!);
          expect(
            key.currentContext,
            isNotNull,
            reason: '${guide.target} must be revealed',
          );
          final target = tester.getRect(find.byKey(key));
          final overlay = tester.widget<AppTourOverlay>(
            find.byType(AppTourOverlay),
          );
          expect(overlay.targetRect, target.inflate(4));
          expect(
            tester
                .getRect(find.byKey(const ValueKey('tour-coach-card')))
                .overlaps(target),
            isFalse,
          );
        }
        if (step == 8) {
          await _press(tester, 'tour-back');
          expect(fixture.tour.step, 7);
          await _press(tester, 'tour-next');
        }
        await _press(tester, 'tour-next');
      }
      expect(fixture.tour.status, AppTourStatus.completed);
      expect(fixture.path, '/');
      expect(jsonEncode(hive.documents), documents);
      expect(hive.documentWrites, writes);
      expect(fixture.container.read(activeSessionProvider), same(session));
      expect(fixture.container.read(restTimerProvider), same(timer));
      expect(fixture.storyAccesses, 0);
      expect(fixture.completionFeedbackAccesses, 0);
      expect(tester.takeException(), isNull);
      await fixture.close(tester);
    },
  );

  testWidgets(
    'first-use tour visits all real tabs and previews without changing saved data',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final hive = _storage(status: AppTourStatus.eligible);
      await WorkoutService(hive).saveWorkout(
        WorkoutModel(
          id: 'authored-workout',
          userId: 'guest',
          name: 'Saved leg day',
          date: DateTime(2026, 11, 14),
          exercises: const [],
          durationSeconds: 900,
        ),
      );
      final fixture = _TourFixture(hive);
      await fixture.mount(tester);
      expect(fixture.tour.isActive, isTrue);
      expect(find.byType(AppShell), findsOneWidget);
      final documents = jsonEncode(hive.documents);
      final settings = Map<String, Object?>.from(hive.settings)
        ..remove(AppTourStorage.key);
      final writes = hive.documentWrites;
      final session = fixture.container.read(activeSessionProvider);
      final timer = fixture.container.read(restTimerProvider);
      const paths = [
        '/',
        '/workout-builder',
        '/workout-builder',
        '/exercise-library',
        '/analytics',
        '/analytics',
        '/profile',
      ];
      for (var step = 0; step < appTourSteps.length; step++) {
        expect(fixture.tour.step, step);
        expect(fixture.path, paths[step]);
        expect(find.text(appTourSteps[step].title), findsOneWidget);
        expect(
          find.byKey(ValueKey('app-tour-preview-$step')),
          appTourSteps[step].isPreview ? findsOneWidget : findsNothing,
        );
        final shell = find.byType(AppShell);
        expect(
          tester
              .widget<AbsorbPointer>(
                find
                    .descendant(of: shell, matching: find.byType(AbsorbPointer))
                    .first,
              )
              .absorbing,
          isTrue,
        );
        expect(
          tester
              .widget<ExcludeSemantics>(
                find
                    .descendant(
                      of: shell,
                      matching: find.byType(ExcludeSemantics),
                    )
                    .first,
              )
              .excluding,
          isTrue,
        );
        expect(
          tester
              .widget<ExcludeFocus>(
                find
                    .descendant(of: shell, matching: find.byType(ExcludeFocus))
                    .first,
              )
              .excluding,
          isTrue,
        );
        if (step == 0) {
          await tester.tap(
            find.descendant(
              of: find.byType(GlassNavPill),
              matching: find.text('Account'),
            ),
            warnIfMissed: false,
          );
          await _settleTour(tester);
          expect(fixture.path, '/');
          expect(fixture.tour.step, 0);
        }
        if (step == 3) {
          await _press(tester, 'tour-back');
          expect(fixture.tour.step, 2);
          expect(fixture.path, '/workout-builder');
          await _press(tester, 'tour-next');
          expect(fixture.tour.step, 3);
          expect(fixture.path, '/exercise-library');
        }
        await _press(tester, 'tour-next');
      }
      expect(fixture.tour.status, AppTourStatus.completed);
      expect(fixture.tour.isActive, isFalse);
      expect(fixture.path, '/');
      expect(find.byType(AppTourOverlay), findsNothing);
      expect(jsonEncode(hive.documents), documents);
      expect(hive.documentWrites, writes);
      expect(
        Map<String, Object?>.from(hive.settings)..remove(AppTourStorage.key),
        settings,
      );
      expect(fixture.container.read(activeSessionProvider), same(session));
      expect(fixture.container.read(restTimerProvider), same(timer));
      expect(fixture.storyAccesses, 0);
      expect(fixture.completionFeedbackAccesses, 0);
      expect(tester.takeException(), isNull);
      await fixture.close(tester);
      final reopened = ProviderContainer(
        overrides: [hiveServiceProvider.overrideWithValue(hive)],
      );
      addTearDown(reopened.dispose);
      expect(reopened.read(appTourProvider).status, AppTourStatus.completed);
      expect(reopened.read(appTourProvider).shouldAutoStart, isFalse);
    },
  );

  testWidgets('Skip exits to Home and stays skipped after reopening', (
    tester,
  ) async {
    final hive = _storage(status: AppTourStatus.eligible);
    final fixture = _TourFixture(hive);
    await fixture.mount(tester);
    await _press(tester, 'tour-next');
    expect(fixture.path, '/workout-builder');
    await _press(tester, 'tour-skip');
    expect(fixture.tour.status, AppTourStatus.skipped);
    expect(fixture.path, '/');
    expect(find.byType(AppTourOverlay), findsNothing);
    await fixture.close(tester);
    final reopened = _TourFixture(hive);
    await reopened.mount(tester);
    expect(reopened.tour.status, AppTourStatus.skipped);
    expect(find.byType(AppTourOverlay), findsNothing);
    await reopened.close(tester);
  });

  testWidgets(
    'legacy users get an invitation and can replay from Account Help',
    (tester) async {
      final fixture = _TourFixture(_storage());
      await fixture.mount(tester);
      expect(fixture.tour.status, AppTourStatus.invitation);
      expect(fixture.tour.showInvitation, isTrue);
      expect(find.byType(AppTourOverlay), findsNothing);
      await fixture.controller.dismissInvitation();
      await _settleTour(tester);
      expect(fixture.tour.showInvitation, isFalse);
      fixture.router.go('/profile');
      await _settleTour(tester);
      final profile = find.byType(ProfileScreen);
      final profileScrollable = find
          .descendant(of: profile, matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.text('HELP & PRIVACY'),
        400,
        scrollable: profileScrollable,
        maxScrolls: 40,
      );
      await tester.tap(find.text('HELP & PRIVACY'));
      await _settleTour(tester);
      await tester.scrollUntilVisible(
        find.text('App tour'),
        250,
        scrollable: profileScrollable,
        maxScrolls: 15,
      );
      await tester.tap(find.text('App tour'));
      await _settleTour(tester);
      expect(find.byType(AppTourChoice), findsOneWidget);
      await _press(tester, 'tour-choice-overview');
      expect(fixture.tour.isActive, isTrue);
      expect(fixture.tour.step, 0);
      expect(fixture.path, '/');
      expect(find.byType(AppTourOverlay), findsOneWidget);
      await _press(tester, 'tour-skip');
      expect(tester.takeException(), isNull);
      await fixture.close(tester);
    },
  );

  testWidgets('backgrounding preserves the step and resumes only on request', (
    tester,
  ) async {
    final hive = _storage(status: AppTourStatus.eligible);
    final fixture = _TourFixture(hive);
    await fixture.mount(tester);
    await _press(tester, 'tour-next');
    await _press(tester, 'tour-next');
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await _settleTour(tester);
    expect(fixture.tour.step, 2);
    expect(fixture.tour.isActive, isFalse);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await _settleTour(tester);
    expect(find.byType(AppTourOverlay), findsNothing);
    expect(fixture.tour.canContinue, isTrue);
    await fixture.close(tester);
    final reopened = _TourFixture(hive);
    await reopened.mount(tester);
    expect(reopened.tour.step, 2);
    expect(reopened.tour.canContinue, isTrue);
    expect(find.byType(AppTourOverlay), findsNothing);
    await tester.ensureVisible(find.text('Continue tour'));
    await tester.tap(find.text('Continue tour'));
    await _settleTour(tester);
    expect(reopened.tour.isActive, isTrue);
    expect(reopened.tour.step, 2);
    expect(reopened.path, '/workout-builder');
    await _press(tester, 'tour-skip');
    expect(tester.takeException(), isNull);
    await reopened.close(tester);
  });

  testWidgets(
    'a saved active workout blocks the automatic tour and is preserved',
    (tester) async {
      final hive = _storage(status: AppTourStatus.eligible);
      hive.settings[AppConstants.settingActiveSessionData] = ActiveSessionState(
        workoutId: 'paused-authored-workout',
        startTime: DateTime(2026, 11, 15, 12),
        splitName: 'My saved push day',
        isActive: true,
        isPaused: true,
        elapsedSeconds: 540,
      ).toJson();
      final saved = jsonEncode(
        hive.settings[AppConstants.settingActiveSessionData],
      );
      final fixture = _TourFixture(hive);
      await fixture.mount(tester);
      expect(fixture.tour.status, AppTourStatus.eligible);
      expect(fixture.tour.isActive, isFalse);
      expect(find.byType(AppTourOverlay), findsNothing);
      expect(
        fixture.container.read(activeSessionProvider).workoutId,
        'paused-authored-workout',
      );
      expect(
        jsonEncode(hive.settings[AppConstants.settingActiveSessionData]),
        saved,
      );
      expect(tester.takeException(), isNull);
      await fixture.close(tester);
    },
  );

  for (final rootNavigator in [false, true]) {
    testWidgets(
      'automatic tour waits for ${rootNavigator ? 'root' : 'branch'} dialog dismissal',
      (tester) async {
        final fixture = _TourFixture(_storage());
        await fixture.mount(tester);
        final context = tester.element(find.byType(DashboardScreen));
        showDialog<void>(
          context: context,
          useRootNavigator: rootNavigator,
          builder: (context) => AlertDialog(
            title: const Text('Existing dialog'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close dialog'),
              ),
            ],
          ),
        );
        await _settleTour(tester);
        await fixture.controller.markNewUserEligible();
        await _settleTour(tester);
        expect(find.text('Existing dialog'), findsOneWidget);
        expect(fixture.tour.isActive, isFalse);
        expect(find.byType(AppTourOverlay), findsNothing);
        await tester.tap(find.text('Close dialog'));
        await _settleTour(tester);
        expect(fixture.tour.isActive, isTrue);
        expect(find.byType(AppTourChoice), findsOneWidget);
        await _press(tester, 'tour-skip');
        expect(tester.takeException(), isNull);
        await fixture.close(tester);
      },
    );
  }

  testWidgets(
    'leaving the tab shell interrupts rather than reopening the tour',
    (tester) async {
      final fixture = _TourFixture(_storage(status: AppTourStatus.eligible));
      await fixture.mount(tester);
      await _press(tester, 'tour-next');
      fixture.router.go('/health-tracking');
      await _settleTour(tester);
      expect(fixture.tour.step, 1);
      expect(fixture.tour.isActive, isFalse);
      fixture.router.go('/');
      await _settleTour(tester);
      expect(fixture.tour.canContinue, isTrue);
      expect(find.byType(AppTourOverlay), findsNothing);
      expect(tester.takeException(), isNull);
      await fixture.close(tester);
    },
  );

  testWidgets('account choice must finish before the automatic tour can open', (
    tester,
  ) async {
    final hive = _storage(
      status: AppTourStatus.eligible,
      accountChoicePending: true,
    );
    final fixture = _TourFixture(hive);
    await fixture.mount(tester);
    expect(fixture.tour.isActive, isFalse);
    expect(find.byType(AppTourOverlay), findsNothing);
    await hive.putSettingChecked(
      AppConstants.settingAccountChoicePending,
      false,
    );
    fixture.container.invalidate(accountChoicePendingProvider);
    await _settleTour(tester);
    expect(fixture.tour.isActive, isTrue);
    await _press(tester, 'tour-skip');
    expect(tester.takeException(), isNull);
    await fixture.close(tester);
  });

  testWidgets('first setup grants eligibility but waits for account choice', (
    tester,
  ) async {
    final hive = MemoryHiveService();
    final fixture = _TourFixture(hive);
    await fixture.mount(tester);
    expect(fixture.tour.registered, isFalse);
    final setup = fixture.container.read(onboardingProvider.notifier);
    setup.setAgentName('New lifter');
    await setup.complete();
    await _settleTour(tester);
    expect(fixture.container.read(onboardingCompleteProvider), isTrue);
    expect(fixture.container.read(accountChoicePendingProvider), isTrue);
    expect(fixture.tour.status, AppTourStatus.eligible);
    expect(fixture.tour.isActive, isFalse);
    await hive.putSettingChecked(
      AppConstants.settingAccountChoicePending,
      false,
    );
    fixture.container.invalidate(accountChoicePendingProvider);
    await _settleTour(tester);
    expect(fixture.tour.isActive, isTrue);
    await _press(tester, 'tour-skip');
    expect(tester.takeException(), isNull);
    await fixture.close(tester);
  });

  testWidgets(
    'signed-in first setup opens the tour without another account choice',
    (tester) async {
      final hive = MemoryHiveService();
      hive.settings[AppConstants.settingSetupDraft] = jsonEncode(
        const OnboardingState(
          currentPage: 5,
          agentName: 'Signed-in lifter',
        ).toJson(),
      );
      final fixture = _TourFixture(
        hive,
        initialLocation: '/onboarding',
        namedAccount: true,
      );
      await fixture.mount(tester);
      await tester.tap(find.text('Save & continue'));
      await _settleTour(tester);
      expect(fixture.container.read(onboardingCompleteProvider), isTrue);
      expect(fixture.tour.isActive, isTrue);
      expect(fixture.path, '/');
      expect(find.byType(AppTourChoice), findsOneWidget);
      await _press(tester, 'tour-skip');
      expect(tester.takeException(), isNull);
      await fixture.close(tester);
    },
  );

  for (final status in [AppTourStatus.completed, AppTourStatus.skipped]) {
    test(
      'redo setup preserves a ${status.name} tour and account choice',
      () async {
        final hive = _storage(status: status, step: 4);
        final container = ProviderContainer(
          overrides: [
            hiveServiceProvider.overrideWithValue(hive),
            localDateProvider.overrideWithValue(DateTime(2026, 11, 15)),
          ],
        );
        addTearDown(container.dispose);
        final metadata = hive.settings[AppTourStorage.key];
        final setup = container.read(onboardingProvider.notifier);
        await setup.reset();
        setup.setAgentName('Updated name');
        await setup.complete();
        expect(container.read(onboardingCompleteProvider), isTrue);
        expect(container.read(accountChoicePendingProvider), isFalse);
        expect(container.read(appTourProvider).status, status);
        expect(container.read(appTourProvider).step, 4);
        expect(hive.settings[AppTourStorage.key], metadata);
      },
    );
  }

  testWidgets(
    'failed automatic start waits for a manual retry without a write loop',
    (tester) async {
      final hive = _CountingHive();
      hive.settings.addAll(_storage(status: AppTourStatus.eligible).settings);
      hive.failTourWrites = true;
      final fixture = _TourFixture(hive);
      await fixture.mount(tester);
      expect(fixture.tour.isActive, isFalse);
      expect(fixture.tour.error, isNotNull);
      expect(hive.tourSaveAttempts, 1);
      await _settleTour(tester);
      expect(hive.tourSaveAttempts, 1);
      hive.failTourWrites = false;
      await tester.ensureVisible(find.text('Start tour'));
      await tester.tap(find.text('Start tour'));
      await _settleTour(tester);
      expect(fixture.tour.isActive, isTrue);
      expect(fixture.tour.error, isNull);
      expect(hive.tourSaveAttempts, 2);
      await _press(tester, 'tour-skip');
      expect(tester.takeException(), isNull);
      await fixture.close(tester);
    },
  );
}
