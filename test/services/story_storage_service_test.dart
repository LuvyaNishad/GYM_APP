import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:leon/features/workout_story/models/story_design.dart';
import 'package:leon/features/workout_story/services/story_media_service.dart';
import 'package:leon/features/workout_story/services/story_storage_service.dart';
import 'package:leon/features/workout_story/services/story_templates.dart';
import 'package:leon/services/backup_service.dart';
import 'package:leon/services/hive_service.dart';

const _owner = '11111111-1111-4111-8111-111111111111';
const _other = '22222222-2222-4222-8222-222222222222';

Uint8List _photo() => Uint8List.fromList(
  img.encodeJpg(img.Image(width: 32, height: 24)..setPixelRgb(0, 0, 255, 0, 0)),
);

class _Picker extends StoryPhotoPicker {
  Uint8List? bytes;
  Completer<Uint8List?>? gate;
  int recoveries = 0;
  final started = Completer<void>();
  @override
  Future<Uint8List?> pickGallery() {
    if (!started.isCompleted) started.complete();
    return gate?.future ?? Future.value(bytes);
  }

  @override
  Future<Uint8List?> pickFile() async => bytes;
  @override
  Future<Uint8List?> recoverLost() async {
    recoveries++;
    return bytes;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late StoryStorageService storage;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('aeon_story_storage_');
    await HiveService.init(storagePath: directory.path);
    storage = StoryStorageService(
      HiveService.accountWorkspaceId(_owner),
      root: directory,
    );
  });
  tearDown(() async {
    await HiveService.close();
    await directory.delete(recursive: true);
  });

  test(
    'drafts and reusable bindings survive reopen without entering workout backups',
    () async {
      final before = const HiveService().snapshot();
      final design = StoryTemplates.all.first.design;
      await storage.saveDraft('workout/with/path', design);
      final personal = await storage.saveTemplate('My sage layout', design);
      final reopened = StoryStorageService(
        storage.workspaceId,
        root: directory,
      );
      expect(
        (await reopened.loadDraft('workout/with/path'))!.toJson(),
        design.toJson(),
      );
      final templates = await reopened.listTemplates();
      expect(templates.single.id, personal.id);
      expect(
        templates.single.design.layers.any((layer) => layer.stat != null),
        isTrue,
      );
      expect(const HiveService().snapshot(), before);
      final backup = utf8.decode(
        await BackupService(const HiveService()).export(),
      );
      expect(backup, isNot(contains('workout_stories_v1')));
      expect(backup, isNot(contains('My sage layout')));
      final other = StoryStorageService(
        HiveService.accountWorkspaceId(_other),
        root: directory,
      );
      expect(await other.loadDraft('workout/with/path'), isNull);
      expect(await other.listTemplates(), isEmpty);
    },
  );

  test(
    'imported photo persists with design and missing photo fails explicitly',
    () async {
      final media = StoryMediaService(storage, picker: _Picker());
      final id = await media.importBytes(_photo());
      final design = StoryTemplates.all.first.design.copyWith(
        background: StoryBackground(
          kind: StoryBackgroundKind.photo,
          photoId: id,
        ),
      );
      await storage.saveDraft('w1', design);
      final reopened = StoryStorageService(
        storage.workspaceId,
        root: directory,
      );
      final restored = (await reopened.loadDraft('w1'))!;
      expect(restored.background.photoId, id);
      expect(
        img.decodeImage(await StoryMediaService(reopened).loadBytes(id)),
        isNotNull,
      );
      final photos = await storage.subdirectory('photos');
      await File('${photos.path}/$id.image').delete();
      await expectLater(
        media.loadBytes(id),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        storage.saveDraft('w1', design),
        throwsA(isA<FileSystemException>()),
      );
      expect((await storage.loadDraft('w1'))!.background.photoId, id);
      final solid = design.copyWith(
        background: design.background.copyWith(kind: StoryBackgroundKind.solid),
      );
      await storage.saveDraft('w1', solid);
      expect(
        (await storage.loadDraft('w1'))!.background.kind,
        StoryBackgroundKind.solid,
      );
    },
  );

  test(
    'gallery cancellation retains draft and clears recovery marker',
    () async {
      final design = StoryTemplates.all.first.design;
      await storage.saveDraft('w1', design);
      final picker = _Picker();
      final media = StoryMediaService(storage, picker: picker);
      expect(await media.importGallery(workoutId: 'w1'), isNull);
      expect(await storage.hasPendingPhotoPicker('w1'), isFalse);
      expect((await storage.loadDraft('w1'))!.toJson(), design.toJson());
    },
  );

  test(
    'lost picker recovery is limited to its original owner and workout',
    () async {
      final picker = _Picker()..bytes = _photo();
      final media = StoryMediaService(storage, picker: picker);
      expect(await media.recoverLostPhoto(workoutId: 'w1'), isNull);
      await storage.markPhotoPicker('w1');
      expect(await media.recoverLostPhoto(workoutId: 'w2'), isNull);
      final other = StoryStorageService(
        HiveService.accountWorkspaceId(_other),
        root: directory,
      );
      expect(
        await StoryMediaService(
          other,
          picker: picker,
        ).recoverLostPhoto(workoutId: 'w1'),
        isNull,
      );
      expect(picker.recoveries, 0);
      final recovered = await media.recoverLostPhoto(workoutId: 'w1');
      expect(recovered, isNotNull);
      expect(picker.recoveries, 1);
      expect(await storage.hasPendingPhotoPicker('w1'), isFalse);
    },
  );

  test(
    'owner transition during picking never writes photos to another workspace',
    () async {
      var current = storage.workspaceId;
      final bound = StoryStorageService(
        storage.workspaceId,
        root: directory,
        currentWorkspace: () => current,
      );
      final picker = _Picker()..gate = Completer<Uint8List?>();
      final pending = StoryMediaService(
        bound,
        picker: picker,
      ).importGallery(workoutId: 'w1');
      await picker.started.future;
      current = HiveService.accountWorkspaceId(_other);
      final failure = expectLater(pending, throwsStateError);
      picker.gate!.complete(_photo());
      await failure;
      final photos = await storage.subdirectory('photos');
      expect(await photos.list().toList(), isEmpty);
      expect(await storage.hasPendingPhotoPicker('w1'), isTrue);
    },
  );

  test(
    'source validation and unsafe photo identifiers retain saved design',
    () async {
      final design = StoryTemplates.all.first.design;
      await storage.saveDraft('w1', design);
      final media = StoryMediaService(storage);
      await expectLater(
        media.importBytes(Uint8List.fromList([1, 2, 3])),
        throwsFormatException,
      );
      await expectLater(
        media.loadBytes('../another-owner/photo'),
        throwsFormatException,
      );
      expect((await storage.loadDraft('w1'))!.toJson(), design.toJson());
      expect(
        () => StoryStorageService('../outside', root: directory),
        throwsArgumentError,
      );
    },
  );

  test(
    'photo cleanup retains saved and explicitly protected references',
    () async {
      final first = await storage.storePhoto(_photo());
      final second = await storage.storePhoto(_photo());
      final unsaved = await storage.storePhoto(_photo());
      final draft = StoryTemplates.all.first.design.copyWith(
        background: StoryBackground(
          kind: StoryBackgroundKind.solid,
          photoId: first,
        ),
      );
      final templateDesign = draft.copyWith(
        background: StoryBackground(
          kind: StoryBackgroundKind.photo,
          photoId: second,
        ),
      );
      await storage.saveDraft('w1', draft);
      final template = await storage.saveTemplate(
        'Photo template',
        templateDesign,
      );
      await storage.pruneUnusedPhotos(retainPhotoIds: {unsaved});
      expect(await storage.loadPhotoBytes(first), isNotEmpty);
      expect(await storage.loadPhotoBytes(second), isNotEmpty);
      expect(await storage.loadPhotoBytes(unsaved), isNotEmpty);
      await storage.deleteTemplate(template.id);
      await storage.pruneUnusedPhotos();
      expect(await storage.loadPhotoBytes(first), isNotEmpty);
      await expectLater(
        storage.loadPhotoBytes(second),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        storage.loadPhotoBytes(unsaved),
        throwsA(isA<FileSystemException>()),
      );
    },
  );

  test(
    'photo cleanup aborts on unreadable metadata before deleting anything',
    () async {
      final orphan = await storage.storePhoto(_photo());
      await storage.saveDraft('w1', StoryTemplates.all.first.design);
      final drafts = await storage.subdirectory('drafts');
      final saved =
          (await drafts
                  .list()
                  .where((file) => file.path.endsWith('.json'))
                  .first)
              as File;
      await saved.writeAsString('{broken');
      await expectLater(storage.pruneUnusedPhotos(), throwsFormatException);
      expect(await storage.loadPhotoBytes(orphan), isNotEmpty);
    },
  );

  test(
    'normalization bakes orientation, strips EXIF and bounds imported dimensions',
    () {
      final original = img.Image(width: 40, height: 20);
      original.exif.imageIfd.orientation = 6;
      final normalized = img.decodeImage(
        normalizeStoryPhotoBytes(Uint8List.fromList(img.encodeJpg(original))),
      )!;
      expect(normalized.width, 20);
      expect(normalized.height, 40);
      expect(normalized.exif.imageIfd.orientation, isNull);
      final wide = img.Image(width: 3000, height: 30);
      final resized = img.decodeImage(
        normalizeStoryPhotoBytes(Uint8List.fromList(img.encodeJpg(wide))),
      )!;
      expect(resized.width, storyPhotoMaxDimension);
      expect(resized.height, greaterThan(0));
    },
  );

  test(
    'startup cleanup removes only tombstoned owners and rejects stale writes',
    () async {
      final other = StoryStorageService(
        HiveService.accountWorkspaceId(_other),
        root: directory,
      );
      final guest = StoryStorageService('guest', root: directory);
      final design = StoryTemplates.all.first.design;
      await storage.saveDraft('w1', design);
      final photo = await StoryMediaService(storage).importBytes(_photo());
      expect(await StoryMediaService(storage).loadBytes(photo), isNotEmpty);
      await other.saveDraft('w2', design);
      await guest.saveDraft('w3', design);
      await HiveService.eraseDeletedAccount(_owner);
      await HiveService.close();
      await HiveService.init(storagePath: directory.path);
      await StoryStorageService.purgeDeletedAccounts(root: directory);
      final ownerDirectory = Directory(
        '${directory.path}/${StoryStorageService.directoryName}/${storage.workspaceId}',
      );
      expect(await ownerDirectory.exists(), isFalse);
      await expectLater(storage.saveDraft('late', design), throwsStateError);
      expect(await other.loadDraft('w2'), isNotNull);
      expect(await guest.loadDraft('w3'), isNotNull);
    },
  );
}
