import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// AEON's standalone Orbit Plate mark, with an optional silhouette glow.
class AeonLogo extends StatelessWidget {
  const AeonLogo({
    super.key,
    this.size = 96.0,
    this.showGlow = true,
    this.heroTag,
    this.semanticLabel = 'AEON logo',
  });

  /// Size of the square bounding box in logical pixels.
  final double size;

  /// Whether to render a soft glow following the plate's transparent shape.
  final bool showGlow;

  /// Optional Hero tag for seamless screen transitions.
  final String? heroTag;

  /// Semantic accessibility description.
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    Widget content = Semantics(
      label: semanticLabel,
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showGlow)
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                  sigmaX: size * 0.06,
                  sigmaY: size * 0.06,
                ),
                child: Image.asset(
                  'assets/images/aeon_logo_static.png',
                  fit: BoxFit.contain,
                  color: const Color(0xFFB8BCC3).withValues(alpha: 0.12),
                  colorBlendMode: BlendMode.srcIn,
                  excludeFromSemantics: true,
                ),
              ),
            Image.asset(
              'assets/images/aeon_logo_static.png',
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
              excludeFromSemantics: true,
            ),
          ],
        ),
      ),
    );

    if (heroTag != null) {
      content = Hero(tag: heroTag!, child: content);
    }

    return content;
  }
}
