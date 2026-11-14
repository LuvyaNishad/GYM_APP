import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../dashboard/widgets/bento_edge_glow.dart';
import '../models/story_design.dart';
import '../services/story_metrics.dart';

/// The editor and exported PNG use this exact painter and coordinate system.
class StoryRenderer {
  const StoryRenderer(this.design, this.metrics, {this.photo});
  final StoryDesign design;
  final StoryMetrics metrics;
  final ui.Image? photo;

  static Future<void>? _fonts;
  static Future<void> ensureFonts() {
    return _fonts ??= _loadFonts().catchError((Object error, StackTrace stack) {
      _fonts = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  static Future<void> _loadFonts() async {
    const assets = {
      'Outfit': [
        'Outfit-Thin',
        'Outfit-ExtraLight',
        'Outfit-Light',
        'Outfit-Regular',
        'Outfit-Medium',
        'Outfit-SemiBold',
        'Outfit-Bold',
        'Outfit-ExtraBold',
        'Outfit-Black',
      ],
      'JetBrainsMono': [
        'JetBrainsMono-Thin',
        'JetBrainsMono-ThinItalic',
        'JetBrainsMono-ExtraLight',
        'JetBrainsMono-ExtraLightItalic',
        'JetBrainsMono-Light',
        'JetBrainsMono-LightItalic',
        'JetBrainsMono-Regular',
        'JetBrainsMono-Italic',
        'JetBrainsMono-Medium',
        'JetBrainsMono-MediumItalic',
        'JetBrainsMono-SemiBold',
        'JetBrainsMono-SemiBoldItalic',
        'JetBrainsMono-Bold',
        'JetBrainsMono-BoldItalic',
        'JetBrainsMono-ExtraBold',
        'JetBrainsMono-ExtraBoldItalic',
      ],
      'ChakraPetch': ['ChakraPetch-Regular', 'ChakraPetch-Bold'],
      'SpaceGrotesk': ['SpaceGrotesk-Regular'],
      'PlusJakartaSans': ['PlusJakartaSans-Regular'],
    };
    for (final entry in assets.entries) {
      final loader = FontLoader(entry.key);
      for (final asset in entry.value) {
        loader.addFont(rootBundle.load('assets/fonts/$asset.ttf'));
      }
      await loader.load();
    }
  }

  TextPainter _textPainter(StoryLayer layer, {bool stroke = false}) {
    final color = layer.color.withValues(alpha: layer.color.a * layer.opacity);
    final style = TextStyle(
      fontFamily: layer.fontFamily,
      fontFamilyFallback: StoryFonts.families,
      fontSize: layer.fontSize,
      fontWeight:
          FontWeight.values[((layer.fontWeight / 100).round() - 1).clamp(0, 8)],
      fontStyle: layer.italic ? FontStyle.italic : FontStyle.normal,
      color: stroke ? null : color,
      foreground: stroke
          ? (Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = AppColors.onyx.withValues(alpha: layer.opacity))
          : null,
      height: layer.lineHeight,
      letterSpacing: layer.letterSpacing,
      shadows: !stroke && layer.shadow
          ? [
              Shadow(
                color: AppColors.pureBlack.withValues(
                  alpha: .7 * layer.opacity,
                ),
                blurRadius: 5,
                offset: const Offset(0, 2),
              ),
            ]
          : null,
    );
    final text = metrics.textFor(layer);
    final label = layer.stat == null ? null : layer.label ?? layer.stat!.label;
    final hasLabel =
        layer.showLabel &&
        label != null &&
        label.isNotEmpty &&
        text.endsWith('\n$label');
    final spans = hasLabel
        ? [
            TextSpan(text: text.substring(0, text.length - label.length - 1)),
            TextSpan(
              text: '\n$label',
              style: style.copyWith(
                fontSize: math.max(18, layer.fontSize * .48),
                fontWeight: FontWeight.w500,
                letterSpacing: layer.letterSpacing,
              ),
            ),
          ]
        : null;
    final available = math.max(
      1.0,
      layer.width * design.canvasSize.width - (layer.panel ? 24 : 0),
    );
    return TextPainter(
      text: TextSpan(
        text: hasLabel ? null : text,
        children: spans,
        style: style,
      ),
      textDirection: TextDirection.ltr,
      textAlign: layer.align,
    )..layout(minWidth: available, maxWidth: available);
  }

  Rect boundsFor(StoryLayer layer) {
    final painter = _textPainter(layer);
    try {
      return Rect.fromCenter(
        center: Offset(
          layer.x * design.canvasSize.width,
          layer.y * design.canvasSize.height,
        ),
        width: layer.width * design.canvasSize.width,
        height: math.max(24, painter.height + (layer.panel ? 20 : 0)),
      );
    } finally {
      painter.dispose();
    }
  }

  Rect transformedBoundsFor(StoryLayer layer) {
    final bounds = boundsFor(layer);
    final cosine = math.cos(layer.rotation).abs();
    final sine = math.sin(layer.rotation).abs();
    return Rect.fromCenter(
      center: bounds.center,
      width: bounds.width * cosine + bounds.height * sine,
      height: bounds.width * sine + bounds.height * cosine,
    );
  }

  bool get hasOverflow {
    final canvas = Offset.zero & design.canvasSize;
    return design.layers.where((layer) => layer.visible).any((layer) {
      final bounds = transformedBoundsFor(layer);
      return bounds.left < -.5 ||
          bounds.top < -.5 ||
          bounds.right > canvas.right + .5 ||
          bounds.bottom > canvas.bottom + .5;
    });
  }

  StoryLayer? hitTest(Offset canonicalPoint) {
    for (final layer in design.layers.reversed) {
      if (!layer.visible || layer.opacity == 0) continue;
      final bounds = boundsFor(layer);
      final translated = canonicalPoint - bounds.center;
      final cosine = math.cos(-layer.rotation),
          sine = math.sin(-layer.rotation);
      final unrotated = Offset(
        translated.dx * cosine - translated.dy * sine,
        translated.dx * sine + translated.dy * cosine,
      );
      if (Rect.fromCenter(
        center: Offset.zero,
        width: bounds.width,
        height: bounds.height,
      ).inflate(8).contains(unrotated)) {
        return layer;
      }
    }
    return null;
  }

  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(
      size.width / design.canvasSize.width,
      size.height / design.canvasSize.height,
    );
    _paintBackground(canvas);
    _paintLayers(canvas);
    canvas.restore();
  }

  /// Separate preview layers can isolate an expensive photo from finger motion.
  void paintBackground(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(
      size.width / design.canvasSize.width,
      size.height / design.canvasSize.height,
    );
    _paintBackground(canvas);
    canvas.restore();
  }

  void paintLayers(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(
      size.width / design.canvasSize.width,
      size.height / design.canvasSize.height,
    );
    _paintLayers(canvas);
    canvas.restore();
  }

  void _paintBackground(Canvas canvas) {
    final size = design.canvasSize;
    final rect = Offset.zero & size;
    final background = design.background;
    canvas.drawRect(rect, Paint()..color = background.color);
    if (background.kind == StoryBackgroundKind.gradient) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [background.color, background.color2],
          ).createShader(rect),
      );
    }
    if (background.kind == StoryBackgroundKind.photo && photo != null) {
      final sourceWidth = photo!.width.toDouble(),
          sourceHeight = photo!.height.toDouble();
      final scale =
          math.max(size.width / sourceWidth, size.height / sourceHeight) *
          background.zoom;
      final cropWidth = size.width / scale, cropHeight = size.height / scale;
      final source = Rect.fromLTWH(
        (sourceWidth - cropWidth) * background.focalX,
        (sourceHeight - cropHeight) * background.focalY,
        cropWidth,
        cropHeight,
      );
      final brightness = background.brightness;
      final paint = Paint()
        ..filterQuality = FilterQuality.high
        ..colorFilter = ColorFilter.matrix([
          brightness,
          0,
          0,
          0,
          0,
          0,
          brightness,
          0,
          0,
          0,
          0,
          0,
          brightness,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]);
      if (background.blur > 0) {
        paint.imageFilter = ui.ImageFilter.blur(
          sigmaX: background.blur,
          sigmaY: background.blur,
        );
      }
      canvas.drawImageRect(photo!, source, rect, paint);
      canvas.drawRect(
        rect,
        Paint()
          ..color = AppColors.pureBlack.withValues(alpha: background.overlay),
      );
    }
    if (background.glow) {
      const BentoEdgeGlowPainter(
        placement: BentoGlowPlacement.bottomCenter,
        color: AppColors.primary,
        preserveColor: true,
        radius: 0,
        intensity: .32,
        heightFraction: .4,
        drawRim: false,
      ).paint(canvas, size);
    }
  }

  void _paintLayers(Canvas canvas) {
    for (final layer in design.layers) {
      if (!layer.visible || layer.opacity <= 0) continue;
      final painter = _textPainter(layer);
      TextPainter? outline;
      try {
        final bounds = Rect.fromCenter(
          center: Offset(
            layer.x * design.canvasSize.width,
            layer.y * design.canvasSize.height,
          ),
          width: layer.width * design.canvasSize.width,
          height: math.max(24, painter.height + (layer.panel ? 20 : 0)),
        );
        canvas.save();
        canvas.translate(bounds.center.dx, bounds.center.dy);
        canvas.rotate(layer.rotation);
        if (layer.panel) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: bounds.width,
                height: bounds.height,
              ),
              const Radius.circular(12),
            ),
            Paint()
              ..color = layer.panelColor.withValues(
                alpha: layer.panelColor.a * .8 * layer.opacity,
              ),
          );
        }
        final origin = Offset(-painter.width / 2, -painter.height / 2);
        if (layer.outline) {
          outline = _textPainter(layer, stroke: true);
          outline.paint(canvas, origin);
        }
        painter.paint(canvas, origin);
        canvas.restore();
      } finally {
        painter.dispose();
        outline?.dispose();
      }
    }
  }

  Future<Uint8List> png({int pixelWidth = 1080}) async {
    if (pixelWidth < 360 || pixelWidth > 2160) {
      throw ArgumentError.value(
        pixelWidth,
        'pixelWidth',
        'Use 360–2160 pixels.',
      );
    }
    if (design.background.kind == StoryBackgroundKind.photo && photo == null) {
      throw StateError(
        'Your background photo could not be loaded. Choose it again before exporting.',
      );
    }
    await ensureFonts();
    final height = (pixelWidth / design.format.aspectRatio).round();
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), Size(pixelWidth.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = await picture.toImage(pixelWidth, height);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw StateError('The image could not be created. Try again.');
      }
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image?.dispose();
      picture.dispose();
    }
  }
}

class StoryCanvasPainter extends CustomPainter {
  const StoryCanvasPainter(
    this.renderer, {
    this.backgroundOnly = false,
    this.layersOnly = false,
  });
  final StoryRenderer renderer;
  final bool backgroundOnly, layersOnly;

  @override
  void paint(Canvas canvas, Size size) {
    if (backgroundOnly) {
      renderer.paintBackground(canvas, size);
    } else if (layersOnly) {
      renderer.paintLayers(canvas, size);
    } else {
      renderer.paint(canvas, size);
    }
  }

  @override
  bool shouldRepaint(covariant StoryCanvasPainter oldDelegate) =>
      renderer.design != oldDelegate.renderer.design ||
      renderer.metrics != oldDelegate.renderer.metrics ||
      renderer.photo != oldDelegate.renderer.photo ||
      backgroundOnly != oldDelegate.backgroundOnly ||
      layersOnly != oldDelegate.layersOnly;
}

class StoryBackgroundPainter extends CustomPainter {
  const StoryBackgroundPainter(this.renderer);
  final StoryRenderer renderer;
  @override
  void paint(Canvas canvas, Size size) =>
      renderer.paintBackground(canvas, size);
  @override
  bool shouldRepaint(covariant StoryBackgroundPainter oldDelegate) =>
      renderer.design.background != oldDelegate.renderer.design.background ||
      renderer.design.format != oldDelegate.renderer.design.format ||
      renderer.photo != oldDelegate.renderer.photo;
}

class StoryLayersPainter extends CustomPainter {
  const StoryLayersPainter(this.renderer);
  final StoryRenderer renderer;
  @override
  void paint(Canvas canvas, Size size) => renderer.paintLayers(canvas, size);
  @override
  bool shouldRepaint(covariant StoryLayersPainter oldDelegate) =>
      renderer.design.format != oldDelegate.renderer.design.format ||
      !listEquals(renderer.design.layers, oldDelegate.renderer.design.layers) ||
      renderer.metrics != oldDelegate.renderer.metrics;
}
