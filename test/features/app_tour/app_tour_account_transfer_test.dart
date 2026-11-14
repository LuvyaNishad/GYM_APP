import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:leon/features/app_tour/models/app_tour_state.dart';
import 'package:leon/features/app_tour/services/app_tour_storage.dart';
import 'package:leon/services/account_workspace_service.dart';
import 'package:leon/services/backup_service.dart';
import 'package:leon/services/cloud_sync_engine.dart';
import 'package:leon/services/hive_service.dart';

import '../../services/account_workspace_service_test.dart'
    show SessionStub, identity, record;
import '../../services/cloud_sync_engine_test.dart' show FakeCloud, owner, save;

class _GatedAccountHive extends HiveService {
  _GatedAccountHive(String workspaceId) : super(workspaceId: workspaceId);

  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<void> changeSnapshot(
    Map<String, dynamic> Function(Map<String, dynamic>) change,
  ) async {
    entered.complete();
    await release.future;
    return super.changeSnapshot(change);
  }
}

AppTourState _progress(AppTourStatus status, {int step = 0}) => AppTourState(
  status: status,
  step: step,
  registered: true,
  invitationDismissed: status != AppTourStatus.invitation,
);

void main() {
  late Directory directory;
  late SessionStub session;
  late FakeCloud cloud;
  late AccountWorkspaceService service;
  const guest = HiveService();

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('aeon_tour_transfer_');
    await HiveService.init(storagePath: directory.path);
    session = SessionStub()..user = identity(owner);
    cloud = FakeCloud();
    service = AccountWorkspaceService(session, transport: cloud);
  });

  tearDown(() async {
    await HiveService.close();
    await directory.delete(recursive: true);
  });

  Future<(HiveService, BackupPreview)> prepareImport() async {
    await save(guest, 65);
    await HiveService.stageGuestSource(HiveService.guestWorkspaceId);
    final account = await service.selectSession();
    final preview = await service.prepare(account);
    return (account, preview!);
  }

  test(
    'accepted import retains guest tour and leaves source data intact',
    () async {
      final completed = _progress(AppTourStatus.completed, step: 6);
      await AppTourStorage(guest).write(completed);
      await guest.putSettingChecked('active_session_data', {'draft': 'guest'});
      final (account, preview) = await prepareImport();
      expect(preview.settings.containsKey(AppTourStorage.key), isFalse);

      await service.finish(account, preview, RestoreMode.keepExisting);

      expect(AppTourStorage(account).read().toJson(), completed.toJson());
      expect(AppTourStorage(guest).read().toJson(), completed.toJson());
      expect(account.readAll('workouts', (json) => json), [record(65)]);
      expect(guest.readAll('workouts', (json) => json), [record(65)]);
      expect(guest.getSetting('active_session_data'), {'draft': 'guest'});
      expect(account.getSetting('active_session_data'), isNull);
      expect(service.needsEntry(account), isFalse);

      final backup =
          jsonDecode(utf8.decode(await BackupService(account).export())) as Map;
      expect(
        (backup['settings'] as Map).containsKey(AppTourStorage.key),
        isFalse,
      );
      await CloudSyncEngine(account, cloud).synchronize();
      expect(
        cloud.rows.values.any((row) => row['record_key'] == AppTourStorage.key),
        isFalse,
      );
    },
  );

  for (final mode in RestoreMode.values) {
    test(
      'accepted $mode imports valid progress into corrupt metadata',
      () async {
        final progress = _progress(AppTourStatus.inProgress, step: 3);
        await AppTourStorage(guest).write(progress);
        final (account, preview) = await prepareImport();
        await account.putSettingChecked(AppTourStorage.key, '{bad json');

        await service.finish(account, preview, mode);

        expect(AppTourStorage(account).read().toJson(), progress.toJson());
        expect(AppTourStorage(account).read().isActive, isFalse);
        expect(AppTourStorage(account).read().canContinue, isTrue);
      },
    );
  }

  for (final status in AppTourStatus.values) {
    test('destination $status wins even when replacing guest data', () async {
      await AppTourStorage(guest).write(_progress(AppTourStatus.eligible));
      final destination = _progress(status, step: 4);
      final account = await HiveService.openWorkspace(
        HiveService.accountWorkspaceId(owner),
      );
      await AppTourStorage(account).write(destination);
      final (_, preview) = await prepareImport();

      await service.finish(account, preview, RestoreMode.replaceAll);

      expect(AppTourStorage(account).read().toJson(), destination.toJson());
    });
  }

  test(
    'declining import does not transfer tour or delete guest history',
    () async {
      final skipped = _progress(AppTourStatus.skipped, step: 2);
      await AppTourStorage(guest).write(skipped);
      final (account, preview) = await prepareImport();

      await service.finish(account, preview, null);

      expect(AppTourStorage(account).read().registered, isFalse);
      expect(account.readAll('workouts', (json) => json), isEmpty);
      expect(AppTourStorage(guest).read().toJson(), skipped.toJson());
      expect(guest.readAll('workouts', (json) => json), [record(65)]);
      expect(service.needsEntry(account), isFalse);
    },
  );

  test('unknown guest metadata is ignored during an accepted import', () async {
    await guest.putSettingChecked(
      AppTourStorage.key,
      '{"version":99,"status":"eligible","step":0}',
    );
    final (account, preview) = await prepareImport();

    await service.finish(account, preview, RestoreMode.useBackup);

    expect(account.getSetting(AppTourStorage.key), isNull);
    expect(AppTourStorage(account).read().registered, isFalse);
    expect(guest.getSetting(AppTourStorage.key), contains('99'));
  });

  test('a different account cannot be used as the guest source', () async {
    final (account, preview) = await prepareImport();
    final foreignId = HiveService.accountWorkspaceId(
      '22222222-2222-4222-8222-222222222222',
    );
    final foreign = await HiveService.openWorkspace(foreignId);
    await AppTourStorage(foreign).write(_progress(AppTourStatus.completed));
    await account.putSettingChecked(
      AccountWorkspaceService.importSourceKey,
      foreignId,
    );

    await expectLater(service.prepare(account), throwsStateError);
    await expectLater(
      service.finish(account, preview, RestoreMode.keepExisting),
      throwsStateError,
    );

    expect(AppTourStorage(account).read().registered, isFalse);
    expect(AppTourStorage(foreign).read().status, AppTourStatus.completed);
    expect(service.needsEntry(account), isTrue);
  });

  test('a changed guest source requires a new preview before import', () async {
    await AppTourStorage(guest).write(_progress(AppTourStatus.completed));
    final (account, preview) = await prepareImport();
    final replacementGuest = await HiveService.openWorkspace('guest_new');
    await AppTourStorage(
      replacementGuest,
    ).write(_progress(AppTourStatus.eligible));
    await account.putSettingChecked(
      AccountWorkspaceService.importSourceKey,
      replacementGuest.workspaceId,
    );

    await expectLater(
      service.finish(account, preview, RestoreMode.keepExisting),
      throwsStateError,
    );

    expect(account.readAll('workouts', (json) => json), isEmpty);
    expect(AppTourStorage(account).read().registered, isFalse);
    expect(AppTourStorage(guest).read().status, AppTourStatus.completed);
    expect(
      AppTourStorage(replacementGuest).read().status,
      AppTourStatus.eligible,
    );
    expect(service.needsEntry(account), isTrue);
  });

  test(
    'a changed owner aborts before restoring or copying guest data',
    () async {
      await AppTourStorage(guest).write(_progress(AppTourStatus.skipped));
      final (account, preview) = await prepareImport();
      final pending = service.finish(
        account,
        preview,
        RestoreMode.keepExisting,
      );
      session.user = identity('22222222-2222-4222-8222-222222222222');

      await expectLater(pending, throwsStateError);

      expect(AppTourStorage(account).read().registered, isFalse);
      expect(account.readAll('workouts', (json) => json), isEmpty);
      expect(service.needsEntry(account), isTrue);
      expect(AppTourStorage(guest).read().status, AppTourStatus.skipped);
    },
  );

  test('queued transfer retains concurrent destination completion', () async {
    await AppTourStorage(guest).write(_progress(AppTourStatus.eligible));
    final (account, preview) = await prepareImport();
    final gated = _GatedAccountHive(account.workspaceId);
    final pending = service.finish(gated, preview, RestoreMode.keepExisting);
    await gated.entered.future;
    final completed = _progress(AppTourStatus.completed, step: 6);
    await AppTourStorage(account).write(completed);
    gated.release.complete();
    await pending;

    expect(AppTourStorage(account).read().toJson(), completed.toJson());
    expect(service.needsEntry(account), isFalse);
  });

  test('queued transfer cannot finalize after its session changes', () async {
    await AppTourStorage(guest).write(_progress(AppTourStatus.completed));
    final (account, preview) = await prepareImport();
    final gated = _GatedAccountHive(account.workspaceId);
    final pending = service.finish(gated, preview, RestoreMode.keepExisting);
    await gated.entered.future;
    session.user = null;
    gated.release.complete();

    await expectLater(pending, throwsStateError);

    expect(AppTourStorage(account).read().registered, isFalse);
    expect(service.needsEntry(account), isTrue);
    expect(AppTourStorage(guest).read().status, AppTourStatus.completed);
  });
}
