import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../models/story_design.dart';
import '../rendering/story_renderer.dart';
import '../services/story_metrics.dart';

/// The artwork and selection chrome share one coordinate system.
class StoryEditorCanvas extends StatefulWidget {
  const StoryEditorCanvas({
    super.key,
    required this.design,
    required this.metrics,
    required this.selectedId,
    required this.onSelect,
    required this.onUpdate,
    required this.onBegin,
    required this.onEnd,
    required this.onEdit,
    required this.onDelete,
    required this.onUndo,
    required this.onRedo,
    this.photo,
    this.snap = true,
  });
  final StoryDesign design;
  final StoryMetrics metrics;
  final String? selectedId;
  final ui.Image? photo;
  final bool snap;
  final ValueChanged<String?> onSelect;
  final ValueChanged<StoryLayer> onUpdate;
  final VoidCallback onBegin, onEnd, onEdit, onDelete, onUndo, onRedo;

  @override
  State<StoryEditorCanvas> createState() => _StoryEditorCanvasState();
}

class _StoryEditorCanvasState extends State<StoryEditorCanvas> {
  final _focus = FocusNode(debugLabel: 'Story canvas');
  final _canvasKey = GlobalKey();
  StoryLayer? _startLayer;
  StoryLayer? _downLayer;
  final Set<int> _pointers = {};
  Offset _downFocal = Offset.zero;
  Offset _startFocal = Offset.zero;
  double _startDistance = 1;
  double _startAngle = 0;
  bool _usingHandle = false;
  Size _size = Size.zero;

  StoryLayer? get _selected => widget.design.layers
      .where((layer) => layer.id == widget.selectedId)
      .firstOrNull;
  StoryRenderer get _renderer =>
      StoryRenderer(widget.design, widget.metrics, photo: widget.photo);
  double get _scale => _size.width / widget.design.canvasSize.width;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  double _snap(double value) {
    if (!widget.snap) return value;
    for (final guide in [.1, .25, .5, .75, .9]) {
      if ((value - guide).abs() < .018) return guide;
    }
    return value;
  }

  Offset _local(Offset global) =>
      (_canvasKey.currentContext!.findRenderObject() as RenderBox)
          .globalToLocal(global);

  void _start(ScaleStartDetails details) {
    if (_usingHandle) return;
    _focus.requestFocus();
    // ScaleStart is reported after touch slop. A quick drag can already be
    // outside a small label, so retain the element under the first pointer.
    final hit = _downLayer;
    widget.onSelect(hit?.id);
    _startLayer = hit;
    _startFocal = _pointers.length > 1 ? details.localFocalPoint : _downFocal;
    if (hit != null) widget.onBegin();
  }

  void _update(ScaleUpdateDetails details) {
    final layer = _startLayer;
    if (layer == null || _size.isEmpty) return;
    final delta = details.localFocalPoint - _startFocal;
    widget.onUpdate(
      layer.copyWith(
        x: _snap(layer.x + delta.dx / _size.width),
        y: _snap(layer.y + delta.dy / _size.height),
        width: layer.width * details.scale,
        fontSize: layer.fontSize * details.scale,
        rotation: layer.rotation + details.rotation,
      ),
    );
  }

  void _handleStart(DragStartDetails details, bool rotate) {
    final layer = _selected;
    if (layer == null) return;
    _startLayer = layer;
    final center = Offset(layer.x * _size.width, layer.y * _size.height);
    final vector = _local(details.globalPosition) - center;
    _startDistance = math.max(1, vector.distance);
    _startAngle = math.atan2(vector.dy, vector.dx);
    widget.onBegin();
  }

  void _handleUpdate(DragUpdateDetails details, bool rotate) {
    final layer = _startLayer;
    if (layer == null) return;
    final center = Offset(layer.x * _size.width, layer.y * _size.height);
    final vector = _local(details.globalPosition) - center;
    final ratio = vector.distance / _startDistance;
    widget.onUpdate(
      rotate
          ? layer.copyWith(
              rotation:
                  layer.rotation +
                  math.atan2(vector.dy, vector.dx) -
                  _startAngle,
            )
          : layer.copyWith(
              fontSize: layer.fontSize * ratio,
              width: layer.width * ratio,
            ),
    );
  }

  void _end() {
    _usingHandle = false;
    _startLayer = null;
    widget.onEnd();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final control =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (control && event.logicalKey == LogicalKeyboardKey.keyZ) {
      HardwareKeyboard.instance.isShiftPressed
          ? widget.onRedo()
          : widget.onUndo();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onSelect(null);
      return KeyEventResult.handled;
    }
    final layer = _selected;
    if (layer == null) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.delete ||
        event.logicalKey == LogicalKeyboardKey.backspace) {
      widget.onDelete();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter) {
      widget.onEdit();
      return KeyEventResult.handled;
    }
    final step = HardwareKeyboard.instance.isShiftPressed ? .025 : .005;
    final offset = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => Offset(-step, 0),
      LogicalKeyboardKey.arrowRight => Offset(step, 0),
      LogicalKeyboardKey.arrowUp => Offset(0, -step),
      LogicalKeyboardKey.arrowDown => Offset(0, step),
      _ => null,
    };
    if (offset == null) return KeyEventResult.ignored;
    widget.onUpdate(
      layer.copyWith(x: layer.x + offset.dx, y: layer.y + offset.dy),
    );
    return KeyEventResult.handled;
  }

  Offset _rotated(Offset point, StoryLayer layer) {
    final center = Offset(layer.x * _size.width, layer.y * _size.height);
    final delta = point - center;
    return center +
        Offset(
          delta.dx * math.cos(layer.rotation) -
              delta.dy * math.sin(layer.rotation),
          delta.dx * math.sin(layer.rotation) +
              delta.dy * math.cos(layer.rotation),
        );
  }

  Widget _handle(Offset position, bool rotate) {
    // Keep the entire touch target reachable when a layer approaches an edge.
    final insetX = math.min(22.0, _size.width / 2);
    final insetY = math.min(22.0, _size.height / 2);
    final center = Offset(
      position.dx.clamp(insetX, _size.width - insetX),
      position.dy.clamp(insetY, _size.height - insetY),
    );
    return Positioned(
      left: center.dx - 22,
      top: center.dy - 22,
      child: Semantics(
        button: true,
        label: rotate ? 'Rotate selected element' : 'Resize selected element',
        onTap: widget.onEdit,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onPanDown: (_) {
            // The rotate handle sits outside the text bounds. Preserve selection
            // before the ancestor's tap recognizer can treat it as empty canvas.
            _usingHandle = true;
            _focus.requestFocus();
          },
          onPanStart: (details) => _handleStart(details, rotate),
          onPanUpdate: (details) => _handleUpdate(details, rotate),
          onPanEnd: (_) => _end(),
          onPanCancel: _end,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Container(
                width: 25,
                height: 25,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.background, width: 2),
                ),
                child: Icon(
                  rotate ? Icons.rotate_right : Icons.open_in_full,
                  size: 15,
                  color: AppColors.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _size = Size(box.maxWidth, box.maxHeight);
      final renderer = _renderer;
      final selected = _selected;
      final bounds = selected == null ? null : renderer.boundsFor(selected);
      final scaledBounds = bounds == null
          ? null
          : Rect.fromLTRB(
              bounds.left * _scale,
              bounds.top * _scale,
              bounds.right * _scale,
              bounds.bottom * _scale,
            );
      return Focus(
        focusNode: _focus,
        onKeyEvent: _key,
        child: Listener(
          onPointerDown: (event) {
            if (_pointers.isEmpty) {
              _downFocal = _local(event.position);
              _downLayer = renderer.hitTest(_downFocal / _scale);
            }
            _pointers.add(event.pointer);
          },
          onPointerUp: (event) => _pointers.remove(event.pointer),
          onPointerCancel: (event) => _pointers.remove(event.pointer),
          child: GestureDetector(
            key: const ValueKey('story-canvas'),
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) {
              if (_usingHandle) return;
              _focus.requestFocus();
              widget.onSelect(
                renderer.hitTest(details.localPosition / _scale)?.id,
              );
            },
            onDoubleTap: widget.onEdit,
            onScaleStart: _start,
            onScaleUpdate: _update,
            onScaleEnd: (_) => _end(),
            child: Stack(
              key: _canvasKey,
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: ClipRect(
                      child: CustomPaint(
                        painter: StoryBackgroundPainter(renderer),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: RepaintBoundary(
                    child: ClipRect(
                      child: CustomPaint(painter: StoryLayersPainter(renderer)),
                    ),
                  ),
                ),
                for (final layer in widget.design.layers.where(
                  (layer) => layer.visible,
                ))
                  Positioned.fromRect(
                    rect: Rect.fromLTRB(
                      renderer.boundsFor(layer).left * _scale,
                      renderer.boundsFor(layer).top * _scale,
                      renderer.boundsFor(layer).right * _scale,
                      renderer.boundsFor(layer).bottom * _scale,
                    ).intersect(Offset.zero & _size),
                    child: Semantics(
                      button: true,
                      selected: layer.id == widget.selectedId,
                      label: renderer.metrics.textFor(layer),
                      onTap: () => widget.onSelect(layer.id),
                      child: const IgnorePointer(child: SizedBox.expand()),
                    ),
                  ),
                if (selected != null && scaledBounds != null) ...[
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _SelectionPainter(
                          selected,
                          scaledBounds,
                          widget.snap,
                        ),
                      ),
                    ),
                  ),
                  _handle(_rotated(scaledBounds.bottomRight, selected), false),
                  _handle(
                    _rotated(
                      scaledBounds.topCenter - const Offset(0, 24),
                      selected,
                    ),
                    true,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _SelectionPainter extends CustomPainter {
  const _SelectionPainter(this.layer, this.bounds, this.snap);
  final StoryLayer layer;
  final Rect bounds;
  final bool snap;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    if (snap && (layer.x - .5).abs() < .005) {
      canvas.drawLine(
        Offset(size.width / 2, 0),
        Offset(size.width / 2, size.height),
        Paint()..color = AppColors.primary.withValues(alpha: .35),
      );
    }
    if (snap && (layer.y - .5).abs() < .005) {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        Paint()..color = AppColors.primary.withValues(alpha: .35),
      );
    }
    final center = Offset(layer.x * size.width, layer.y * size.height);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(layer.rotation);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bounds.shift(-center).inflate(4),
        const Radius.circular(4),
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SelectionPainter old) =>
      layer != old.layer || bounds != old.bounds || snap != old.snap;
}
