import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/story_design.dart';

class StoryEditorState {
  const StoryEditorState({
    required this.design,
    this.selectedId,
    this.canUndo = false,
    this.canRedo = false,
    this.dirty = false,
  });
  final StoryDesign design;
  final String? selectedId;
  final bool canUndo, canRedo, dirty;
  StoryLayer? get selectedLayer =>
      design.layers.where((layer) => layer.id == selectedId).firstOrNull;
}

final storyEditorProvider = NotifierProvider.autoDispose
    .family<StoryEditorNotifier, StoryEditorState, StoryDesign>(
      StoryEditorNotifier.new,
    );

/// A drag or slider scrub becomes one undo entry, not one per animation frame.
class StoryEditorNotifier extends Notifier<StoryEditorState> {
  StoryEditorNotifier(this.initial);
  final StoryDesign initial;
  final List<StoryDesign> _undo = [], _redo = [];
  StoryDesign? _gestureStart;
  late StoryDesign _saved;
  int _nextId = 0;
  bool get isInteracting => _gestureStart != null;

  @override
  StoryEditorState build() {
    _saved = initial;
    return StoryEditorState(design: initial);
  }

  void _emit(StoryDesign design, {String? selectedId}) {
    state = StoryEditorState(
      design: design,
      selectedId: selectedId ?? state.selectedId,
      canUndo: _undo.isNotEmpty,
      canRedo: _redo.isNotEmpty,
      dirty: design != _saved,
    );
  }

  void select(String? id) {
    state = StoryEditorState(
      design: state.design,
      selectedId: state.design.layers.any((layer) => layer.id == id)
          ? id
          : null,
      canUndo: state.canUndo,
      canRedo: state.canRedo,
      dirty: state.dirty,
    );
  }

  void updateDesign(StoryDesign design) {
    if (design == state.design) return;
    if (_gestureStart == null) {
      _undo.add(state.design);
      if (_undo.length > 60) _undo.removeAt(0);
      _redo.clear();
    }
    _emit(design);
    if (!design.layers.any((layer) => layer.id == state.selectedId)) {
      select(null);
    }
  }

  void updateLayer(StoryLayer layer) {
    if (!state.design.layers.any((existing) => existing.id == layer.id)) return;
    updateDesign(
      state.design.copyWith(
        layers: state.design.layers
            .map((existing) => existing.id == layer.id ? layer : existing)
            .toList(),
      ),
    );
  }

  void beginGesture() => _gestureStart ??= state.design;

  void endGesture() {
    final start = _gestureStart;
    _gestureStart = null;
    if (start != null && start != state.design) {
      _undo.add(start);
      if (_undo.length > 60) _undo.removeAt(0);
      _redo.clear();
      _emit(state.design);
    }
  }

  String _id() {
    String id;
    do {
      id = 'element_${DateTime.now().microsecondsSinceEpoch}_${_nextId++}';
    } while (state.design.layers.any((layer) => layer.id == id));
    return id;
  }

  void _add(StoryLayer layer) {
    if (state.design.layers.length >= StoryDesign.layerLimit) {
      throw StateError('A story can contain up to 40 elements.');
    }
    updateDesign(
      state.design.copyWith(layers: [...state.design.layers, layer]),
    );
    select(layer.id);
  }

  void addText([String text = 'Your caption']) => _add(
    StoryLayer(
      id: _id(),
      text: text.length <= 500 ? text : text.substring(0, 500),
    ),
  );
  void addStat(StoryStat stat) => _add(StoryLayer(id: _id(), stat: stat));

  void duplicate(String id) {
    final layer = state.design.layers
        .where((layer) => layer.id == id)
        .firstOrNull;
    if (layer == null) return;
    _add(layer.copyWith(id: _id(), x: layer.x + .035, y: layer.y + .035));
  }

  void delete(String id) => updateDesign(
    state.design.copyWith(
      layers: state.design.layers.where((layer) => layer.id != id).toList(),
    ),
  );

  void moveLayer(String id, int delta) {
    final layers = [...state.design.layers];
    final index = layers.indexWhere((layer) => layer.id == id);
    if (index < 0) return;
    final target = (index + delta).clamp(0, layers.length - 1);
    if (target == index) return;
    layers.insert(target, layers.removeAt(index));
    updateDesign(state.design.copyWith(layers: layers));
  }

  void undo() {
    endGesture();
    if (_undo.isEmpty) return;
    _redo.add(state.design);
    _emit(_undo.removeLast());
    if (state.selectedLayer == null) select(null);
  }

  void redo() {
    endGesture();
    if (_redo.isEmpty) return;
    _undo.add(state.design);
    _emit(_redo.removeLast());
    if (state.selectedLayer == null) select(null);
  }

  void markSaved([StoryDesign? savedDesign]) {
    _saved = savedDesign ?? state.design;
    _emit(state.design);
  }

  void reset([StoryDesign? design]) => updateDesign(design ?? initial);
}
