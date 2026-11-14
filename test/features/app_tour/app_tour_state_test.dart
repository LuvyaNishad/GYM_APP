import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/features/app_tour/providers/app_tour_provider.dart';
import 'package:leon/features/app_tour/services/app_tour_storage.dart';
import 'package:leon/features/app_tour/models/app_tour_step.dart';
import 'package:leon/services/backup_service.dart';
import 'package:leon/services/hive_service.dart';

import '../../helpers/memory_hive_service.dart';

class _GatedHive extends MemoryHiveService {
  Completer<void>? gate;
  int writes = 0;

  @override
  Future<void> putSettingChecked(String key, Object? value) async {
    ++writes;
    final pending = gate;
    gate = null;
    if (pending != null) await pending.future;
    return super.putSettingChecked(key, value);
  }
}

ProviderContainer _container(HiveService hive) =>
    ProviderContainer(overrides: [hiveServiceProvider.overrideWithValue(hive)]);

void main() {
  test(
    'choice is durable, Next waits for a mode, and interruption stays optional',
    () async {
      final hive = MemoryHiveService();
      final container = _container(hive);
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      await tour.initialize(isNewUser: true);
      expect(await tour.openChoice(automatic: true), isTrue);
      expect(container.read(appTourProvider).isChoosing, isTrue);
      expect(await tour.next(), isFalse);
      tour.interrupt();
      expect(await tour.openChoice(automatic: true), isFalse);
      expect(AppTourStorage(hive).read().mode, isNull);
      expect(AppTourStorage(hive).read().canContinue, isTrue);
      await tour.start(resume: true);
      expect(container.read(appTourProvider).isChoosing, isTrue);
      await tour.chooseMode(AppTourMode.overview);
      expect(container.read(appTourProvider).totalSteps, 7);
      expect(container.read(appTourProvider).isChoosing, isFalse);
    },
  );

  test('detailed mode persists its full range and replay asks again', () async {
    final hive = MemoryHiveService();
    final container = _container(hive);
    addTearDown(container.dispose);
    final tour = container.read(appTourProvider.notifier);
    await tour.openChoice();
    await tour.chooseMode(AppTourMode.detailed);
    for (var i = 0; i < detailedAppTourSteps.length - 1; i++) {
      expect(
        container.read(appTourProvider).tabIndex,
        detailedAppTourSteps[i].tabIndex,
      );
      await tour.next();
    }
    final restored = AppTourStorage(hive).read();
    expect(restored.mode, AppTourMode.detailed);
    expect(restored.isLastStep, isTrue);
    expect(restored.totalSteps, detailedAppTourSteps.length);
    await tour.next();
    expect(container.read(appTourProvider).status, AppTourStatus.completed);
    await tour.openChoice();
    expect(container.read(appTourProvider).mode, isNull);
    expect(container.read(appTourProvider).step, 0);
  });

  test(
    'version-one tours resume as overview and invalid modes are rejected',
    () {
      final old = AppTourState.fromJson({
        'version': 1,
        'status': 'inProgress',
        'step': 5,
      });
      expect(old.mode, AppTourMode.overview);
      expect(old.step, 5);
      expect(
        () => AppTourState.fromJson({
          'version': 2,
          'status': 'inProgress',
          'mode': 'unknown',
          'step': 0,
        }),
        throwsFormatException,
      );
      expect(
        () => AppTourState.fromJson({
          'version': 2,
          'status': 'inProgress',
          'mode': null,
          'step': 2,
        }),
        throwsFormatException,
      );
    },
  );

  test(
    'failed mode selection keeps the choice and retry preserves the selected tour',
    () async {
      final hive = MemoryHiveService();
      final container = _container(hive);
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      await tour.openChoice();
      hive.failSettings = true;
      expect(await tour.chooseMode(AppTourMode.detailed), isFalse);
      expect(container.read(appTourProvider).isChoosing, isTrue);
      expect(container.read(appTourProvider).error, isNotNull);
      hive.failSettings = false;
      expect(await tour.chooseMode(AppTourMode.detailed), isTrue);
      await tour.next();
      tour.interrupt();
      await tour.start(resume: true);
      expect(container.read(appTourProvider).mode, AppTourMode.detailed);
      expect(container.read(appTourProvider).step, 1);
    },
  );

  test(
    'fresh setup is eligible and automatic start is consumed once',
    () async {
      final hive = MemoryHiveService();
      final container = _container(hive);
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      expect(await tour.initialize(isNewUser: true), isTrue);
      expect(container.read(appTourProvider).shouldAutoStart, isTrue);
      expect(await tour.start(automatic: true), isTrue);
      expect(container.read(appTourProvider).isActive, isTrue);
      tour.interrupt();
      expect(container.read(appTourProvider).canContinue, isTrue);
      expect(await tour.start(automatic: true), isFalse);
      expect(hive.documents, isEmpty);
    },
  );

  test(
    'legacy completed install only receives a dismissible invitation',
    () async {
      final hive = MemoryHiveService();
      final container = _container(hive);
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      await tour.initialize(isNewUser: false);
      expect(container.read(appTourProvider).showInvitation, isTrue);
      expect(await tour.start(automatic: true), isFalse);
      await tour.dismissInvitation();
      expect(container.read(appTourProvider).showInvitation, isFalse);
      final restarted = _container(hive);
      addTearDown(restarted.dispose);
      expect(restarted.read(appTourProvider).showInvitation, isFalse);
      expect(await restarted.read(appTourProvider.notifier).start(), isTrue);
    },
  );

  test(
    'new setup eligibility is idempotent and replay never resets completion',
    () async {
      final container = _container(MemoryHiveService());
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      await tour.markNewUserEligible();
      await tour.markNewUserEligible();
      await tour.start(automatic: true);
      await tour.finish();
      await tour.markNewUserEligible();
      expect(container.read(appTourProvider).status, AppTourStatus.completed);
      expect(container.read(appTourProvider).shouldAutoStart, isFalse);
    },
  );

  test(
    'next/back stay bounded and final Next completes the seven stops',
    () async {
      final container = _container(MemoryHiveService());
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      await tour.start();
      expect(await tour.back(), isFalse);
      await tour.next();
      expect(container.read(appTourProvider).step, 1);
      await tour.back();
      expect(container.read(appTourProvider).step, 0);
      for (var step = 1; step < AppTourState.stepCount; step++) {
        await tour.next();
        expect(container.read(appTourProvider).step, step);
        expect(
          container.read(appTourProvider).tabIndex,
          AppTourState.tabIndices[step],
        );
      }
      await tour.next();
      expect(container.read(appTourProvider).status, AppTourStatus.completed);
      expect(container.read(appTourProvider).isActive, isFalse);
      expect(await tour.next(), isFalse);
    },
  );

  test('Skip persists and manual replay starts at the beginning', () async {
    final hive = MemoryHiveService();
    final container = _container(hive);
    addTearDown(container.dispose);
    final tour = container.read(appTourProvider.notifier);
    await tour.start();
    await tour.next();
    await tour.skip();
    final restarted = _container(hive);
    addTearDown(restarted.dispose);
    expect(restarted.read(appTourProvider).status, AppTourStatus.skipped);
    expect(restarted.read(appTourProvider).canContinue, isFalse);
    expect(restarted.read(appTourProvider).shouldAutoStart, isFalse);
    await restarted.read(appTourProvider.notifier).start();
    expect(restarted.read(appTourProvider).step, 0);
    expect(restarted.read(appTourProvider).isActive, isTrue);
  });

  test('interruption/restart resumes the exact last persisted stop', () async {
    final hive = MemoryHiveService();
    final container = _container(hive);
    final tour = container.read(appTourProvider.notifier);
    await tour.start();
    await tour.next();
    await tour.next();
    tour.interrupt();
    container.dispose();
    final restarted = _container(hive);
    addTearDown(restarted.dispose);
    expect(restarted.read(appTourProvider).step, 2);
    expect(restarted.read(appTourProvider).isActive, isFalse);
    expect(restarted.read(appTourProvider).canContinue, isTrue);
    await restarted.read(appTourProvider.notifier).start(resume: true);
    expect(restarted.read(appTourProvider).step, 2);
    expect(restarted.read(appTourProvider).isActive, isTrue);
  });

  test('failed Next retains the current view and retries only once', () async {
    final hive = MemoryHiveService();
    final container = _container(hive);
    addTearDown(container.dispose);
    final tour = container.read(appTourProvider.notifier);
    await tour.start();
    hive.failSettings = true;
    expect(await tour.next(), isFalse);
    final failed = container.read(appTourProvider);
    expect(failed.step, 0);
    expect(failed.isActive, isTrue);
    expect(failed.busy, isFalse);
    expect(failed.error, contains('Could not save'));
    hive.failSettings = false;
    expect(await tour.next(), isTrue);
    expect(container.read(appTourProvider).step, 1);
    expect(container.read(appTourProvider).error, isNull);
  });

  test(
    'pending Next rejects duplicate taps and interruption prevents reopening',
    () async {
      final hive = _GatedHive();
      final container = _container(hive);
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      await tour.start();
      final gate = Completer<void>();
      hive.gate = gate;
      final next = tour.next();
      expect(container.read(appTourProvider).busy, isTrue);
      expect(await tour.next(), isFalse);
      expect(await tour.back(), isFalse);
      tour.interrupt();
      expect(container.read(appTourProvider).isActive, isFalse);
      gate.complete();
      expect(await next, isTrue);
      expect(hive.writes, 2);
      expect(container.read(appTourProvider).step, 1);
      expect(container.read(appTourProvider).isActive, isFalse);
      expect(container.read(appTourProvider).canContinue, isTrue);
    },
  );

  test(
    'disposal cannot reactivate another account or redirect its writes',
    () async {
      final oldHive = _GatedHive();
      final oldContainer = _container(oldHive);
      final oldTour = oldContainer.read(appTourProvider.notifier);
      await oldTour.start();
      final gate = Completer<void>();
      oldHive.gate = gate;
      final pending = oldTour.next();
      oldContainer.dispose();
      final newHive = MemoryHiveService();
      final newContainer = _container(newHive);
      addTearDown(newContainer.dispose);
      await newContainer
          .read(appTourProvider.notifier)
          .initialize(isNewUser: false);
      gate.complete();
      expect(await pending, isFalse);
      expect(
        newContainer.read(appTourProvider).status,
        AppTourStatus.invitation,
      );
      expect(newContainer.read(appTourProvider).isActive, isFalse);
      expect(AppTourStorage(oldHive).read().step, 1);
      expect(AppTourStorage(newHive).read().step, 0);
    },
  );

  test(
    'a failed Skip/Finish retains a recoverable tour and allows closing',
    () async {
      final hive = MemoryHiveService();
      final container = _container(hive);
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      await tour.start();
      hive.failSettings = true;
      expect(await tour.skip(), isFalse);
      expect(await tour.finish(), isFalse);
      expect(container.read(appTourProvider).status, AppTourStatus.inProgress);
      expect(container.read(appTourProvider).isActive, isTrue);
      tour.interrupt();
      expect(container.read(appTourProvider).isActive, isFalse);
      expect(container.read(appTourProvider).canContinue, isTrue);
    },
  );

  test(
    'corrupt or unknown metadata cannot automatically start a legacy tour',
    () async {
      final hive = MemoryHiveService();
      hive.settings[AppTourStorage.key] =
          '{"version":99,"status":"eligible","step":0}';
      final container = _container(hive);
      addTearDown(container.dispose);
      final tour = container.read(appTourProvider.notifier);
      expect(container.read(appTourProvider).registered, isFalse);
      await tour.initialize(isNewUser: false);
      expect(container.read(appTourProvider).status, AppTourStatus.invitation);
      expect(container.read(appTourProvider).shouldAutoStart, isFalse);
    },
  );

  test('visibility/busy/errors never serialize and progress stays local', () {
    final original = const AppTourState(
      status: AppTourStatus.inProgress,
      step: 4,
      isActive: true,
      busy: true,
      error: 'Temporary',
      registered: true,
    );
    final restored = AppTourState.fromJson(original.toJson());
    expect(restored.step, 4);
    expect(restored.canContinue, isTrue);
    expect(restored.isActive, isFalse);
    expect(restored.busy, isFalse);
    expect(restored.error, isNull);
    expect(BackupService.settingsKeys.contains(AppTourStorage.key), isFalse);
    expect(
      BackupService.cloudSettingsKeys.contains(AppTourStorage.key),
      isFalse,
    );
  });

  test(
    'real Hive restart retains progress and isolates owner workspaces',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'aeon_tour_state_',
      );
      addTearDown(() async {
        await HiveService.close();
        await directory.delete(recursive: true);
      });
      await HiveService.init(storagePath: directory.path);
      var container = _container(const HiveService());
      final tour = container.read(appTourProvider.notifier);
      await tour.markNewUserEligible();
      await tour.start(automatic: true);
      await tour.next();
      await tour.next();
      await tour.next();
      container.dispose();
      await HiveService.close();
      await HiveService.init(storagePath: directory.path);
      container = _container(const HiveService());
      expect(container.read(appTourProvider).step, 3);
      expect(container.read(appTourProvider).canContinue, isTrue);
      container.dispose();
      final account = await HiveService.openWorkspace(
        'account_11111111-1111-4111-8111-111111111111',
      );
      final isolated = _container(account);
      expect(isolated.read(appTourProvider).registered, isFalse);
      await isolated
          .read(appTourProvider.notifier)
          .initialize(isNewUser: false);
      expect(isolated.read(appTourProvider).showInvitation, isTrue);
      expect(AppTourStorage(const HiveService()).read().step, 3);
      isolated.dispose();
    },
  );
}
