import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:leon/services/account_deletion_service.dart';
import 'package:leon/services/cloud_sync_engine.dart';
import 'package:leon/services/hive_service.dart';
import 'package:leon/services/sync_service.dart';
import 'package:leon/features/workout_story/services/story_storage_service.dart';
import 'package:leon/features/workout_story/services/story_templates.dart';

const owner = '11111111-1111-4111-8111-111111111111';
const other = '22222222-2222-4222-8222-222222222222';

class DeletionTransport extends AccountDeletionTransport {
  @override
  String? currentUserId = owner;
  final calls = <String>[];
  String? failAt;
  bool endpointMissing = false;
  Completer<void>? gate;
  final began = Completer<void>();
  Future<void> step(String name) async {
    calls.add(name);
    if (name == 'begin') {
      if (endpointMissing) {
        throw const PostgrestException(
          message: 'Missing function',
          code: 'PGRST202',
        );
      }
      if (!began.isCompleted) began.complete();
      await gate?.future;
    }
    if (failAt == name) throw const SocketException('offline');
  }

  @override
  Future<void> begin() => step('begin');
  @override
  Future<void> removePictures(String owner) => step('pictures');
  @override
  Future<void> complete() => step('complete');
  @override
  Future<void> signOut() async {
    await step('signOut');
    currentUserId = null;
  }
}

class _EmptyCloud extends CloudTransport {
  int pulls = 0;
  @override
  String? get currentUserId => owner;
  @override
  Future<List<JsonMap>> pull(String owner, int afterSequence) async {
    pulls++;
    return [];
  }

  @override
  Future<List<JsonMap>> push(String owner, List<JsonMap> changes) async => [];
}

void main() {
  late Directory dir;
  late HiveService hive;
  late DeletionTransport remote;
  AccountDeletionService deletionService({
    Future<void> Function(String)? eraseLocal,
    Future<void> Function(String)? eraseStoryLocal,
  }) => AccountDeletionService(
    remote,
    eraseLocal: eraseLocal,
    eraseStoryLocal:
        eraseStoryLocal ??
        (id) => StoryStorageService.eraseDeletedAccount(id, root: dir),
  );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('aeon_delete_');
    await HiveService.init(storagePath: dir.path);
    hive = await HiveService.openWorkspace(
      HiveService.accountWorkspaceId(owner),
    );
    await HiveService.selectWorkspace(hive.workspaceId);
    await hive.put('workouts', 'saved', {'name': 'Retain until confirmed'});
    remote = DeletionTransport();
  });
  tearDown(() async {
    await HiveService.close();
    await dir.delete(recursive: true);
  });

  test(
    'missing deletion endpoint retains data and restores sync only when no request is pending',
    () async {
      final cloud = _EmptyCloud();
      final container = ProviderContainer(
        overrides: [
          hiveServiceProvider.overrideWithValue(hive),
          cloudTransportProvider.overrideWithValue(cloud),
        ],
      );
      addTearDown(container.dispose);
      final sync = container.read(syncServiceProvider.notifier);
      await sync.pauseForAccountDeletion();
      remote.endpointMissing = true;
      await expectLater(
        deletionService().delete(hive, owner),
        throwsA(isA<PostgrestException>()),
      );
      expect(hive.getSetting<bool>(AccountDeletionService.pendingKey), isNull);
      expect(hive.read('workouts', 'saved', (j) => j), isNotNull);
      expect(remote.calls, ['begin']);
      // Keep this transport's empty-cloud fixture free of records to upload.
      await hive.delete('workouts', 'saved');
      sync.resumeAfterUnstartedDeletion();
      await sync.syncAll();
      expect(cloud.pulls, greaterThan(0));
      expect(container.read(syncServiceProvider).status, SyncStatus.synced);

      await sync.pauseForAccountDeletion();
      await hive.putSettingChecked(AccountDeletionService.pendingKey, true);
      final previousPulls = cloud.pulls;
      sync.resumeAfterUnstartedDeletion();
      await sync.syncAll();
      expect(cloud.pulls, previousPulls);
    },
  );

  for (final stage in ['begin', 'pictures', 'complete']) {
    test('failure at $stage retains local data and can retry', () async {
      remote.failAt = stage;
      final service = deletionService();
      await expectLater(
        service.delete(hive, owner),
        throwsA(isA<SocketException>()),
      );
      expect(hive.read('workouts', 'saved', (j) => j), isNotNull);
      expect(remote.calls, isNot(contains('signOut')));
      remote.failAt = null;
      await service.delete(hive, owner);
      expect(hive.read('workouts', 'saved', (j) => j), isNull);
    });
  }
  test(
    'confirmed erasure survives restart and rejects stale writes without touching other workspaces',
    () async {
      final second = await HiveService.openWorkspace(
        HiveService.accountWorkspaceId(other),
      );
      await second.put('workouts', 'other', {'name': 'Other account'});
      final guest = await HiveService.openWorkspace('guest');
      await guest.put('workouts', 'guest', {'name': 'Guest copy'});
      await deletionService().delete(hive, owner);
      expect(remote.calls, ['begin', 'pictures', 'complete', 'signOut']);
      await expectLater(
        hive.put('workouts', 'late', {'name': 'Stale'}),
        throwsStateError,
      );
      await HiveService.close();
      await HiveService.init(storagePath: dir.path);
      hive = await HiveService.openWorkspace(
        HiveService.accountWorkspaceId(owner),
      );
      expect(hive.readAll('workouts', (j) => j), isEmpty);
      expect(HiveService.isAccountDeleted(owner), isTrue);
      final retained = await HiveService.openWorkspace(second.workspaceId);
      expect(retained.read('workouts', 'other', (j) => j), isNotNull);
      final retainedGuest = await HiveService.openWorkspace('guest');
      expect(retainedGuest.read('workouts', 'guest', (j) => j), isNotNull);
    },
  );
  test(
    'duplicate taps share one request and account changes stop cleanup',
    () async {
      remote.gate = Completer<void>();
      final service = deletionService();
      final first = service.delete(hive, owner);
      final second = service.delete(hive, owner);
      expect(identical(first, second), isTrue);
      await remote.began.future;
      remote.currentUserId = other;
      final failure = expectLater(first, throwsStateError);
      remote.gate!.complete();
      await failure;
      expect(remote.calls, ['begin']);
      expect(hive.read('workouts', 'saved', (j) => j), isNotNull);
    },
  );
  test('local cleanup retry never repeats confirmed cloud deletion', () async {
    var attempts = 0;
    final service = deletionService(
      eraseLocal: (id) async {
        if (++attempts == 1) throw StateError('disk unavailable');
        await HiveService.eraseDeletedAccount(id);
      },
    );
    await expectLater(service.delete(hive, owner), throwsStateError);
    await service.delete(hive, owner);
    expect(remote.calls, ['begin', 'pictures', 'complete', 'signOut']);
  });
  test(
    'confirmed deletion erases local stories and retains other owners',
    () async {
      final ownerStories = StoryStorageService(hive.workspaceId, root: dir);
      final otherStories = StoryStorageService(
        HiveService.accountWorkspaceId(other),
        root: dir,
      );
      final guestStories = StoryStorageService('guest', root: dir);
      final design = StoryTemplates.all.first.design;
      await ownerStories.saveDraft('saved', design);
      await ownerStories.saveTemplate('My layout', design);
      await otherStories.saveDraft('other', design);
      await guestStories.saveDraft('guest', design);
      var attempts = 0;
      final service = deletionService(
        eraseStoryLocal: (id) async {
          if (++attempts == 1) {
            throw StateError('photo storage temporarily unavailable');
          }
          await StoryStorageService.eraseDeletedAccount(id, root: dir);
        },
      );
      await expectLater(service.delete(hive, owner), throwsStateError);
      expect(remote.calls, isNot(contains('signOut')));
      await expectLater(
        ownerStories.saveDraft('late', design),
        throwsStateError,
      );
      await service.delete(hive, owner);
      expect(remote.calls, ['begin', 'pictures', 'complete', 'signOut']);
      expect(
        await Directory(
          '${dir.path}/${StoryStorageService.directoryName}/${hive.workspaceId}',
        ).exists(),
        isFalse,
      );
      expect(await otherStories.loadDraft('other'), isNotNull);
      expect(await guestStories.loadDraft('guest'), isNotNull);
    },
  );
}
