import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../services/hive_service.dart';
import '../models/story_design.dart';

class SavedStoryTemplate {
  const SavedStoryTemplate({
    required this.id,
    required this.name,
    required this.design,
  });

  final String id;
  final String name;
  final StoryDesign design;
}

/// Story layouts and source photos are local to their original workspace.
/// They are deliberately outside portable workout backups and cloud settings.
class StoryStorageService {
  StoryStorageService(
    this.workspaceId, {
    Directory? root,
    this.currentWorkspace,
  }) : _root = root {
    _validateWorkspace(workspaceId);
  }

  final String workspaceId;
  final Directory? _root;
  final String? Function()? currentWorkspace;
  static const directoryName = 'workout_stories_v1';
  static const maxDocumentBytes = 192 * 1024;
  static const maxTemplates = 50;
  static const maxPhotoBytes = 18 * 1024 * 1024;
  static const maxPhotoStorageBytes = 128 * 1024 * 1024;
  static Future<void> _operations = Future.value();

  static void _validateWorkspace(String id) {
    if (id == HiveService.guestWorkspaceId ||
        RegExp(r'^guest_[a-z0-9]+$').hasMatch(id)) {
      return;
    }
    if (id.startsWith('account_') &&
        HiveService.accountWorkspaceId(id.substring(8)) == id) {
      return;
    }
    throw ArgumentError('Invalid story workspace.');
  }

  void checkWorkspace() {
    if (currentWorkspace != null && currentWorkspace!() != workspaceId) {
      throw StateError('Account changed. Reopen the story editor.');
    }
    if (workspaceId.startsWith('account_') &&
        HiveService.isAccountDeleted(workspaceId.substring(8))) {
      throw StateError('This account has been deleted.');
    }
  }

  static String newId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static void validatePhotoId(String id) {
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
      throw const FormatException('Invalid story photo. Choose it again.');
    }
  }

  static String _draftKey(String id) {
    if (id.isEmpty || id.length > 160) {
      throw const FormatException('Invalid workout for this story.');
    }
    // An identifier is never interpreted as a filesystem path.
    final bytes = utf8.encode(id);
    var first = 0x811c9dc5;
    var second = 0x9e3779b9;
    for (final byte in bytes) {
      first = ((first ^ byte) * 0x01000193) & 0xffffffff;
      second = ((second ^ byte) * 0x85ebca6b) & 0xffffffff;
    }
    return '${first.toRadixString(16).padLeft(8, '0')}${second.toRadixString(16).padLeft(8, '0')}';
  }

  Future<Directory> get workspaceRoot async {
    checkWorkspace();
    final base = await _baseDirectory(_root);
    await _purgeDeleted(base);
    checkWorkspace();
    return _directory(Directory('${base.path}/$workspaceId'));
  }

  static Future<Directory> _baseDirectory(Directory? root) async {
    final documents = root ?? await getApplicationDocumentsDirectory();
    return _directory(Directory('${documents.absolute.path}/$directoryName'));
  }

  static Future<Directory> _directory(Directory directory) async {
    final type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );
    if (type == FileSystemEntityType.link ||
        (type != FileSystemEntityType.notFound &&
            type != FileSystemEntityType.directory)) {
      throw const FileSystemException('Story storage is unavailable.');
    }
    await directory.create(recursive: true);
    return directory;
  }

  Future<Directory> subdirectory(String name) async {
    if (!const {'drafts', 'templates', 'photos'}.contains(name)) {
      throw ArgumentError('Invalid story directory.');
    }
    final owner = await workspaceRoot;
    return _directory(Directory('${owner.path}/$name'));
  }

  Future<T> _run<T>(Future<T> Function() operation) {
    final result = _operations.catchError((Object _) {}).then((_) async {
      checkWorkspace();
      final value = await operation();
      checkWorkspace();
      return value;
    });
    _operations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return result;
  }

  Future<Map<String, dynamic>?> _read(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file ||
        await file.length() > maxDocumentBytes) {
      throw const FormatException('This saved story could not be read.');
    }
    final value = jsonDecode(await file.readAsString());
    if (value is! Map<String, dynamic>) {
      throw const FormatException('This saved story could not be read.');
    }
    if (value['version'] != 1 || value['workspace'] != workspaceId) {
      throw const FormatException('This story belongs to another workspace.');
    }
    return value;
  }

  Future<void> _write(File target, Map<String, dynamic> value) async {
    checkWorkspace();
    final bytes = utf8.encode(jsonEncode(value));
    if (bytes.length > maxDocumentBytes) {
      throw const FormatException('This design is too large to save.');
    }
    if (await FileSystemEntity.type(target.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw const FileSystemException('Story storage is unavailable.');
    }
    final temporary = File('${target.path}.new_${newId()}');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      checkWorkspace();
      await temporary.rename(target.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  Future<void> _validateDesign(StoryDesign design) async {
    // Round-trip validates finite/ranged geometry and bounded text/layers.
    if (StoryDesign.fromJson(design.toJson()) != design) {
      throw const FormatException(
        'This design contains unsupported values. Check its text and style controls.',
      );
    }
    final photo = design.background.photoId;
    if (photo != null) {
      validatePhotoId(photo);
    }
    if (photo != null && design.background.kind == StoryBackgroundKind.photo) {
      final directory = await subdirectory('photos');
      final file = File('${directory.path}/$photo.image');
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        throw const FileSystemException(
          'The background photo is missing. Choose it again before saving.',
        );
      }
    }
  }

  Future<StoryDesign?> loadDraft(String workoutId) => _run(() async {
    final drafts = await subdirectory('drafts');
    final value = await _read(
      File('${drafts.path}/${_draftKey(workoutId)}.json'),
    );
    if (value == null) return null;
    if (value['workout_id'] != workoutId) {
      throw const FormatException('This saved story could not be matched.');
    }
    return StoryDesign.fromJson(
      Map<String, dynamic>.from(value['design'] as Map),
    );
  });

  Future<void> saveDraft(String workoutId, StoryDesign design) =>
      _run(() async {
        final drafts = await subdirectory('drafts');
        final file = File('${drafts.path}/${_draftKey(workoutId)}.json');
        final existing = await _read(file);
        if (existing != null && existing['workout_id'] != workoutId) {
          throw const FormatException('This saved story could not be matched.');
        }
        await _validateDesign(design);
        await _write(file, {
          'version': 1,
          'workspace': workspaceId,
          'workout_id': workoutId,
          'design': design.toJson(),
          'saved_at': DateTime.now().toUtc().toIso8601String(),
        });
      });

  Future<void> deleteDraft(String workoutId) => _run(() async {
    final drafts = await subdirectory('drafts');
    final file = File('${drafts.path}/${_draftKey(workoutId)}.json');
    if (await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.file) {
      await file.delete();
    }
  });

  Future<List<SavedStoryTemplate>> listTemplates() => _run(() async {
    final templates = await subdirectory('templates');
    final saved = <SavedStoryTemplate>[];
    await for (final file in templates.list(followLinks: false)) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      final value = await _read(file);
      if (value == null) continue;
      final id = value['id'];
      final name = value['name'];
      if (id is! String ||
          !RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ||
          name is! String ||
          name.trim().isEmpty ||
          name.length > 80) {
        throw const FormatException('A saved template could not be read.');
      }
      saved.add(
        SavedStoryTemplate(
          id: id,
          name: name,
          design: StoryDesign.fromJson(
            Map<String, dynamic>.from(value['design'] as Map),
          ),
        ),
      );
      if (saved.length > maxTemplates) {
        throw const FormatException('Too many saved story templates.');
      }
    }
    saved.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return saved;
  });

  Future<SavedStoryTemplate> saveTemplate(String name, StoryDesign design) =>
      _run(() async {
        final trimmed = name.trim();
        if (trimmed.isEmpty || trimmed.length > 80) {
          throw const FormatException(
            'Use a template name of 1–80 characters.',
          );
        }
        final templates = await subdirectory('templates');
        final count = await templates
            .list(followLinks: false)
            .where((file) => file is File && file.path.endsWith('.json'))
            .length;
        if (count >= maxTemplates) {
          throw const FormatException(
            'Remove a saved template before adding another.',
          );
        }
        await _validateDesign(design);
        final template = SavedStoryTemplate(
          id: newId(),
          name: trimmed,
          design: design,
        );
        await _write(File('${templates.path}/${template.id}.json'), {
          'version': 1,
          'workspace': workspaceId,
          'id': template.id,
          'name': template.name,
          'design': design.toJson(),
        });
        return template;
      });

  Future<void> deleteTemplate(String id) => _run(() async {
    validatePhotoId(id);
    final templates = await subdirectory('templates');
    final file = File('${templates.path}/$id.json');
    if (await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.file) {
      await file.delete();
    }
  });

  Future<String> storePhoto(Uint8List bytes) => _run(() async {
    if (bytes.isEmpty || bytes.length > maxPhotoBytes) {
      throw const FormatException('This photo is too large to store.');
    }
    final photos = await subdirectory('photos');
    var used = 0;
    await for (final file in photos.list(followLinks: false)) {
      if (file is File && file.path.endsWith('.image')) {
        used += await file.length();
      }
    }
    if (used + bytes.length > maxPhotoStorageBytes) {
      throw const FormatException(
        'Story photo storage is full. Choose a template background.',
      );
    }
    final id = newId();
    final temporary = File('${photos.path}/$id.new');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      checkWorkspace();
      await temporary.rename('${photos.path}/$id.image');
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
    return id;
  });

  Future<Uint8List> loadPhotoBytes(String id) => _run(() async {
    validatePhotoId(id);
    final photos = await subdirectory('photos');
    final file = File('${photos.path}/$id.image');
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const FileSystemException(
        'The background photo is missing. Choose it again.',
      );
    }
    if (await file.length() > maxPhotoBytes) {
      throw const FormatException('The background photo could not be read.');
    }
    return file.readAsBytes();
  });

  /// Call after closing an editor, when its undo-only photo references are no
  /// longer needed. Every saved draft/template (including dormant photo choices)
  /// is retained. Unreadable metadata aborts cleanup rather than risking a photo.
  Future<void> pruneUnusedPhotos({Set<String> retainPhotoIds = const {}}) =>
      _run(() async {
        final referenced = {...retainPhotoIds};
        for (final id in referenced) {
          validatePhotoId(id);
        }
        for (final name in ['drafts', 'templates']) {
          final directory = await subdirectory(name);
          await for (final file in directory.list(followLinks: false)) {
            if (file is! File || !file.path.endsWith('.json')) continue;
            final value = await _read(file);
            if (value == null) continue;
            final design = StoryDesign.fromJson(
              Map<String, dynamic>.from(value['design'] as Map),
            );
            final photo = design.background.photoId;
            if (photo != null) {
              validatePhotoId(photo);
              referenced.add(photo);
            }
          }
        }
        final photos = await subdirectory('photos');
        await for (final file in photos.list(followLinks: false)) {
          if (file is! File) continue;
          final name = file.uri.pathSegments
              .where((part) => part.isNotEmpty)
              .last;
          if (!RegExp(r'^[a-f0-9]{32}\.image$').hasMatch(name)) continue;
          if (!referenced.contains(name.substring(0, 32))) {
            checkWorkspace();
            await file.delete();
          }
        }
      });

  /// A marker prevents recovery from consuming another feature's photo picker.
  Future<void> markPhotoPicker(String? workoutId) => _run(() async {
    if (workoutId != null) _draftKey(workoutId);
    final directory = await workspaceRoot;
    await _write(File('${directory.path}/photo_picker.json'), {
      'version': 1,
      'workspace': workspaceId,
      'workout_id': workoutId,
    });
  });

  Future<bool> hasPendingPhotoPicker(String? workoutId) => _run(() async {
    final directory = await workspaceRoot;
    final value = await _read(File('${directory.path}/photo_picker.json'));
    return value != null && value['workout_id'] == workoutId;
  });

  Future<void> clearPhotoPicker() => _run(() async {
    final directory = await workspaceRoot;
    final file = File('${directory.path}/photo_picker.json');
    if (await file.exists()) await file.delete();
  });

  /// Startup cleanup uses Hive's durable deletion markers. It never scans or
  /// removes guest or still-live account directories.
  static Future<void> purgeDeletedAccounts({Directory? root}) async {
    final result = _operations.catchError((Object _) {}).then((_) async {
      final base = await _baseDirectory(root);
      await _purgeDeleted(base);
    });
    _operations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    await result;
  }

  static Future<void> _purgeDeleted(Directory base) async {
    await for (final entity in base.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = entity.uri.pathSegments
          .where((part) => part.isNotEmpty)
          .last;
      if (!name.startsWith('account_')) continue;
      try {
        _validateWorkspace(name);
      } on ArgumentError {
        continue;
      }
      if (HiveService.isAccountDeleted(name.substring(8))) {
        await _deleteKnownDirectory(entity);
      }
    }
  }

  static Future<void> eraseDeletedAccount(
    String owner, {
    Directory? root,
  }) async {
    final workspace = HiveService.accountWorkspaceId(owner);
    final result = _operations.catchError((Object _) {}).then((_) async {
      final base = await _baseDirectory(root);
      final directory = Directory('${base.path}/$workspace');
      if (await FileSystemEntity.type(directory.path, followLinks: false) ==
          FileSystemEntityType.directory) {
        await _deleteKnownDirectory(directory);
      }
    });
    _operations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    await result;
  }

  static Future<void> _deleteKnownDirectory(Directory directory) async {
    // Traverse without following links; remove link entries themselves.
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is Directory) {
        await _deleteKnownDirectory(entity);
      } else {
        await entity.delete();
      }
    }
    await directory.delete();
  }
}

final storyStorageServiceProvider = Provider<StoryStorageService>((ref) {
  final workspace = ref.watch(hiveServiceProvider).workspaceId;
  return StoryStorageService(
    workspace,
    currentWorkspace: () =>
        ref.mounted ? ref.read(hiveServiceProvider).workspaceId : null,
  );
});
