import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/measurement_units.dart';
import '../../../models/workout_model.dart';
import '../../../services/export_file_service.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../dashboard/widgets/bento_edge_glow.dart';
import '../models/story_design.dart';
import '../providers/story_editor_provider.dart';
import '../rendering/story_renderer.dart';
import '../services/story_media_service.dart';
import '../services/story_metrics.dart';
import '../services/story_storage_service.dart';
import '../services/story_templates.dart';
import '../widgets/story_controls.dart';
import '../widgets/story_editor_canvas.dart';

Future<void> showWorkoutStoryEditor(
  BuildContext context,
  WorkoutModel workout,
) => Navigator.of(context, rootNavigator: true).push<void>(
  MaterialPageRoute(builder: (_) => WorkoutStoryScreen(workout: workout)),
);

class WorkoutStoryScreen extends ConsumerStatefulWidget {
  const WorkoutStoryScreen({
    super.key,
    required this.workout,
    this.initialDesign,
  });
  final WorkoutModel workout;

  /// Also allows isolated visual checks without changing a user's workout.
  final StoryDesign? initialDesign;
  @override
  ConsumerState<WorkoutStoryScreen> createState() => _WorkoutStoryScreenState();
}

class _WorkoutStoryScreenState extends ConsumerState<WorkoutStoryScreen>
    with WidgetsBindingObserver {
  StoryDesign? _initial;
  ui.Image? _photo;
  String? _photoId, _message;
  bool _loading = true, _busy = false, _saving = false, _allowPop = false;
  bool _snap = true, _closing = false;
  bool _restoreFailed = false;
  Timer? _saveTimer;
  Future<void> _writes = Future.value();
  int _photoRequest = 0;
  int _pendingWrites = 0;

  StoryEditorNotifier get _editor =>
      ref.read(storyEditorProvider(_initial!).notifier);
  StoryEditorState get _state => ref.read(storyEditorProvider(_initial!));
  StoryStorageService get _storage => ref.read(storyStorageServiceProvider);
  bool get _canEdit =>
      !_loading && !_busy && !_closing && !_restoreFailed && _initial != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    try {
      await StoryRenderer.ensureFonts();
      final draft =
          widget.initialDesign ?? await _storage.loadDraft(widget.workout.id);
      String? recovered;
      String? recoveryMessage;
      try {
        recovered = await ref
            .read(storyMediaServiceProvider)
            .recoverLostPhoto(workoutId: widget.workout.id);
      } catch (_) {
        recoveryMessage =
            'Your design was restored, but the interrupted photo selection could not finish. Choose the photo again.';
      }
      var design = draft ?? StoryTemplates.all.first.design;
      if (recovered != null) {
        design = design.copyWith(
          background: design.background.copyWith(
            kind: StoryBackgroundKind.photo,
            photoId: recovered,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _initial = design;
        _loading = false;
        _restoreFailed = false;
        _message = recoveryMessage;
      });
      await _loadPhoto(design.background);
      if (recovered != null || draft == null) await _saveDraft();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _initial = null;
        _loading = false;
        _restoreFailed = true;
        _message =
            'Could not restore your design. Your saved draft is retained. Try opening it again before editing.';
      });
    }
  }

  Future<void> _loadPhoto(StoryBackground background) async {
    final id = background.kind == StoryBackgroundKind.photo
        ? background.photoId
        : null;
    final request = ++_photoRequest;
    // Even an already-loaded background must cancel a different pending decode
    // when Undo returns to it.
    if (id == _photoId && (id == null || _photo != null)) return;
    try {
      final decoded = id == null
          ? null
          : await ref.read(storyMediaServiceProvider).decode(id);
      if (!mounted || request != _photoRequest) {
        decoded?.dispose();
        return;
      }
      final old = _photo;
      setState(() {
        _photo = decoded;
        _photoId = id;
      });
      old?.dispose();
    } catch (_) {
      if (!mounted || request != _photoRequest) return;
      final old = _photo;
      setState(() {
        _photo = null;
        _photoId = id;
        _message =
            'This background photo could not be opened. Choose another photo or a solid background before exporting.';
      });
      old?.dispose();
    }
  }

  Future<bool> _saveDraft() async {
    _saveTimer?.cancel();
    if (_initial == null || _restoreFailed) return !_restoreFailed;
    final design = _state.design;
    final storage = _storage;
    _pendingWrites++;
    if (mounted) setState(() => _saving = true);
    var succeeded = false;
    final next = _writes.catchError((Object _) {}).then((_) async {
      await storage.saveDraft(widget.workout.id, design);
      succeeded = true;
      if (mounted) _editor.markSaved(design);
    });
    _writes = next;
    try {
      await next;
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Your design could not be saved. Keep editing, then retry saving before leaving.',
        );
      }
    } finally {
      _pendingWrites--;
      if (mounted) setState(() => _saving = _pendingWrites > 0);
    }
    return succeeded;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (_initial != null && _state.dirty) unawaited(_saveDraft());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    _photoRequest++;
    _photo?.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_busy || _closing) return;
    setState(() => _closing = true);
    FocusManager.instance.primaryFocus?.unfocus();
    if (_initial != null) _editor.endGesture();
    // Queue the final snapshot after every pending write, including an undo
    // that returned to the last saved design while a newer write was pending.
    final saved = _initial == null || await _saveDraft();
    if (!mounted) return;
    if (!saved) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave without saving?'),
          content: const Text(
            'Your latest edits could not be saved. The last saved draft will remain available.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Discard latest edits'),
            ),
          ],
        ),
      );
      if (discard != true) {
        setState(() => _closing = false);
        return;
      }
    }
    if (!mounted) return;
    final storage = _storage;
    setState(() => _allowPop = true);
    Navigator.of(context).pop();
    unawaited(storage.pruneUnusedPhotos().catchError((Object _) {}));
  }

  void _changeBackground(StoryBackground background) {
    _editor.updateDesign(_state.design.copyWith(background: background));
    unawaited(_loadPhoto(background));
  }

  Future<void> _importPhoto(bool gallery) async {
    if (!_canEdit) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      _editor.endGesture();
      if (!await _saveDraft()) return;
      final media = ref.read(storyMediaServiceProvider);
      final id = gallery
          ? await media.importGallery(workoutId: widget.workout.id)
          : await media.importFile();
      if (!mounted || id == null) return;
      _changeBackground(
        _state.design.background.copyWith(
          kind: StoryBackgroundKind.photo,
          photoId: id,
          focalX: .5,
          focalY: .5,
          zoom: 1,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Could not import that photo. Choose a JPEG, PNG or another supported image and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _panel(
    String title,
    Widget Function(BuildContext, StoryEditorState) builder,
  ) async {
    if (!_canEdit) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      builder: (context) => AnimatedPadding(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .82,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(title, style: AppTypography.headlineLarge),
                      ),
                      IconButton(
                        tooltip: 'Close controls',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    child: Consumer(
                      builder: (context, ref, child) => builder(
                        context,
                        ref.watch(storyEditorProvider(_initial!)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted) _editor.endGesture();
  }

  void _style() {
    if (_state.selectedLayer == null) {
      _layers();
      return;
    }
    unawaited(
      _panel('Edit element', (context, state) {
        final layer = state.selectedLayer;
        if (layer == null) {
          return const Text('Select an element on your story.');
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StoryStyleControls(
              layer: layer,
              onChanged: _editor.updateLayer,
              onChangeStart: _editor.beginGesture,
              onChangeEnd: _editor.endGesture,
            ),
            if (layer.stat == StoryStat.exerciseList ||
                layer.stat == StoryStat.exerciseSummary) ...[
              const SizedBox(height: 16),
              const Text(
                'Included exercises',
                style: AppTypography.headlineSmall,
              ),
              ...StoryMetrics.fromWorkout(widget.workout).exercises.map(
                (exercise) => CheckboxListTile(
                  title: Text(exercise.exerciseName),
                  value:
                      layer.exerciseIds.isEmpty ||
                      layer.exerciseIds.contains(exercise.exerciseId),
                  onChanged: (include) {
                    final all = StoryMetrics.fromWorkout(
                      widget.workout,
                    ).exercises.map((e) => e.exerciseId).toSet();
                    final ids = layer.exerciseIds.isEmpty
                        ? all
                        : layer.exerciseIds.toSet();
                    include == true
                        ? ids.add(exercise.exerciseId)
                        : ids.remove(exercise.exerciseId);
                    // A nonmatching sentinel preserves an intentional empty selection.
                    _editor.updateLayer(
                      layer.copyWith(
                        exerciseIds: ids.isEmpty ? ['none'] : ids.toList(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        );
      }),
    );
  }

  void _background() => unawaited(
    _panel(
      'Background',
      (context, state) => StoryBackgroundControls(
        background: state.design.background,
        onChanged: _changeBackground,
        onImportGallery: () => _importPhoto(true),
        onImportFile: () => _importPhoto(false),
        onChangeStart: _editor.beginGesture,
        onChangeEnd: _editor.endGesture,
      ),
    ),
  );

  void _stats() => unawaited(
    _panel(
      'Add workout stats',
      (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Choose what appears in your story. Values come from this saved workout.',
            style: AppTypography.bodyMedium,
          ),
          const SizedBox(height: 12),
          for (final stat in StoryStat.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(stat.label),
              trailing: const Icon(
                Icons.add_circle_outline,
                color: AppColors.primary,
              ),
              onTap: () {
                try {
                  _editor.addStat(stat);
                  Navigator.pop(context);
                  _style();
                } catch (_) {
                  setState(
                    () => _message =
                        'Your story has reached 40 elements. Remove one before adding another.',
                  );
                }
              },
            ),
        ],
      ),
    ),
  );

  void _addText() {
    try {
      _editor.addText();
      _style();
    } catch (_) {
      setState(
        () => _message =
            'Your story has reached 40 elements. Remove one before adding another.',
      );
    }
  }

  void _layers() => unawaited(
    _panel(
      'Elements',
      (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Elements at the top of this list appear in front.',
            style: AppTypography.bodyMedium,
          ),
          const SizedBox(height: 8),
          for (final layer in state.design.layers.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              selected: state.selectedId == layer.id,
              title: Text(
                layer.stat?.label ??
                    (layer.text.isEmpty ? 'Empty text' : layer.text),
                maxLines: 3,
              ),
              leading: Icon(
                layer.stat == null ? Icons.text_fields : Icons.bar_chart,
                color: AppColors.primary,
              ),
              onTap: () {
                _editor.select(layer.id);
                Navigator.pop(context);
                _style();
              },
              trailing: IconButton(
                tooltip: layer.visible ? 'Hide element' : 'Show element',
                icon: Icon(
                  layer.visible
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => _editor.updateLayer(
                  layer.copyWith(visible: !layer.visible),
                ),
              ),
            ),
          if (state.design.layers.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Add text or workout stats to start your story.'),
            ),
        ],
      ),
    ),
  );

  Future<void> _templates() async {
    if (_busy) return;
    List<SavedStoryTemplate> saved;
    try {
      saved = await _storage.listTemplates();
    } catch (_) {
      saved = [];
      if (mounted) {
        setState(
          () =>
              _message = 'Your saved templates could not be opened. Try again.',
        );
      }
    }
    if (!mounted) return;
    await _panel(
      'Templates',
      (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Every template is fully editable. Applying one replaces the current layout; Undo restores it.',
            style: AppTypography.bodyMedium,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, box) => Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final template in StoryTemplates.all)
                  SizedBox(
                    width: (box.maxWidth - 12) / 2,
                    child: GlassCard(
                      blur: true,
                      padding: const EdgeInsets.all(12),
                      onTap: () {
                        _editor.updateDesign(
                          StoryTemplates.create(
                            template.id,
                            format: state.design.format,
                          ),
                        );
                        _editor.select(null);
                        unawaited(_loadPhoto(_state.design.background));
                        Navigator.pop(context);
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 1,
                            child: ClipRect(
                              child: CustomPaint(
                                painter: StoryCanvasPainter(
                                  StoryRenderer(
                                    StoryTemplates.create(
                                      template.id,
                                      format: StoryFormat.square,
                                    ),
                                    StoryMetrics.fromWorkout(
                                      widget.workout,
                                      units: ref.read(measurementUnitsProvider),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            template.name,
                            style: AppTypography.headlineSmall,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (saved.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Your templates', style: AppTypography.headlineSmall),
            ),
            for (final template in saved)
              ListTile(
                title: Text(template.name),
                trailing: IconButton(
                  tooltip: 'Delete ${template.name}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _deleteTemplate(context, template),
                ),
                onTap: () {
                  _editor.updateDesign(template.design);
                  _editor.select(null);
                  unawaited(_loadPhoto(_state.design.background));
                  Navigator.pop(context);
                },
                onLongPress: () => _deleteTemplate(context, template),
              ),
          ],
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              unawaited(_saveTemplate());
            },
            icon: const Icon(Icons.bookmark_add_outlined),
            label: const Text('Save current layout as template'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteTemplate(
    BuildContext panelContext,
    SavedStoryTemplate template,
  ) async {
    final remove = await showDialog<bool>(
      context: panelContext,
      builder: (context) => AlertDialog(
        title: const Text('Delete template?'),
        content: Text(template.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (remove != true || !mounted) return;
    try {
      await _storage.deleteTemplate(template.id);
      if (panelContext.mounted) Navigator.pop(panelContext);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Could not delete that template. Try again.');
      }
    }
  }

  Future<void> _saveTemplate() async {
    if (!_canEdit) return;
    final name = TextEditingController();
    final design = _state.design;
    var saving = false;
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, updateDialog) {
          Future<void> save() async {
            if (saving) return;
            if (name.text.trim().isEmpty) {
              updateDialog(() => error = 'Enter a template name.');
              return;
            }
            updateDialog(() {
              saving = true;
              error = null;
            });
            try {
              await _storage.saveTemplate(name.text.trim(), design);
              if (context.mounted) Navigator.pop(context, true);
            } catch (_) {
              if (context.mounted) {
                updateDialog(() {
                  saving = false;
                  error = 'Could not save this template. Try again.';
                });
              }
            }
          }

          return PopScope(
            canPop: !saving,
            child: AlertDialog(
              title: const Text('Save your template'),
              content: TextField(
                controller: name,
                autofocus: true,
                enabled: !saving,
                maxLength: 60,
                decoration: InputDecoration(
                  labelText: 'Template name',
                  errorText: error,
                  errorMaxLines: 3,
                ),
                onSubmitted: (_) => unawaited(save()),
              ),
              actions: [
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: saving ? null : () => unawaited(save()),
                  child: Text(saving ? 'Saving…' : 'Save template'),
                ),
              ],
            ),
          );
        },
      ),
    );
    // Wait for the closing route to release its text field.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    name.dispose();
    if (mounted && saved == true) {
      setState(() => _message = 'Template saved. Find it under Templates.');
    }
  }

  Future<void> _preview() async {
    if (!_canEdit) return;
    _editor.endGesture();
    final design = _state.design;
    final metrics = StoryMetrics.fromWorkout(
      widget.workout,
      units: ref.read(measurementUnitsProvider),
    );
    final renderer = StoryRenderer(design, metrics, photo: _photo);
    if (design.background.kind == StoryBackgroundKind.photo &&
        (_photo == null || _photoId != design.background.photoId)) {
      setState(
        () => _message =
            'Choose or reload your background photo before exporting.',
      );
      return;
    }
    if (renderer.hasOverflow) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Some content is outside the canvas'),
          content: const Text(
            'Move or resize those elements to include them. Continue only if the cropping is intentional.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Preview cropped story'),
            ),
          ],
        ),
      );
      if (!mounted || proceed != true) return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final bytes = await renderer.png();
      if (!mounted) return;
      setState(() => _busy = false);
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(
          builder: (_) => StoryExportPreview(bytes: bytes, design: design),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Could not create your image. Your design is retained; try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tool(
    IconData icon,
    String label,
    VoidCallback action, {
    bool expand = true,
  }) {
    final button = InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _canEdit ? action : null,
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: 12,
          horizontal: expand ? 2 : 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.primary, size: 23),
            const SizedBox(height: 6),
            Text(
              label,
              style: AppTypography.labelSmall,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
            ),
          ],
        ),
      ),
    );
    return expand ? Expanded(child: button) : button;
  }

  Widget _header() => LayoutBuilder(
    builder: (context, box) {
      final stacked =
          box.maxWidth < 360 || MediaQuery.textScalerOf(context).scale(20) > 26;
      final close = IconButton(
        tooltip: 'Close story editor',
        onPressed: _busy ? null : _close,
        icon: const Icon(Icons.close),
      );
      final title = Text('Create story', style: AppTypography.headlineLarge);
      final preview = FilledButton.icon(
        key: const ValueKey('story-preview'),
        onPressed: _canEdit ? _preview : null,
        icon: _busy
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.onPrimary,
                ),
              )
            : const Icon(Icons.arrow_forward, size: 18),
        label: const Text('Preview'),
      );
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                close,
                Expanded(child: title),
              ],
            ),
            const SizedBox(height: 6),
            Align(alignment: Alignment.centerRight, child: preview),
          ],
        );
      }
      return Row(
        children: [
          close,
          Expanded(child: title),
          const SizedBox(width: 8),
          preview,
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final state = _initial == null
        ? null
        : ref.watch(storyEditorProvider(_initial!));
    if (_initial != null) {
      ref.listen(storyEditorProvider(_initial!), (previous, next) {
        if (previous?.design != next.design) {
          _saveTimer?.cancel();
          _saveTimer = Timer(
            const Duration(milliseconds: 600),
            () => unawaited(_saveDraft()),
          );
          if (previous?.design.background.photoId !=
                  next.design.background.photoId ||
              previous?.design.background.kind != next.design.background.kind) {
            unawaited(_loadPhoto(next.design.background));
          }
        }
      });
    }
    final metrics = StoryMetrics.fromWorkout(
      widget.workout,
      units: ref.watch(measurementUnitsProvider),
    );
    final selected = state?.selectedLayer;
    final renderer = state == null
        ? null
        : StoryRenderer(state.design, metrics, photo: _photo);
    return PopScope(
      canPop: _allowPop && !_busy,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_close());
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: ExcludeFocus(
            excluding: _closing || _busy,
            child: AbsorbPointer(
              absorbing: _closing || _busy,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                    child: _header(),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _loading
                                ? 'Opening your design…'
                                : _restoreFailed
                                ? 'Draft could not be restored'
                                : _saving
                                ? 'Saving draft…'
                                : state?.dirty == true
                                ? 'Draft has unsaved edits'
                                : 'Draft saved on this device',
                            style: AppTypography.labelSmall,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Undo',
                          onPressed: _busy || state?.canUndo != true
                              ? null
                              : _editor.undo,
                          icon: const Icon(Icons.undo, size: 21),
                        ),
                        IconButton(
                          tooltip: 'Redo',
                          onPressed: _busy || state?.canRedo != true
                              ? null
                              : _editor.redo,
                          icon: const Icon(Icons.redo, size: 21),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Story options',
                          enabled: _canEdit,
                          onSelected: (value) {
                            if (value == 'save') unawaited(_saveDraft());
                            if (value == 'template') unawaited(_saveTemplate());
                            if (value == 'snap') setState(() => _snap = !_snap);
                            if (value == 'reset') {
                              _editor.reset(StoryTemplates.all.first.design);
                              _editor.select(null);
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'save',
                              child: Text('Save draft now'),
                            ),
                            const PopupMenuItem(
                              value: 'template',
                              child: Text('Save as template'),
                            ),
                            PopupMenuItem(
                              value: 'snap',
                              child: Text(
                                _snap
                                    ? 'Turn alignment guides off'
                                    : 'Turn alignment guides on',
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'reset',
                              child: Text('Reset layout'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (state != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final format in StoryFormat.values)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(format.label),
                                  selected: state.design.format == format,
                                  onSelected: _busy
                                      ? null
                                      : (_) => _editor.updateDesign(
                                          state.design.copyWith(format: format),
                                        ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (_message != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                _message!,
                                style: AppTypography.bodySmall,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Dismiss message',
                            onPressed: () => setState(() => _message = null),
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: _restoreFailed
                        ? Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.restore_page_outlined,
                                    size: 40,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'Your saved design is still on this device.',
                                    style: AppTypography.headlineSmall,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Retry opening it, or explicitly replace this draft with a new design.',
                                    style: AppTypography.bodyMedium,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 20),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 12,
                                    alignment: WrapAlignment.center,
                                    children: [
                                      FilledButton(
                                        onPressed: () {
                                          setState(() {
                                            _loading = true;
                                            _restoreFailed = false;
                                            _message = null;
                                          });
                                          unawaited(_load());
                                        },
                                        child: const Text('Try again'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () async {
                                          final replace = await showDialog<bool>(
                                            context: context,
                                            builder: (context) => AlertDialog(
                                              title: const Text(
                                                'Replace saved draft?',
                                              ),
                                              content: const Text(
                                                'This removes the unreadable story draft for this workout. Your workout history is preserved.',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        context,
                                                        false,
                                                      ),
                                                  child: const Text('Cancel'),
                                                ),
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        context,
                                                        true,
                                                      ),
                                                  child: const Text(
                                                    'Start new design',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (!mounted || replace != true) {
                                            return;
                                          }
                                          try {
                                            await _storage.deleteDraft(
                                              widget.workout.id,
                                            );
                                            if (!mounted) return;
                                            setState(() {
                                              _loading = true;
                                              _restoreFailed = false;
                                              _message = null;
                                            });
                                            await _load();
                                          } catch (_) {
                                            if (mounted) {
                                              setState(
                                                () => _message =
                                                    'Could not replace this draft. Try again.',
                                              );
                                            }
                                          }
                                        },
                                        child: const Text('Start new design'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )
                        : _loading
                        ? const Center(child: CircularProgressIndicator())
                        : LayoutBuilder(
                            builder: (context, box) {
                              final wide = box.maxWidth >= 900;
                              final areaWidth = wide
                                  ? box.maxWidth - 370
                                  : box.maxWidth;
                              final compact = box.maxHeight < 320;
                              const hints = [
                                'Some content is outside the canvas',
                                'Tap an element to edit · Pinch to resize and rotate',
                                'Drag to move · Use the handles to resize and rotate',
                              ];
                              final hintWidth = math.max(0.0, areaWidth - 40);
                              var measuredHintHeight = 0.0;
                              for (final hint in hints) {
                                final text = TextPainter(
                                  text: TextSpan(
                                    text: hint,
                                    style: AppTypography.labelSmall,
                                  ),
                                  textDirection: Directionality.of(context),
                                  textScaler: MediaQuery.textScalerOf(context),
                                  textAlign: TextAlign.center,
                                  locale: Localizations.maybeLocaleOf(context),
                                )..layout(maxWidth: hintWidth);
                                measuredHintHeight = math.max(
                                  measuredHintHeight,
                                  text.height,
                                );
                                text.dispose();
                              }
                              // Reserve every hint state so selection and
                              // overflow cannot resize the canvas mid-gesture.
                              final contentHeight = math.max(
                                0.0,
                                box.maxHeight - (compact ? 16 : 46),
                              );
                              final hintHeight = math.min(
                                compact ? 24.0 : measuredHintHeight,
                                contentHeight * (compact ? .2 : .4),
                              );
                              final hintGap = math.min(
                                compact ? 4.0 : 16.0,
                                contentHeight * .05,
                              );
                              final width = math.min(
                                414.0,
                                math.min(
                                  hintWidth,
                                  math.max(
                                    0.0,
                                    (contentHeight - hintHeight - hintGap) *
                                        state!.design.format.aspectRatio,
                                  ),
                                ),
                              );
                              // Canvas gestures never compete with a parent
                              // scroll recognizer. Only the sibling hint scrolls
                              // when the available height is unusually short.
                              final canvas = Center(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    20,
                                    compact ? 8 : 22,
                                    20,
                                    compact ? 8 : 24,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: width,
                                        height:
                                            width /
                                            state.design.format.aspectRatio,
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: AppColors.subtleBorder,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppColors.pureBlack
                                                  .withValues(alpha: .32),
                                              blurRadius: 18,
                                              offset: const Offset(0, 5),
                                            ),
                                          ],
                                        ),
                                        child: StoryEditorCanvas(
                                          design: state.design,
                                          metrics: metrics,
                                          photo: _photo,
                                          selectedId: state.selectedId,
                                          snap: _snap,
                                          onSelect: _editor.select,
                                          onUpdate: _editor.updateLayer,
                                          onBegin: _editor.beginGesture,
                                          onEnd: _editor.endGesture,
                                          onEdit: _style,
                                          onDelete: () {
                                            if (_state.selectedId != null) {
                                              _editor.delete(
                                                _state.selectedId!,
                                              );
                                            }
                                          },
                                          onUndo: _editor.undo,
                                          onRedo: _editor.redo,
                                        ),
                                      ),
                                      SizedBox(height: hintGap),
                                      SizedBox(
                                        width: hintWidth,
                                        height: hintHeight,
                                        child: compact
                                            ? Tooltip(
                                                message: renderer!.hasOverflow
                                                    ? hints[0]
                                                    : selected == null
                                                    ? hints[1]
                                                    : hints[2],
                                                child: Icon(
                                                  renderer.hasOverflow
                                                      ? Icons
                                                            .warning_amber_outlined
                                                      : Icons.info_outline,
                                                  size: 20,
                                                  color: renderer.hasOverflow
                                                      ? AppColors.warning
                                                      : AppColors.textMuted,
                                                ),
                                              )
                                            : SingleChildScrollView(
                                                child: Text(
                                                  renderer!.hasOverflow
                                                      ? hints[0]
                                                      : selected == null
                                                      ? hints[1]
                                                      : hints[2],
                                                  style: AppTypography
                                                      .labelSmall
                                                      .copyWith(
                                                        color:
                                                            renderer.hasOverflow
                                                            ? AppColors.warning
                                                            : AppColors
                                                                  .textMuted,
                                                      ),
                                                  textAlign: TextAlign.center,
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                              if (!wide) return canvas;
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: canvas),
                                  SizedBox(
                                    width: 350,
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        20,
                                        24,
                                        20,
                                      ),
                                      child: selected == null
                                          ? GlassCard(
                                              blur: true,
                                              child: const Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'Make it yours',
                                                    style: AppTypography
                                                        .headlineLarge,
                                                  ),
                                                  SizedBox(height: 12),
                                                  Text(
                                                    'Choose a template or your own photo. Add stats and text, then select an element to adjust every detail.',
                                                    style: AppTypography
                                                        .bodyMedium,
                                                  ),
                                                ],
                                              ),
                                            )
                                          : StoryStyleControls(
                                              layer: selected,
                                              onChanged: _editor.updateLayer,
                                              onChangeStart:
                                                  _editor.beginGesture,
                                              onChangeEnd: _editor.endGesture,
                                            ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                  ),
                  // Keep the canvas size stable when selection changes, so it
                  // does not shrink under the user's finger during a drag.
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        TextButton.icon(
                          onPressed: _busy || selected == null ? null : _style,
                          icon: const Icon(Icons.tune, size: 18),
                          label: const Text('Edit'),
                        ),
                        TextButton.icon(
                          onPressed: _busy || selected == null
                              ? null
                              : () {
                                  try {
                                    _editor.duplicate(selected.id);
                                  } catch (_) {
                                    setState(
                                      () => _message =
                                          'Remove an element before adding another.',
                                    );
                                  }
                                },
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Duplicate'),
                        ),
                        IconButton(
                          tooltip: 'Bring forward',
                          onPressed: _busy || selected == null
                              ? null
                              : () => _editor.moveLayer(selected.id, 1),
                          icon: const Icon(Icons.flip_to_front, size: 21),
                        ),
                        IconButton(
                          tooltip: 'Send backward',
                          onPressed: _busy || selected == null
                              ? null
                              : () => _editor.moveLayer(selected.id, -1),
                          icon: const Icon(Icons.flip_to_back, size: 21),
                        ),
                        IconButton(
                          tooltip: 'Delete element',
                          onPressed: _busy || selected == null
                              ? null
                              : () => _editor.delete(selected.id),
                          icon: const Icon(Icons.delete_outline, size: 21),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    child: GlassCard(
                      blur: true,
                      borderRadius: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      surfacePainter: MediaQuery.highContrastOf(context)
                          ? null
                          : const BentoEdgeGlowPainter(
                              placement: BentoGlowPlacement.bottomCenter,
                              color: AppColors.primary,
                              preserveColor: true,
                              maxGlowHeight: 96,
                              intensity: .12,
                              radius: 22,
                            ),
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final scroll =
                              box.maxWidth < 330 ||
                              MediaQuery.textScalerOf(context).scale(11) > 14;
                          final actions =
                              <
                                ({
                                  IconData icon,
                                  String label,
                                  VoidCallback action,
                                })
                              >[
                                (
                                  icon: Icons.dashboard_customize_outlined,
                                  label: 'Templates',
                                  action: () => unawaited(_templates()),
                                ),
                                (
                                  icon: Icons.add_chart,
                                  label: 'Stats',
                                  action: _stats,
                                ),
                                (
                                  icon: Icons.text_fields,
                                  label: 'Text',
                                  action: _addText,
                                ),
                                (
                                  icon: Icons.wallpaper,
                                  label: 'Background',
                                  action: _background,
                                ),
                                (
                                  icon: Icons.layers_outlined,
                                  label: 'Elements',
                                  action: _layers,
                                ),
                              ];
                          final row = Row(
                            mainAxisSize: scroll
                                ? MainAxisSize.min
                                : MainAxisSize.max,
                            children: [
                              for (final tool in actions)
                                _tool(
                                  tool.icon,
                                  tool.label,
                                  tool.action,
                                  expand: !scroll,
                                ),
                            ],
                          );
                          return scroll
                              ? SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: row,
                                )
                              : row;
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StoryExportPreview extends ConsumerStatefulWidget {
  const StoryExportPreview({
    super.key,
    required this.bytes,
    required this.design,
  });
  final Uint8List bytes;
  final StoryDesign design;
  @override
  ConsumerState<StoryExportPreview> createState() => _StoryExportPreviewState();
}

class _StoryExportPreviewState extends ConsumerState<StoryExportPreview> {
  bool _busy = false;
  String? _message;
  Future<void> _export(bool share) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final files = ref.read(exportFileServiceProvider);
      final message = share
          ? await files.share(
                  'AEON-workout-story.png',
                  'image/png',
                  widget.bytes,
                )
                ? 'Share sheet opened. Choose an app to finish sharing.'
                : 'Sharing cancelled. Your story is ready to retry.'
          : await files.save(
                  'AEON-workout-story.png',
                  'image/png',
                  widget.bytes,
                ) !=
                null
          ? 'Image saved.'
          : 'Save cancelled. Your story is ready to retry.';
      if (mounted) setState(() => _message = message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Could not ${share ? 'share' : 'save'} your image. Your story is retained; try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Story preview')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Image.memory(widget.bytes, fit: BoxFit.contain),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '1080 × ${widget.design.format.pixelHeight} PNG · Your selected stats and background will be included.',
                style: AppTypography.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(_message!, style: AppTypography.bodyMedium),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('story-save-image'),
                    onPressed: _busy ? null : () => _export(false),
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Save image'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('story-share-image'),
                    onPressed: _busy ? null : () => _export(true),
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onPrimary,
                            ),
                          )
                        : const Icon(Icons.ios_share),
                    label: const Text('Share image'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
