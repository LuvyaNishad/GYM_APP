import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';

/// Coordinates are relative to the artwork, independent of the phone viewport.
enum StoryFormat {
  story('Story', Size(360, 640)),
  square('Square', Size(360, 360)),
  portrait('Portrait', Size(360, 450));

  const StoryFormat(this.label, this.canvasSize);
  final String label;
  final Size canvasSize;
  double get aspectRatio => canvasSize.aspectRatio;
  int get pixelHeight => (1080 / aspectRatio).round();
}

enum StoryBackgroundKind { solid, gradient, photo }

enum StoryStat {
  duration('Duration'),
  sets('Working sets'),
  exercises('Exercises'),
  volume('Volume lifted'),
  personalRecords('Personal records'),
  workoutName('Workout'),
  date('Date'),
  exerciseList('Exercise list'),
  exerciseSummary('Exercise details');

  const StoryStat(this.label);
  final String label;
}

abstract final class StoryFonts {
  static const families = [
    AppTypography.fontDisplay,
    AppTypography.fontMono,
    'ChakraPetch',
    'SpaceGrotesk',
    'PlusJakartaSans',
  ];
}

double _number(Object? value, double fallback, double min, double max) {
  final parsed = value is num ? value.toDouble() : fallback;
  return parsed.isFinite ? parsed.clamp(min, max) : fallback;
}

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((value) => value.name == name).firstOrNull ?? fallback;

Color _color(Object? value, Color fallback) =>
    value is int ? Color(value & 0xffffffff) : fallback;

String _text(Object? value, {String fallback = '', int max = 500}) {
  if (value is! String) return fallback;
  return value.length <= max ? value : value.substring(0, max);
}

class StoryBackground {
  const StoryBackground({
    this.kind = StoryBackgroundKind.gradient,
    this.color = AppColors.background,
    this.color2 = AppColors.surface,
    this.photoId,
    this.focalX = .5,
    this.focalY = .5,
    this.zoom = 1,
    this.brightness = 1,
    this.blur = 0,
    this.overlay = .25,
    this.glow = true,
  });

  final StoryBackgroundKind kind;
  final Color color, color2;
  final String? photoId;
  final double focalX, focalY, zoom, brightness, blur, overlay;
  final bool glow;

  StoryBackground copyWith({
    StoryBackgroundKind? kind,
    Color? color,
    Color? color2,
    String? photoId,
    bool clearPhoto = false,
    double? focalX,
    double? focalY,
    double? zoom,
    double? brightness,
    double? blur,
    double? overlay,
    bool? glow,
  }) => StoryBackground(
    kind: kind ?? this.kind,
    color: color ?? this.color,
    color2: color2 ?? this.color2,
    photoId: clearPhoto ? null : photoId ?? this.photoId,
    focalX: _number(focalX, this.focalX, 0, 1),
    focalY: _number(focalY, this.focalY, 0, 1),
    zoom: _number(zoom, this.zoom, 1, 5),
    brightness: _number(brightness, this.brightness, 0, 2),
    blur: _number(blur, this.blur, 0, 20),
    overlay: _number(overlay, this.overlay, 0, 1),
    glow: glow ?? this.glow,
  );

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'color': color.toARGB32(),
    'color2': color2.toARGB32(),
    'photo_id': photoId,
    'focal_x': focalX,
    'focal_y': focalY,
    'zoom': zoom,
    'brightness': brightness,
    'blur': blur,
    'overlay': overlay,
    'glow': glow,
  };

  factory StoryBackground.fromJson(Map<String, dynamic> json) =>
      StoryBackground(
        kind: _enum(
          StoryBackgroundKind.values,
          json['kind'],
          StoryBackgroundKind.gradient,
        ),
        color: _color(json['color'], AppColors.background),
        color2: _color(json['color2'], AppColors.surface),
        photoId: json['photo_id'] is String ? json['photo_id'] as String : null,
        focalX: _number(json['focal_x'], .5, 0, 1),
        focalY: _number(json['focal_y'], .5, 0, 1),
        zoom: _number(json['zoom'], 1, 1, 5),
        brightness: _number(json['brightness'], 1, 0, 2),
        blur: _number(json['blur'], 0, 0, 20),
        overlay: _number(json['overlay'], .25, 0, 1),
        glow: json['glow'] != false,
      );

  @override
  bool operator ==(Object other) =>
      other is StoryBackground && mapEquals(toJson(), other.toJson());
  @override
  int get hashCode => Object.hashAll(toJson().values);
}

class StoryLayer {
  const StoryLayer({
    required this.id,
    this.stat,
    this.text = '',
    this.label,
    this.showLabel = true,
    this.x = .5,
    this.y = .5,
    this.width = .8,
    this.fontFamily = AppTypography.fontDisplay,
    this.fontSize = 28,
    this.fontWeight = 700,
    this.color = AppColors.textPrimary,
    this.opacity = 1,
    this.rotation = 0,
    this.align = TextAlign.center,
    this.lineHeight = 1.2,
    this.letterSpacing = 0,
    this.shadow = false,
    this.outline = false,
    this.panel = false,
    this.panelColor = AppColors.background,
    this.visible = true,
    this.exerciseIds = const [],
    this.includeWeights = true,
    this.includeReps = true,
    this.italic = false,
  });

  final String id;
  final StoryStat? stat;
  final String text;
  final String? label;
  final bool showLabel;
  final double x,
      y,
      width,
      fontSize,
      opacity,
      rotation,
      lineHeight,
      letterSpacing;
  final String fontFamily;
  final int fontWeight;
  final Color color, panelColor;
  final TextAlign align;
  final bool shadow, outline, panel, visible;
  final List<String> exerciseIds;
  final bool includeWeights, includeReps;
  final bool italic;

  StoryLayer copyWith({
    String? id,
    StoryStat? stat,
    bool clearStat = false,
    String? text,
    String? label,
    bool clearLabel = false,
    bool? showLabel,
    double? x,
    double? y,
    double? width,
    String? fontFamily,
    double? fontSize,
    int? fontWeight,
    Color? color,
    double? opacity,
    double? rotation,
    TextAlign? align,
    double? lineHeight,
    double? letterSpacing,
    bool? shadow,
    bool? outline,
    bool? panel,
    Color? panelColor,
    bool? visible,
    List<String>? exerciseIds,
    bool? includeWeights,
    bool? includeReps,
    bool? italic,
  }) => StoryLayer(
    id: id ?? this.id,
    stat: clearStat ? null : stat ?? this.stat,
    text: _text(text, fallback: this.text),
    label: clearLabel
        ? null
        : label == null
        ? this.label
        : _text(label),
    showLabel: showLabel ?? this.showLabel,
    x: _number(x, this.x, 0, 1),
    y: _number(y, this.y, 0, 1),
    width: _number(width, this.width, .12, 1),
    fontFamily: StoryFonts.families.contains(fontFamily)
        ? fontFamily!
        : this.fontFamily,
    fontSize: _number(fontSize, this.fontSize, 18, 140),
    fontWeight: (fontWeight ?? this.fontWeight).clamp(100, 900),
    color: color ?? this.color,
    opacity: _number(opacity, this.opacity, 0, 1),
    rotation: _number(rotation, this.rotation, -math.pi * 2, math.pi * 2),
    align: align ?? this.align,
    lineHeight: _number(lineHeight, this.lineHeight, .8, 2.5),
    letterSpacing: _number(letterSpacing, this.letterSpacing, -2, 12),
    shadow: shadow ?? this.shadow,
    outline: outline ?? this.outline,
    panel: panel ?? this.panel,
    panelColor: panelColor ?? this.panelColor,
    visible: visible ?? this.visible,
    exerciseIds: exerciseIds == null
        ? this.exerciseIds
        : List.unmodifiable(exerciseIds.toSet()),
    includeWeights: includeWeights ?? this.includeWeights,
    includeReps: includeReps ?? this.includeReps,
    italic: italic ?? this.italic,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'stat': stat?.name,
    'text': text,
    'label': label,
    'show_label': showLabel,
    'x': x,
    'y': y,
    'width': width,
    'font_family': fontFamily,
    'font_size': fontSize,
    'font_weight': fontWeight,
    'color': color.toARGB32(),
    'opacity': opacity,
    'rotation': rotation,
    'align': align.name,
    'line_height': lineHeight,
    'letter_spacing': letterSpacing,
    'shadow': shadow,
    'outline': outline,
    'panel': panel,
    'panel_color': panelColor.toARGB32(),
    'visible': visible,
    'exercise_ids': exerciseIds,
    'include_weights': includeWeights,
    'include_reps': includeReps,
    'italic': italic,
  };

  factory StoryLayer.fromJson(Map<String, dynamic> json) {
    final id = _text(json['id'], max: 100);
    if (id.isEmpty) throw const FormatException('A story layer needs an ID.');
    final stat = StoryStat.values
        .where((value) => value.name == json['stat'])
        .firstOrNull;
    return StoryLayer(
      id: id,
      stat: stat,
      text: _text(json['text']),
      label: json['label'] is String ? _text(json['label']) : null,
      showLabel: json['show_label'] != false,
      x: _number(json['x'], .5, 0, 1),
      y: _number(json['y'], .5, 0, 1),
      width: _number(json['width'], .8, .12, 1),
      fontFamily: StoryFonts.families.contains(json['font_family'])
          ? json['font_family'] as String
          : AppTypography.fontDisplay,
      fontSize: _number(json['font_size'], 28, 18, 140),
      fontWeight: _number(json['font_weight'], 700, 100, 900).round(),
      color: _color(json['color'], AppColors.textPrimary),
      opacity: _number(json['opacity'], 1, 0, 1),
      rotation: _number(json['rotation'], 0, -math.pi * 2, math.pi * 2),
      align: _enum(TextAlign.values, json['align'], TextAlign.center),
      lineHeight: _number(json['line_height'], 1.2, .8, 2.5),
      letterSpacing: _number(json['letter_spacing'], 0, -2, 12),
      shadow: json['shadow'] == true,
      outline: json['outline'] == true,
      panel: json['panel'] == true,
      panelColor: _color(json['panel_color'], AppColors.background),
      visible: json['visible'] != false,
      exerciseIds: json['exercise_ids'] is List
          ? List.unmodifiable(
              (json['exercise_ids'] as List).whereType<String>().take(200),
            )
          : const [],
      includeWeights: json['include_weights'] != false,
      includeReps: json['include_reps'] != false,
      italic: json['italic'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StoryLayer &&
      mapEquals(
        Map.of(toJson())..remove('exercise_ids'),
        Map.of(other.toJson())..remove('exercise_ids'),
      ) &&
      listEquals(exerciseIds, other.exerciseIds);
  @override
  int get hashCode => Object.hash(
    Object.hashAll((Map.of(toJson())..remove('exercise_ids')).values),
    Object.hashAll(exerciseIds),
  );
}

class StoryDesign {
  StoryDesign({
    this.format = StoryFormat.story,
    this.background = const StoryBackground(),
    List<StoryLayer> layers = const [],
  }) : layers = List.unmodifiable(layers) {
    if (layers.length > layerLimit) {
      throw const FormatException('A story can contain up to 40 elements.');
    }
    if (layers.map((layer) => layer.id).toSet().length != layers.length) {
      throw const FormatException('Story element IDs must be unique.');
    }
  }

  static const layerLimit = 40;
  final StoryFormat format;
  final StoryBackground background;
  final List<StoryLayer> layers;
  Size get canvasSize => format.canvasSize;

  StoryDesign copyWith({
    StoryFormat? format,
    StoryBackground? background,
    List<StoryLayer>? layers,
  }) => StoryDesign(
    format: format ?? this.format,
    background: background ?? this.background,
    layers: layers ?? this.layers,
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'format': format.name,
    'background': background.toJson(),
    'layers': layers.map((layer) => layer.toJson()).toList(),
  };

  factory StoryDesign.fromJson(Map<String, dynamic> json) {
    if (json['version'] != null && json['version'] != 1) {
      throw const FormatException('This story uses an unsupported version.');
    }
    final rawLayers = json['layers'];
    if (rawLayers is! List || rawLayers.length > layerLimit) {
      throw const FormatException('The story elements could not be read.');
    }
    return StoryDesign(
      format: _enum(StoryFormat.values, json['format'], StoryFormat.story),
      background: json['background'] is Map
          ? StoryBackground.fromJson(
              Map<String, dynamic>.from(json['background'] as Map),
            )
          : const StoryBackground(),
      layers: rawLayers.map((raw) {
        if (raw is! Map) {
          throw const FormatException('The story element could not be read.');
        }
        return StoryLayer.fromJson(Map<String, dynamic>.from(raw));
      }).toList(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StoryDesign &&
      format == other.format &&
      background == other.background &&
      listEquals(layers, other.layers);
  @override
  int get hashCode => Object.hash(format, background, Object.hashAll(layers));
}
