import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum BentoChartKind { steps, calories, water, sleep }

@immutable
class BentoChartData {
  BentoChartData(this.kind, Iterable<double?> values)
    : values = List.unmodifiable(
        values.map((v) => v == null || !v.isFinite ? null : math.max(0.0, v)),
      );
  final BentoChartKind kind;
  final List<double?> values;
  bool get hasData => values.any((v) => v != null && v > 0);
  @override
  bool operator ==(Object other) =>
      other is BentoChartData &&
      kind == other.kind &&
      listEquals(values, other.values);
  @override
  int get hashCode => Object.hash(kind, Object.hashAll(values));
}

/// Memory only, shared across route/workspace remounts in this Flutter engine.
/// A fresh activity/engine after task removal gets a fresh session; resuming does not.
class BentoMotionSession {
  static final current = BentoMotionSession();
  final _seen = <BentoChartKind>{};
  bool claim(BentoChartKind kind) => _seen.add(kind);
}

final bentoMotionSessionProvider = Provider(
  (ref) => BentoMotionSession.current,
);

class BentoMetricChart extends ConsumerStatefulWidget {
  const BentoMetricChart({
    super.key,
    required this.data,
    required this.color,
    required this.description,
  });
  final BentoChartData data;
  final Color color;
  final String description;
  @override
  ConsumerState<BentoMetricChart> createState() => _BentoMetricChartState();
}

class _BentoMetricChartState extends ConsumerState<BentoMetricChart>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _motion = AnimationController(vsync: this, value: 1);
  late List<double?> _from = widget.data.values;
  bool _entrance = false,
      _claimed = false,
      _visible = false,
      _checkQueued = false;
  bool _foreground = true, _tickerEnabled = true, _reduceMotion = false;
  ScrollPosition? _scroll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _entrance = ref.read(bentoMotionSessionProvider).claim(widget.data.kind);
    if (_entrance) {
      _from = widget.data.values.map((v) => v == null ? null : 0.0).toList();
      _motion.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final scroll = Scrollable.maybeOf(context)?.position;
    if (_scroll != scroll) {
      _scroll?.removeListener(_queueVisibility);
      _scroll = scroll;
      _scroll?.addListener(_queueVisibility);
    }
    if (!_tickerEnabled || _reduceMotion) _settle();
    _queueVisibility();
  }

  void _queueVisibility() {
    if (_checkQueued) return;
    _checkQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkQueued = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      _visible =
          box is RenderBox &&
          box.hasSize &&
          (box.localToGlobal(Offset.zero) & box.size).overlaps(
            Offset.zero & MediaQuery.sizeOf(context),
          );
      if (!_visible || !_tickerEnabled || !_foreground) {
        _settle();
        return;
      }
      if (!_claimed) {
        _claimed = true;
        if (_entrance && !_reduceMotion && widget.data.hasData) {
          _motion.duration = const Duration(milliseconds: 840);
          _motion.forward(from: 0);
        } else {
          _settle();
        }
      }
    });
  }

  void _settle() {
    if (_motion.value != 1) _motion.value = 1;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    // Finish interrupted motion silently. Minimize/unlock never replays it.
    if (!_foreground) _settle();
    if (_foreground) _queueVisibility();
  }

  @override
  void didUpdateWidget(covariant BentoMetricChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data == widget.data) return;
    _from = BentoMetricPainter.interpolate(
      _from,
      oldWidget.data.values,
      _motion.value,
      _entrance,
      oldWidget.data.kind,
    );
    _entrance = false;
    if (_claimed &&
        _foreground &&
        _tickerEnabled &&
        _visible &&
        !_reduceMotion) {
      _motion.duration = const Duration(milliseconds: 360);
      _motion.forward(from: 0);
    } else {
      _from = widget.data.values;
      _settle();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll?.removeListener(_queueVisibility);
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.description,
    child: RepaintBoundary(
      child: CustomPaint(
        painter: BentoMetricPainter(
          data: widget.data,
          from: _from,
          motion: _motion,
          entrance: _entrance,
          color: widget.color,
        ),
        size: const Size(52, 32),
      ),
    ),
  );
}

class BentoMetricPainter extends CustomPainter {
  BentoMetricPainter({
    required this.data,
    required this.from,
    required this.motion,
    required this.entrance,
    required this.color,
  }) : super(repaint: motion);
  final BentoChartData data;
  final List<double?> from;
  final Animation<double> motion;
  final bool entrance;
  final Color color;

  static List<double?> interpolate(
    List<double?> from,
    List<double?> to,
    double progress,
    bool entrance,
    BentoChartKind kind,
  ) => List.generate(to.length, (i) {
    final target = to[i];
    if (target == null) return null;
    final delay = entrance && kind == BentoChartKind.steps ? i * .045 : 0.0;
    final t = Curves.easeOutCubic.transform(
      ((progress - delay) / (1 - delay)).clamp(0.0, 1.0),
    );
    final before = i < from.length ? from[i] ?? 0 : 0;
    return before + (target - before) * t;
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final values = interpolate(
      from,
      data.values,
      motion.value,
      entrance,
      data.kind,
    );
    final ink = Paint()..color = color;
    final track = Paint()..color = color.withValues(alpha: .17);
    final rect = (Offset.zero & size).deflate(2);
    switch (data.kind) {
      case BentoChartKind.steps:
        final peak = math.max(
          1.0,
          [
            ...from,
            ...data.values,
          ].fold<double>(0, (a, b) => math.max(a, b ?? 0)),
        );
        final slot = rect.width / math.max(1, values.length);
        final width = math.min(12.0, slot * .65);
        for (var i = 0; i < values.length; i++) {
          final x = rect.left + (i + .5) * slot - width / 2;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, rect.bottom - 1.5, width, 1.5),
              const Radius.circular(1),
            ),
            track,
          );
          if (values[i] == null || values[i] == 0) continue;
          final height = rect.height * values[i]! / peak;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, rect.bottom - height, width, height),
              const Radius.circular(2),
            ),
            ink
              ..color = color.withValues(
                alpha: i == values.length - 1 ? 1 : .65,
              ),
          );
        }
      case BentoChartKind.calories:
        final peak = math.max(
          1.0,
          [
            ...from,
            ...data.values,
          ].fold<double>(0, (a, b) => math.max(a, b ?? 0)),
        );
        canvas.drawLine(
          rect.bottomLeft,
          rect.bottomRight,
          track..strokeWidth = 1,
        );
        final line = Path();
        var connected = false;
        Offset? previous;
        final points = <Offset>[];
        for (var i = 0; i < values.length; i++) {
          if (values[i] == null) {
            connected = false;
            continue;
          }
          final point = Offset(
            rect.left + rect.width * i / math.max(1, values.length - 1),
            rect.bottom -
                rect.height * (entrance ? data.values[i]! : values[i]!) / peak,
          );
          points.add(point);
          if (connected) {
            final middle = (previous!.dx + point.dx) / 2;
            line.cubicTo(
              middle,
              previous.dy,
              middle,
              point.dy,
              point.dx,
              point.dy,
            );
          } else {
            line.moveTo(point.dx, point.dy);
          }
          connected = true;
          previous = point;
        }
        canvas.save();
        if (entrance) {
          canvas.clipRect(
            Rect.fromLTRB(
              0,
              0,
              size.width * Curves.easeOutCubic.transform(motion.value),
              size.height,
            ),
          );
        }
        canvas.drawPath(
          line,
          ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        ink.style = PaintingStyle.fill;
        for (final point in points) {
          canvas.drawCircle(point, 1.6, ink);
        }
        canvas.restore();
      case BentoChartKind.water:
        final radius = math.min(rect.width, rect.height) / 2;
        final stroke = (radius * .2).clamp(3.5, 5.0);
        final ring = Rect.fromCircle(
          center: rect.center,
          radius: radius - stroke / 2,
        );
        canvas.drawArc(
          ring,
          -math.pi / 2,
          2 * math.pi,
          false,
          track
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke,
        );
        final value = (values.firstOrNull ?? 0).clamp(0.0, 1.0);
        if (value > 0) {
          canvas.drawArc(
            ring,
            -math.pi / 2,
            2 * math.pi * value,
            false,
            ink
              ..style = PaintingStyle.stroke
              ..strokeWidth = stroke
              ..strokeCap = StrokeCap.round,
          );
        }
      case BentoChartKind.sleep:
        final value = (values.firstOrNull ?? 0).clamp(0.0, 1.0);
        const segments = 8;
        final slot = rect.width / segments;
        final height = (rect.height * .3).clamp(10.0, 16.0);
        for (var i = 0; i < segments; i++) {
          final segment = RRect.fromRectAndRadius(
            Rect.fromLTWH(
              rect.left + i * slot,
              rect.center.dy - height / 2,
              math.max(1, slot - 3),
              height,
            ),
            const Radius.circular(2),
          );
          canvas.drawRRect(segment, track);
          final fill = (value * segments - i).clamp(0.0, 1.0);
          if (fill > 0) {
            canvas.save();
            canvas.clipRect(
              Rect.fromLTWH(
                segment.left,
                segment.top,
                segment.width * fill,
                segment.height,
              ),
            );
            canvas.drawRRect(segment, ink);
            canvas.restore();
          }
        }
    }
  }

  @override
  bool shouldRepaint(covariant BentoMetricPainter old) =>
      data != old.data ||
      !listEquals(from, old.from) ||
      entrance != old.entrance ||
      color != old.color;
}
