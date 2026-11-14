import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Draws before storage opens, and never mounts data-dependent screens early.
class AppStartup extends StatefulWidget {
  const AppStartup({
    required this.initialize,
    required this.onReady,
    required this.failureBuilder,
    required this.child,
    super.key,
  });

  final Future<void> Function() initialize;
  final VoidCallback onReady;
  final Widget Function(Object error) failureBuilder;
  final Widget child;

  @override
  State<AppStartup> createState() => _AppStartupState();
}

class _AppStartupState extends State<AppStartup> {
  bool _ready = false, _finished = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_initialize());
    });
  }

  Future<void> _initialize() async {
    try {
      await widget.initialize();
      if (!mounted) return;
      widget.onReady();
      setState(() => _ready = true);
    } catch (error, stack) {
      debugPrint('AEON bootstrap failed: $error\n$stack');
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final error?) return widget.failureBuilder(error);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_ready)
            widget.child
          else
            const ColoredBox(color: AppColors.background),
          if (!_finished)
            LaunchLogo(
              ready: _ready,
              onFinished: () {
                if (mounted) setState(() => _finished = true);
              },
            ),
        ],
      ),
    );
  }
}

/// The plate settles into view, then its centre bore opens onto the ready app.
class LaunchLogo extends StatefulWidget {
  const LaunchLogo({required this.ready, required this.onFinished, super.key});
  final bool ready;
  final VoidCallback onFinished;

  @override
  State<LaunchLogo> createState() => _LaunchLogoState();
}

class _LaunchLogoState extends State<LaunchLogo> with TickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late final _reveal =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 620),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _queueCompletion();
      });
  ImageStream? _imageStream;
  ImageInfo? _imageInfo;
  late final _imageListener = ImageStreamListener(
    (info, synchronousCall) {
      if (!mounted) {
        info.dispose();
        return;
      }
      void updateImage() {
        _imageInfo?.dispose();
        _imageInfo = info;
      }

      if (synchronousCall) {
        updateImage();
      } else {
        setState(updateImage);
      }
    },
    onError: (Object error, StackTrace? stack) {
      // The painted plate fallback keeps readiness independent of asset loading.
      debugPrint('AEON launch artwork unavailable: $error');
    },
  );
  bool _reduced = false, _started = false, _revealing = false;
  bool _completionQueued = false, _completed = false;
  double _leadIn = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    final stream = const AssetImage(
      'assets/images/aeon_logo_static.png',
    ).resolve(createLocalImageConfiguration(context));
    if (_imageStream?.key != stream.key) {
      _imageStream?.removeListener(_imageListener);
      _imageStream = stream..addListener(_imageListener);
    }
    if (_reduced) {
      _entrance.stop();
      _entrance.value = 1;
    } else if (!_started) {
      _entrance.forward();
    }
    _started = true;
    if (widget.ready) _beginReveal();
  }

  @override
  void didUpdateWidget(LaunchLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready) {
      _beginReveal();
    } else if (_revealing) {
      _revealing = false;
      _reveal.reset();
    }
  }

  void _beginReveal() {
    if (_completed) return;
    if (_reduced) {
      _reveal.stop();
      _queueCompletion();
      return;
    }
    if (_revealing) return;
    _revealing = true;
    // A fast bootstrap gets a brief settle. Slow storage adds no extra hold.
    _leadIn = _entrance.value < .8 ? .22 : 0;
    _entrance.animateTo(
      1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
    );
    // Mount and lay out the actual destination before opening the aperture.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.ready || !_revealing || _completed) return;
      if (_reduced) return _queueCompletion();
      _reveal.forward();
    });
  }

  void _queueCompletion() {
    if (_completionQueued || _completed) return;
    _completionQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _completionQueued = false;
      if (!mounted || !widget.ready || _completed) return;
      _completed = true;
      widget.onFinished();
    });
  }

  @override
  void dispose() {
    _imageStream?.removeListener(_imageListener);
    _imageInfo?.dispose();
    _entrance.dispose();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: widget.ready,
    child: Semantics(
      label: 'AEON logo',
      image: true,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _PlateRevealPainter(
            image: _imageInfo?.image,
            entrance: _entrance,
            reveal: _reveal,
            reduced: _reduced,
            ready: widget.ready,
            leadIn: _leadIn,
          ),
          size: Size.infinite,
        ),
      ),
    ),
  );
}

/// All painting stays inside the viewport; no enlarged widget or blurred layer.
class _PlateRevealPainter extends CustomPainter {
  _PlateRevealPainter({
    required this.image,
    required this.entrance,
    required this.reveal,
    required this.reduced,
    required this.ready,
    required this.leadIn,
  }) : super(repaint: Listenable.merge([entrance, reveal]));

  final ui.Image? image;
  final Animation<double> entrance, reveal;
  final bool reduced, ready;
  final double leadIn;
  static const _logoSide = 96.0;
  static const _plateFill = .76;
  static const _boreRatio = .30;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final center = size.center(Offset.zero);
    final settled = reduced
        ? 1.0
        : Curves.easeOutCubic.transform(entrance.value);
    final progress = ready && !reduced
        ? Interval(
            leadIn,
            1,
            curve: Curves.easeInOutCubic,
          ).transform(reveal.value)
        : 0.0;
    final bore = _logoSide * _plateFill * _boreRatio / 2;
    final coverRadius =
        math.sqrt(size.width * size.width + size.height * size.height) / 2 + 2;
    final zoom = math.pow(coverRadius / bore, progress).toDouble();
    final aperture = ready && reveal.value > 0 ? bore * zoom : 0.0;
    final outside = Path()..fillType = PathFillType.evenOdd;
    outside.addRect(bounds);
    if (aperture > 0) {
      outside.addOval(Rect.fromCircle(center: center, radius: aperture));
    }
    canvas.drawPath(outside, Paint()..color = AppColors.background);

    canvas.save();
    canvas.clipRect(bounds);
    canvas.clipPath(outside);
    final side = _logoSide * (.94 + .06 * settled) * zoom;
    final imageCenter = center + Offset(0, 5 * (1 - settled));
    final opacity = ((reveal.value < .93 ? 1.0 : (1 - reveal.value) / .07))
        .clamp(0.0, 1.0);
    final target = Rect.fromCenter(
      center: imageCenter,
      width: side,
      height: side,
    );
    if (image case final artwork?) {
      canvas.drawImageRect(
        artwork,
        Rect.fromLTWH(
          0,
          0,
          artwork.width.toDouble(),
          artwork.height.toDouble(),
        ),
        target,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: opacity),
      );
    } else {
      // First-frame fallback uses the same bore and plate scale, never blocks open.
      final diameter = side * _plateFill;
      final plate = Path()..fillType = PathFillType.evenOdd;
      plate.addOval(Rect.fromCircle(center: imageCenter, radius: diameter / 2));
      plate.addOval(
        Rect.fromCircle(center: imageCenter, radius: diameter * _boreRatio / 2),
      );
      for (final position in [
        (Offset(0, -.33), 0.0),
        (Offset(-.25, .20), math.pi / 3),
        (Offset(.25, .20), -math.pi / 3),
      ]) {
        final grip = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: diameter * .30,
                height: diameter * .12,
              ),
              Radius.circular(diameter * .06),
            ),
          );
        final offset = imageCenter + position.$1 * diameter;
        plate.addPath(
          grip.transform(
            (Matrix4.identity()
                  ..translateByDouble(offset.dx, offset.dy, 0, 1)
                  ..rotateZ(position.$2))
                .storage,
          ),
          Offset.zero,
        );
      }
      final notch = Path()
        ..addRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: diameter * .12,
            height: diameter * .20,
          ),
        );
      final notchCenter = imageCenter + Offset(.31, -.39) * diameter;
      final silhouette = Path.combine(
        PathOperation.difference,
        plate,
        notch.transform(
          (Matrix4.identity()
                ..translateByDouble(notchCenter.dx, notchCenter.dy, 0, 1)
                ..rotateZ(math.pi / 5))
              .storage,
        ),
      );
      canvas.drawPath(
        silhouette,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE3E9E5), AppColors.platinum],
          ).createShader(target),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PlateRevealPainter oldDelegate) =>
      image != oldDelegate.image ||
      reduced != oldDelegate.reduced ||
      ready != oldDelegate.ready ||
      leadIn != oldDelegate.leadIn;
}
