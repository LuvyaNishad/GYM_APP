import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/workout_story/models/story_design.dart';
import 'package:leon/features/workout_story/providers/story_editor_provider.dart';
import 'package:leon/features/workout_story/rendering/story_renderer.dart';
import 'package:leon/features/workout_story/screens/workout_story_screen.dart';
import 'package:leon/features/workout_story/services/story_media_service.dart';
import 'package:leon/features/workout_story/services/story_storage_service.dart';
import 'package:leon/features/workout_story/services/story_templates.dart';
import 'package:leon/features/workout_story/widgets/story_editor_canvas.dart';
import 'package:leon/models/workout_model.dart';
import 'package:leon/services/export_file_service.dart';
import 'package:leon/services/hive_service.dart';

import '../../helpers/memory_hive_service.dart';

class _Picker implements StoryPhotoPicker {
  _Picker({this.recoveryError});
  final Object? recoveryError;
  @override
  Future<Uint8List?> pickGallery() async => null;
  @override
  Future<Uint8List?> pickFile() async => null;
  @override
  Future<Uint8List?> recoverLost() async {
    if (recoveryError != null) throw recoveryError!;
    return null;
  }
}

class _ControlledStorage extends StoryStorageService {
  _ControlledStorage(super.workspaceId, {required super.root});
  Completer<void>? loadGate, saveGate;
  final saveStarted = Completer<void>();
  final saveGates = <int, Completer<void>>{};
  final saveTextGates = <String, Completer<void>>{};
  final requestedSaves = <StoryDesign>[];
  bool failRestore = false;
  bool failTemplate = false;
  Completer<void>? templateGate;
  int templateCalls = 0;
  int saveCalls = 0;
  int completedSaveCalls = 0;

  @override
  Future<StoryDesign?> loadDraft(String workoutId) async {
    await loadGate?.future;
    if (failRestore) throw const FileSystemException('Restore unavailable');
    return super.loadDraft(workoutId);
  }

  @override
  Future<void> saveDraft(String workoutId, StoryDesign design) async {
    saveCalls++;
    requestedSaves.add(design);
    if (!saveStarted.isCompleted) saveStarted.complete();
    await (saveTextGates[design.layers.first.text]?.future ??
        saveGates[saveCalls]?.future ??
        saveGate?.future);
    await super.saveDraft(workoutId, design);
    completedSaveCalls++;
  }

  @override
  Future<SavedStoryTemplate> saveTemplate(
    String name,
    StoryDesign design,
  ) async {
    templateCalls++;
    await templateGate?.future;
    if (failTemplate) {
      throw const FileSystemException('Template save unavailable');
    }
    return super.saveTemplate(name, design);
  }
}

class _DelayedPhotoMedia extends StoryMediaService {
  _DelayedPhotoMedia(super.storage, this.photoA, this.photoB);
  static const idA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  static const idB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  final ui.Image photoA, photoB;
  final decodeB = Completer<void>();

  @override
  Future<String?> recoverLostPhoto({String? workoutId}) async => null;

  @override
  Future<String?> importGallery({String? workoutId}) async => idB;

  @override
  Future<ui.Image> decode(String photoId) async {
    if (photoId == idB) {
      await decodeB.future;
      return photoB.clone();
    }
    return photoA.clone();
  }
}

class _NoRecoveryMedia extends StoryMediaService {
  _NoRecoveryMedia(super.storage) : super(picker: _Picker());
  @override
  Future<String?> recoverLostPhoto({String? workoutId}) async => null;
}

class _Files extends ExportFileService {
  bool failSave = false, failShare = false;
  final saves = <Uint8List>[], shares = <Uint8List>[];
  @override
  Future<String?> save(String name, String mime, Uint8List bytes) async {
    saves.add(Uint8List.fromList(bytes));
    if (failSave) throw const FileSystemException('Save unavailable');
    return null;
  }

  @override
  Future<bool> share(String name, String mime, Uint8List bytes) async {
    shares.add(Uint8List.fromList(bytes));
    if (failShare) throw StateError('Share unavailable');
    return false;
  }
}

final _workout = WorkoutModel(
  id: 'story_screen_workout',
  userId: 'guest_user',
  name: 'Push day with a complete realistic workout name',
  date: DateTime(2026, 11, 13, 18),
  durationSeconds: 3120,
  notes: 'Private notes must remain outside the story.',
  exercises: const [
    WorkoutExercise(
      exerciseId: 'bench',
      exerciseName: 'Barbell Bench Press',
      muscleGroup: 'Chest',
      sets: [
        WorkoutSet(weightKg: 20, reps: 10, isWarmup: true),
        WorkoutSet(weightKg: 60, reps: 8, isPr: true),
        WorkoutSet(weightKg: 60, reps: 8),
      ],
    ),
    WorkoutExercise(
      exerciseId: 'row',
      exerciseName: 'Single Arm Cable Row',
      muscleGroup: 'Back',
      sets: [
        WorkoutSet(weightKg: 17.5, reps: 10, weightKgRight: 20, repsRight: 9),
      ],
    ),
  ],
);

StoryDesign _simpleDesign() => StoryDesign(
  layers: const [
    StoryLayer(
      id: 'caption',
      text: 'Keep showing up.',
      x: .5,
      y: .25,
      width: .75,
      fontSize: 28,
    ),
    StoryLayer(
      id: 'duration',
      stat: StoryStat.duration,
      x: .5,
      y: .6,
      width: .7,
      fontSize: 42,
    ),
  ],
);

class _Fixture {
  _Fixture(this.container, this.storage, this.files, this.directory);
  final ProviderContainer container;
  final StoryStorageService storage;
  final _Files files;
  final Directory directory;
}

Future<void> _ready(WidgetTester tester) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 2),
      );
      return;
    }
  }
  fail('Editor remained busy after a bounded real I/O wait.');
}

// Native file I/O may complete a callback in the widget test's fake zone.
// Keep pumping that zone instead of awaiting the operation solely in runAsync.
Future<T> _io<T>(WidgetTester tester, Future<T> Function() operation) async {
  var completed = false;
  T? value;
  Object? failure;
  StackTrace? stack;
  unawaited(
    operation().then<void>(
      (result) {
        value = result;
        completed = true;
      },
      onError: (Object error, StackTrace trace) {
        failure = error;
        stack = trace;
        completed = true;
      },
    ),
  );
  await _waitFor(tester, () => completed, 'Local story I/O completed');
  if (failure != null) Error.throwWithStackTrace(failure!, stack!);
  return value as T;
}

Future<void> _until(
  WidgetTester tester,
  Finder target, {
  bool absent = false,
}) => _waitFor(
  tester,
  () => target.evaluate().isNotEmpty != absent,
  'Waiting for ${absent ? 'dismissal of' : ''} $target',
);

Future<void> _waitFor(
  WidgetTester tester,
  bool Function() condition,
  String reason,
) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    if (condition()) {
      await _ready(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(condition(), isTrue, reason: reason);
}

Future<_Fixture> _mount(
  WidgetTester tester, {
  StoryDesign? design,
  double width = 390,
  double height = 900,
  double scale = 1,
  double keyboard = 0,
  GlobalKey? capture,
  bool launcher = false,
  bool restoreDraft = false,
  bool waitForReady = true,
  StoryPhotoPicker? picker,
  bool recoverPhotos = false,
  StoryMediaService Function(StoryStorageService)? mediaFactory,
  StoryStorageService Function(String, Directory)? storageFactory,
  Future<void> Function(StoryStorageService)? prepareStorage,
}) async {
  await tester.runAsync(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    await StoryRenderer.ensureFonts();
  });
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final directory = (await tester.runAsync(
    () => Directory.systemTemp.createTemp('aeon-story-ui-'),
  ))!;
  final hive = MemoryHiveService();
  final storage =
      storageFactory?.call(hive.workspaceId, directory) ??
      StoryStorageService(
        hive.workspaceId,
        root: directory,
        currentWorkspace: () => hive.workspaceId,
      );
  if (prepareStorage != null) {
    await _io(tester, () => prepareStorage(storage));
  }
  final files = _Files();
  final container = ProviderContainer(
    overrides: [
      hiveServiceProvider.overrideWithValue(hive),
      storyStorageServiceProvider.overrideWithValue(storage),
      storyMediaServiceProvider.overrideWithValue(
        mediaFactory?.call(storage) ??
            (recoverPhotos
                ? StoryMediaService(storage, picker: picker ?? _Picker())
                : _NoRecoveryMedia(storage)),
      ),
      exportFileServiceProvider.overrideWithValue(files),
    ],
  );
  addTearDown(() async {
    await _io(tester, storage.listTemplates);
    container.dispose();
    if (await directory.exists()) await directory.delete(recursive: true);
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: RepaintBoundary(
        key: capture,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              viewInsets: EdgeInsets.only(bottom: keyboard),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: launcher
              ? Builder(
                  builder: (context) => Scaffold(
                    body: Center(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                WorkoutStoryScreen(workout: _workout),
                          ),
                        ),
                        child: const Text('Open story'),
                      ),
                    ),
                  ),
                )
              : WorkoutStoryScreen(
                  workout: _workout,
                  initialDesign: restoreDraft
                      ? null
                      : design ?? _simpleDesign(),
                ),
        ),
      ),
    ),
  );
  if (waitForReady) await _ready(tester);
  return _Fixture(container, storage, files, directory);
}

StoryDesign _displayedDesign(WidgetTester tester) =>
    tester.widget<StoryEditorCanvas>(find.byType(StoryEditorCanvas)).design;

Future<void> _capture(
  WidgetTester tester,
  GlobalKey boundary,
  String name,
) async {
  if (!const bool.fromEnvironment('CAPTURE_STORY')) return;
  await tester.runAsync(() async {
    final directory = Directory('build/story_editor');
    await directory.create(recursive: true);
    final image =
        await (boundary.currentContext!.findRenderObject()
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 1);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '${directory.path}/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  for (final width in [320.0, 390.0, 1280.0]) {
    testWidgets(
      'real story editor at ${width.toInt()} keeps editor actions readable',
      (tester) async {
        final boundary = GlobalKey();
        await _mount(
          tester,
          width: width,
          scale: width == 320 ? 2 : 1,
          design: StoryTemplates.all.first.design,
          capture: boundary,
        );
        expect(find.byKey(const ValueKey('story-canvas')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('story-preview')).hitTestable(),
          findsOneWidget,
        );
        expect(find.text('Templates').hitTestable(), findsOneWidget);
        if (width == 320) {
          expect(
            tester.getSize(find.text('Create story')).height,
            lessThanOrEqualTo(120),
          );
          expect(
            tester.getSize(find.text('Templates')).height,
            lessThanOrEqualTo(36),
          );
          await tester.ensureVisible(find.text('Background'));
          await tester.pumpAndSettle();
          expect(
            tester.getSize(find.text('Background')).height,
            lessThanOrEqualTo(36),
          );
        }
        expect(find.text('Background').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _capture(tester, boundary, 'editor_${width.toInt()}');
        if (width == 390) {
          await tester.tap(find.text('Templates').last);
          await _until(tester, find.text('Sage glow'));
          expect(find.text('Sage glow'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _capture(tester, boundary, 'templates_390');
          await tester.tap(find.byTooltip('Close controls'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Background').last);
          await tester.pumpAndSettle();
          expect(find.text('Choose photo').hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _capture(tester, boundary, 'background_390');
          await tester.tap(find.byTooltip('Close controls'));
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('editor actions cannot mutate a draft while it is loading', (
    tester,
  ) async {
    late _ControlledStorage storage;
    await _mount(
      tester,
      restoreDraft: true,
      waitForReady: false,
      storageFactory: (workspace, directory) =>
          storage = _ControlledStorage(workspace, root: directory)
            ..loadGate = Completer<void>(),
    );
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byType(StoryEditorCanvas), findsNothing);
    for (final label in [
      'Templates',
      'Stats',
      'Text',
      'Background',
      'Elements',
    ]) {
      await tester.tap(find.text(label).last);
      await tester.pump();
    }
    expect(find.byTooltip('Close controls'), findsNothing);
    expect(storage.saveCalls, 0);
    expect(tester.takeException(), isNull);
    storage.loadGate!.complete();
    await _ready(tester);
    expect(find.byType(StoryEditorCanvas), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('slow close saves the latest design and locks editor actions', (
    tester,
  ) async {
    late _ControlledStorage storage;
    final fixture = await _mount(
      tester,
      launcher: true,
      storageFactory: (workspace, directory) =>
          storage = _ControlledStorage(workspace, root: directory),
    );
    await tester.tap(find.text('Open story'));
    await _until(tester, find.byType(StoryEditorCanvas));
    storage.saveGate = Completer<void>();
    final rect = tester.getRect(find.byKey(const ValueKey('story-canvas')));
    final layer = _displayedDesign(tester).layers.first;
    final center =
        rect.topLeft + Offset(rect.width * layer.x, rect.height * layer.y);
    await tester.dragFrom(center, const Offset(28, 16));
    await tester.pump();
    final closingDesign = _displayedDesign(tester);
    await tester.tap(find.byTooltip('Close story editor'));
    await tester.pump();
    await tester.runAsync(
      () => storage.saveStarted.future.timeout(const Duration(seconds: 2)),
    );
    await tester.tap(find.text('Text').last, warnIfMissed: false);
    await tester.dragFrom(center, const Offset(36, 18));
    await tester.pump();
    expect(find.byTooltip('Close controls'), findsNothing);
    expect(_displayedDesign(tester), closingDesign);
    storage.saveGate!.complete();
    await _until(tester, find.text('Open story'));
    expect(find.text('Open story').hitTestable(), findsOneWidget);
    final saved = await _io(
      tester,
      () => fixture.storage.loadDraft(_workout.id),
    );
    expect(saved, closingDesign);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('lost-photo recovery failure retains a restored local draft', (
    tester,
  ) async {
    final saved = _simpleDesign().copyWith(
      layers: [
        _simpleDesign().layers.first.copyWith(text: 'My saved layout.'),
        _simpleDesign().layers.last,
      ],
    );
    final fixture = await _mount(
      tester,
      restoreDraft: true,
      recoverPhotos: true,
      picker: _Picker(recoveryError: StateError('Photo recovery unavailable')),
      prepareStorage: (storage) async {
        await storage.saveDraft(_workout.id, saved);
        await storage.markPhotoPicker(_workout.id);
      },
    );
    expect(_displayedDesign(tester), saved);
    expect(find.textContaining('Could not restore your design.'), findsNothing);
    await tester.tap(find.text('Text').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('story-custom-text')),
      'Still editable after recovery failed.',
    );
    await tester.pump();
    expect(
      _displayedDesign(tester).layers.last.text,
      'Still editable after recovery failed.',
    );
    await tester.tap(find.byTooltip('Close controls'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Story options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save draft now'));
    await _until(tester, find.text('Draft saved on this device'));
    final updated = await _io(
      tester,
      () => fixture.storage.loadDraft(_workout.id),
    );
    expect(updated!.layers.first.text, 'My saved layout.');
    expect(updated.layers.last.text, 'Still editable after recovery failed.');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'close flushes the current undo state after an older queued save',
    (tester) async {
      late _ControlledStorage storage;
      final fixture = await _mount(
        tester,
        launcher: true,
        storageFactory: (workspace, directory) =>
            storage = _ControlledStorage(workspace, root: directory),
      );
      await tester.tap(find.text('Open story'));
      await _until(tester, find.byType(StoryEditorCanvas));
      await tester.pump(const Duration(seconds: 1));
      await _waitFor(
        tester,
        () =>
            storage.saveCalls > 0 &&
            storage.completedSaveCalls == storage.saveCalls,
        'Initial draft autosave finished',
      );
      storage.saveCalls = 0;
      storage.completedSaveCalls = 0;
      storage.requestedSaves.clear();
      final initial = _displayedDesign(tester);
      final editor = fixture.container.read(
        storyEditorProvider(initial).notifier,
      );
      final designB = initial.copyWith(
        layers: [
          initial.layers.first.copyWith(text: 'Saved layout B'),
          ...initial.layers.skip(1),
        ],
      );
      final designC = designB.copyWith(
        layers: [
          designB.layers.first.copyWith(text: 'Queued layout C'),
          ...designB.layers.skip(1),
        ],
      );
      storage.saveTextGates['Saved layout B'] = Completer<void>();
      storage.saveTextGates['Queued layout C'] = Completer<void>();
      Future<void> queueSave() async {
        await tester.tap(find.byTooltip('Story options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save draft now'));
        await tester.pumpAndSettle();
      }

      editor.updateDesign(designB);
      await tester.pump();
      expect(_displayedDesign(tester), designB);
      await queueSave();
      editor.updateDesign(designC);
      await tester.pump();
      expect(_displayedDesign(tester), designC);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      expect(_displayedDesign(tester), designB);
      storage.saveTextGates['Saved layout B']!.complete();
      await _waitFor(
        tester,
        () => storage.requestedSaves.any(
          (design) => design.layers.first.text == 'Queued layout C',
        ),
        'Queued C save started',
      );
      await tester.tap(find.byTooltip('Close story editor'));
      await tester.pumpAndSettle();
      expect(find.byType(StoryEditorCanvas), findsOneWidget);
      storage.saveTextGates['Queued layout C']!.complete();
      await _until(tester, find.text('Open story'));
      expect(find.text('Open story').hitTestable(), findsOneWidget);
      final saved = await _io(tester, () => storage.loadDraft(_workout.id));
      expect(saved, designB);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'failed draft restore cannot overwrite the existing saved layout',
    (tester) async {
      late _ControlledStorage storage;
      final saved = _simpleDesign();
      await _mount(
        tester,
        restoreDraft: true,
        storageFactory: (workspace, directory) =>
            storage = _ControlledStorage(workspace, root: directory),
        prepareStorage: (value) async {
          await value.saveDraft(_workout.id, saved);
          storage.saveCalls = 0;
          storage.failRestore = true;
        },
      );
      expect(
        find.textContaining('Could not restore your design.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Text').last, warnIfMissed: false);
      await tester.pump();
      expect(find.byTooltip('Close controls'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 1));
      expect(storage.saveCalls, 0);
      storage.failRestore = false;
      final retained = await _io(tester, () => storage.loadDraft(_workout.id));
      expect(retained, saved);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('undo keeps photo A when a replaced photo B finishes decoding', (
    tester,
  ) async {
    Future<ui.Image> makePhoto(Color color) async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(color, BlendMode.src);
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(16, 16);
      } finally {
        picture.dispose();
      }
    }

    final photoA = (await tester.runAsync(() => makePhoto(Colors.red)))!;
    final photoB = (await tester.runAsync(() => makePhoto(Colors.blue)))!;
    addTearDown(photoA.dispose);
    addTearDown(photoB.dispose);
    late _DelayedPhotoMedia media;
    await _mount(
      tester,
      design: _simpleDesign().copyWith(
        background: const StoryBackground(
          kind: StoryBackgroundKind.photo,
          photoId: _DelayedPhotoMedia.idA,
        ),
      ),
      mediaFactory: (storage) =>
          media = _DelayedPhotoMedia(storage, photoA, photoB),
      prepareStorage: (storage) async {
        final photos = await storage.subdirectory('photos');
        for (final entry in {
          _DelayedPhotoMedia.idA: photoA,
          _DelayedPhotoMedia.idB: photoB,
        }.entries) {
          final bytes = await entry.value.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File('${photos.path}/${entry.key}.image').writeAsBytes(
            bytes!.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
        }
      },
    );
    final loadedA = tester
        .widget<StoryEditorCanvas>(find.byType(StoryEditorCanvas))
        .photo;
    expect(loadedA, isNotNull);
    await tester.tap(find.text('Background').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose photo'));
    await _waitFor(
      tester,
      () =>
          _displayedDesign(tester).background.photoId == _DelayedPhotoMedia.idB,
      'Imported photo B was selected',
    );
    await tester.tap(find.byTooltip('Close controls'));
    await tester.pumpAndSettle();
    expect(_displayedDesign(tester).background.photoId, _DelayedPhotoMedia.idB);
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(_displayedDesign(tester).background.photoId, _DelayedPhotoMedia.idA);
    media.decodeB.complete();
    await _ready(tester);
    expect(
      tester.widget<StoryEditorCanvas>(find.byType(StoryEditorCanvas)).photo,
      same(loadedA),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final viewport in [
    (width: 390.0, height: 900.0, scale: 1.0),
    (width: 320.0, height: 640.0, scale: 2.0),
  ]) {
    testWidgets(
      'real canvas drag and transform handles each undo as one action at ${viewport.width.toInt()}x${viewport.height.toInt()}',
      (tester) async {
        final boundary = GlobalKey();
        await _mount(
          tester,
          width: viewport.width,
          height: viewport.height,
          scale: viewport.scale,
          capture: boundary,
        );
        final before = _displayedDesign(tester);
        final canvas = find.byKey(const ValueKey('story-canvas'));
        final rect = tester.getRect(canvas);
        expect(rect.width, greaterThan(0));
        expect(rect.height, greaterThan(0));
        expect(
          find.ancestor(of: canvas, matching: find.byType(Scrollable)),
          findsNothing,
        );
        await _capture(
          tester,
          boundary,
          'editor_drag_${viewport.width.toInt()}_${viewport.height.toInt()}',
        );
        final layer = before.layers.first;
        final center =
            rect.topLeft + Offset(rect.width * layer.x, rect.height * layer.y);
        await tester.dragFrom(center, const Offset(80, 70));
        await tester.pumpAndSettle();
        expect(tester.getRect(canvas), rect);
        final moved = _displayedDesign(tester).layers.first;
        expect(moved.x, greaterThan(layer.x));
        expect(moved.y, greaterThan(layer.y));
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(_displayedDesign(tester), before);

        await tester.tapAt(center);
        await tester.pumpAndSettle();
        final resize = find.byIcon(Icons.open_in_full);
        expect(resize.hitTestable(), findsOneWidget);
        // Cross Flutter's pan touch slop before checking a real resize.
        await tester.drag(resize, const Offset(48, 24));
        await tester.pumpAndSettle();
        expect(
          _displayedDesign(tester).layers.first.fontSize,
          isNot(layer.fontSize),
        );
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(_displayedDesign(tester), before);

        final rotate = find.byIcon(Icons.rotate_right);
        final rotationGesture = await tester.startGesture(
          tester.getCenter(rotate),
        );
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          tester
              .widget<StoryEditorCanvas>(find.byType(StoryEditorCanvas))
              .selectedId,
          layer.id,
        );
        await rotationGesture.moveBy(const Offset(20, 6));
        await tester.pump();
        await rotationGesture.moveBy(const Offset(25, 15));
        await rotationGesture.up();
        await tester.pumpAndSettle();
        expect(
          _displayedDesign(tester).layers.first.rotation.abs(),
          greaterThan(.01),
        );
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(_displayedDesign(tester), before);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'two-pointer pinch and rotation stay editable as one undo action',
    (tester) async {
      await _mount(tester);
      final before = _displayedDesign(tester);
      final layer = before.layers.first;
      final rect = tester.getRect(find.byKey(const ValueKey('story-canvas')));
      final center =
          rect.topLeft + Offset(rect.width * layer.x, rect.height * layer.y);
      final first = await tester.startGesture(
        center - const Offset(30, 0),
        pointer: 1,
      );
      final second = await tester.startGesture(
        center + const Offset(30, 0),
        pointer: 2,
      );
      await tester.pump();
      await first.moveBy(const Offset(-20, -10));
      await second.moveBy(const Offset(20, 10));
      await tester.pump();
      await first.moveBy(const Offset(-15, -10));
      await second.moveBy(const Offset(15, 10));
      await tester.pump();
      await first.up();
      await second.up();
      await tester.pumpAndSettle();
      final transformed = _displayedDesign(tester).layers.first;
      expect(transformed.fontSize, greaterThan(layer.fontSize));
      expect(transformed.width, greaterThan(layer.width));
      expect(transformed.rotation.abs(), greaterThan(.01));
      expect(
        tester
            .widget<StoryEditorCanvas>(find.byType(StoryEditorCanvas))
            .selectedId,
        layer.id,
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(_displayedDesign(tester), before);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'failed template save retains the name and supports a locked retry',
    (tester) async {
      late _ControlledStorage storage;
      await _mount(
        tester,
        storageFactory: (workspace, directory) =>
            storage = _ControlledStorage(workspace, root: directory),
      );
      storage.failTemplate = true;
      storage.templateGate = Completer<void>();
      await tester.tap(find.byTooltip('Story options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save as template'));
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, 'My favorite layout');
      await tester.tap(find.text('Save template'));
      await tester.pump();
      expect(tester.widget<TextField>(field).enabled, false);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Cancel'))
            .onPressed,
        isNull,
      );
      storage.templateGate!.complete();
      await _ready(tester);
      expect(
        find.text('Could not save this template. Try again.'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(field).controller!.text,
        'My favorite layout',
      );
      expect(tester.widget<TextField>(field).enabled, true);
      storage.failTemplate = false;
      await tester.tap(find.text('Save template'));
      await _until(tester, find.text('Save your template'), absent: true);
      expect(find.text('Save your template'), findsNothing);
      final saved = await _io(tester, storage.listTemplates);
      expect(saved.single.name, 'My favorite layout');
      expect(storage.templateCalls, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('custom caption edits save and reopen from the local draft', (
    tester,
  ) async {
    final fixture = await _mount(tester, launcher: true);
    await tester.tap(find.text('Open story'));
    await _until(tester, find.byType(StoryEditorCanvas));
    final before = _displayedDesign(tester).layers.length;
    await tester.tap(find.text('Text').last);
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('story-custom-text'));
    await tester.enterText(field, 'Strong session today.');
    await tester.pump();
    await tester.tap(find.byTooltip('Close controls'));
    await tester.pumpAndSettle();
    expect(_displayedDesign(tester).layers.length, before + 1);
    await tester.tap(find.byTooltip('Close story editor'));
    await _until(tester, find.text('Open story'));
    expect(find.text('Open story').hitTestable(), findsOneWidget);
    final saved = await _io(
      tester,
      () => fixture.storage.loadDraft(_workout.id),
    );
    expect(saved!.layers.last.text, 'Strong session today.');
    await tester.tap(find.text('Open story'));
    await _until(tester, find.byType(StoryEditorCanvas));
    expect(_displayedDesign(tester).layers.last.text, 'Strong session today.');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'keyboard and large text keep real caption editing controls reachable',
    (tester) async {
      final boundary = GlobalKey();
      await _mount(
        tester,
        width: 320,
        scale: 2,
        keyboard: 300,
        capture: boundary,
      );
      await tester.tap(find.text('Text').last);
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('story-custom-text'));
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      expect(field.hitTestable(), findsOneWidget);
      await tester.enterText(field, 'A complete caption on a small phone.');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close controls').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capture(tester, boundary, 'controls_320_keyboard');
      await tester.tap(find.byTooltip('Close controls'));
      await tester.pumpAndSettle();
      expect(
        _displayedDesign(tester).layers.last.text,
        'A complete caption on a small phone.',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'PNG preview save/share failure and cancellation preserve the ready image',
    (tester) async {
      final fixture = await _mount(tester);
      await tester.tap(find.byKey(const ValueKey('story-preview')));
      await _ready(tester);
      expect(find.byType(StoryExportPreview), findsOneWidget);
      final preview = tester.widget<StoryExportPreview>(
        find.byType(StoryExportPreview),
      );
      await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(preview.bytes);
        try {
          final image = (await codec.getNextFrame()).image;
          expect(image.width, 1080);
          expect(image.height, 1920);
          image.dispose();
        } finally {
          codec.dispose();
        }
      });
      fixture.files.failSave = true;
      await tester.tap(find.byKey(const ValueKey('story-save-image')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not save your image.'), findsOneWidget);
      fixture.files.failSave = false;
      await tester.tap(find.byKey(const ValueKey('story-save-image')));
      await tester.pumpAndSettle();
      expect(
        find.text('Save cancelled. Your story is ready to retry.'),
        findsOneWidget,
      );
      fixture.files.failShare = true;
      await tester.tap(find.byKey(const ValueKey('story-share-image')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not share your image.'),
        findsOneWidget,
      );
      fixture.files.failShare = false;
      await tester.tap(find.byKey(const ValueKey('story-share-image')));
      await tester.pumpAndSettle();
      expect(
        find.text('Sharing cancelled. Your story is ready to retry.'),
        findsOneWidget,
      );
      expect(fixture.files.saves, hasLength(2));
      expect(fixture.files.shares, hasLength(2));
      for (final bytes in [...fixture.files.saves, ...fixture.files.shares]) {
        expect(bytes, orderedEquals(preview.bytes));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'missing selected background photo blocks export without a substitute',
    (tester) async {
      final design = _simpleDesign().copyWith(
        background: const StoryBackground(
          kind: StoryBackgroundKind.photo,
          photoId: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        ),
      );
      final fixture = await _mount(tester, design: design);
      await _until(
        tester,
        find.textContaining('This background photo could not be opened.'),
      );
      expect(
        find.textContaining('This background photo could not be opened.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('story-preview')));
      await tester.pumpAndSettle();
      expect(find.byType(StoryExportPreview), findsNothing);
      expect(
        find.text('Choose or reload your background photo before exporting.'),
        findsOneWidget,
      );
      expect(fixture.files.saves, isEmpty);
      expect(fixture.files.shares, isEmpty);
      expect(
        _displayedDesign(tester).background.photoId,
        design.background.photoId,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
