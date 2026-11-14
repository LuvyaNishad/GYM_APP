import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// One short reveal, only while its sheet is mounted. Animation ticks repaint
/// this isolated canvas; they never rebuild the sheet, labels or glass blur.
class DailyActivityChart extends StatefulWidget {
  const DailyActivityChart({
    super.key,
    required this.values,
    required this.selected,
    required this.onSelected,
    required this.paintKey,
    this.accent,
    this.asLine = false,
    this.tintedBars = false,
  });
  final List<int?> values;
  final int selected;
  final ValueChanged<int> onSelected;
  final Key paintKey;
  final Color? accent;
  final bool asLine, tintedBars;

  @override
  State<DailyActivityChart> createState() => _DailyActivityChartState();
}

class _DailyActivityChartState extends State<DailyActivityChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 760),
  );
  late final AppLifecycleListener _lifecycle;
  bool _reduceMotion = false;
  bool _started = false;
  bool _foreground = true;
  bool get _hasData => widget.values.any((value) => (value ?? 0) > 0);

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        if (!_foreground) {
          _reveal.stop();
        } else if (!_reduceMotion && _hasData && _reveal.value < 1) {
          _reveal.forward();
        }
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_started || reduceMotion != _reduceMotion) {
      _reduceMotion = reduceMotion;
      _started = true;
      _animate();
    }
  }

  @override
  void didUpdateWidget(covariant DailyActivityChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.values, widget.values)) _animate();
  }

  void _animate() {
    if (_reduceMotion || !_hasData) {
      _reveal.value = 1;
    } else {
      _reveal.value = 0;
      if (_foreground) _reveal.forward();
    }
  }

  void _select(double x, double width) {
    if (widget.values.isEmpty || width <= 0) return;
    widget.onSelected(
      (x / width * widget.values.length).floor().clamp(
        0,
        widget.values.length - 1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (details) =>
          _select(details.localPosition.dx, constraints.maxWidth),
      onHorizontalDragUpdate: (details) =>
          _select(details.localPosition.dx, constraints.maxWidth),
      child: RepaintBoundary(
        child: CustomPaint(
          key: widget.paintKey,
          size: const Size(double.infinity, 144),
          painter: ActivityBarPainter(
            values: widget.values,
            selected: widget.selected,
            reveal: _reveal,
            accent: widget.accent ?? Theme.of(context).colorScheme.primary,
            asLine: widget.asLine,
            tintedBars: widget.tintedBars,
          ),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _lifecycle.dispose();
    _reveal.dispose();
    super.dispose();
  }
}

class ActivityBarPainter extends CustomPainter {
  ActivityBarPainter({
    required this.values,
    required this.selected,
    required this.reveal,
    this.accent = AppColors.primary,
    this.asLine = false,
    this.tintedBars = false,
  }) : super(repaint: reveal);
  final List<int?> values;
  final int selected;
  final Animation<double> reveal;
  final Color accent;
  final bool asLine, tintedBars;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || values.isEmpty) return;
    final bottom = size.height - 1;
    final guide = Paint()
      ..color = AppColors.steel.withValues(alpha: .5)
      ..strokeWidth = 1;
    for (final fraction in [0.0, .5, 1.0]) {
      final y = bottom - fraction * (size.height - 8);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guide);
    }
    if (asLine) {
      _paintLine(canvas, size);
      return;
    }
    final peak = values.fold<int>(0, (max, value) => math.max(max, value ?? 0));
    final rect = Offset.zero & size;
    // Two shared shaders, no per-bar blur, shadow layers or widget layout.
    final silver = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: tintedBars
            ? [accent.withValues(alpha: .75), accent.withValues(alpha: .35)]
            : const [Color(0xFFF1F5F9), Color(0xFF94A3B8)],
      ).createShader(rect);
    final selectedBar = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.alphaBlend(Colors.white.withValues(alpha: .16), accent),
          accent,
        ],
      ).createShader(rect);
    final cap = Paint()..color = Colors.white.withValues(alpha: .45);
    final slot = size.width / values.length;
    final width = math.min(18.0, slot * .55);
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null || value < 0) continue;
      final left = (i + .5) * slot - width / 2;
      if (value == 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, bottom - 2, width, 2),
            const Radius.circular(1),
          ),
          i == selected ? selectedBar : silver,
        );
        continue;
      }
      final delay = values.length <= 1 ? 0.0 : i / (values.length - 1) * .16;
      final t = ((reveal.value - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (t == 0) continue;
      // Headroom preserves the small overshoot without clipping the tall bar.
      final height =
          value /
          peak *
          (size.height - 8) *
          .86 *
          Curves.easeOutBack.transform(t);
      final bar = Rect.fromLTWH(left, bottom - height, width, height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, Radius.circular(width / 2)),
        i == selected ? selectedBar : silver,
      );
      if (height > width) {
        canvas.drawLine(
          Offset(left + width * .3, bar.top + width * .3),
          Offset(left + width * .7, bar.top + width * .3),
          cap..strokeWidth = 1,
        );
      }
    }
  }

  void _paintLine(Canvas canvas, Size size) {
    final bottom = size.height - 1;
    final peak = math.max(
      1,
      values.fold<int>(0, (max, value) => math.max(max, value ?? 0)),
    );
    final slot = size.width / values.length;
    final points = <({Offset point, int index})>[];
    final runs = <List<Offset>>[];
    var current = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      if (value == null || value < 0) {
        if (current.isNotEmpty) runs.add(current);
        current = [];
        continue;
      }
      final point = Offset(
        (i + .5) * slot,
        bottom - value / peak * (size.height - 8) * .86,
      );
      current.add(point);
      points.add((point: point, index: i));
    }
    if (current.isNotEmpty) runs.add(current);
    final light = Paint()
      ..color = accent.withValues(alpha: .13)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 9;
    final line = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.5;
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [accent.withValues(alpha: .14), accent.withValues(alpha: 0)],
      ).createShader(Offset.zero & size);
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        0,
        0,
        size.width * Curves.easeOutCubic.transform(reveal.value),
        size.height,
      ),
    );
    for (final run in runs) {
      final path = Path()..moveTo(run.first.dx, run.first.dy);
      for (var i = 1; i < run.length; i++) {
        final previous = run[i - 1], point = run[i];
        final middle = (previous.dx + point.dx) / 2;
        path.cubicTo(middle, previous.dy, middle, point.dy, point.dx, point.dy);
      }
      if (run.length > 1) {
        final area = Path.from(path)
          ..lineTo(run.last.dx, bottom)
          ..lineTo(run.first.dx, bottom)
          ..close();
        canvas.drawPath(area, fill);
        canvas.drawPath(path, light);
        canvas.drawPath(path, line);
      }
    }
    for (final sample in points) {
      final point = sample.point;
      final isSelected = sample.index == selected;
      if (isSelected) {
        canvas.drawLine(
          point,
          Offset(point.dx, bottom),
          Paint()
            ..color = accent.withValues(alpha: .3)
            ..strokeWidth = 1,
        );
        canvas.drawCircle(
          point,
          8,
          Paint()..color = accent.withValues(alpha: .18),
        );
        canvas.drawCircle(point, 4.5, Paint()..color = accent);
        canvas.drawCircle(point, 2, Paint()..color = AppColors.pureWhite);
      } else {
        canvas.drawCircle(point, 2.5, Paint()..color = accent);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ActivityBarPainter old) =>
      selected != old.selected ||
      accent != old.accent ||
      asLine != old.asLine ||
      tintedBars != old.tintedBars ||
      !listEquals(values, old.values) ||
      reveal != old.reveal;
}
