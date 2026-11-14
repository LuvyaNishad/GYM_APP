import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../models/story_design.dart';

class StoryTemplate {
  const StoryTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.design,
  });
  final String id, name, description;
  final StoryDesign design;
}

/// Templates contain only editable design choices and live metric bindings.
abstract final class StoryTemplates {
  static final List<StoryTemplate> all = List.unmodifiable([
    StoryTemplate(
      id: 'sage',
      name: 'Sage glow',
      description: 'AEON light, strong type, clean totals',
      design: StoryDesign(
        layers: [
          _text('brand', 'AEON', .5, .1, 20, spacing: 4),
          _text(
            'title',
            'WORKOUT\nCOMPLETE',
            .5,
            .27,
            38,
            width: .94,
            color: AppColors.primary,
          ),
          _stat('duration', StoryStat.duration, .27, .5, 30, width: .4),
          _stat('sets', StoryStat.sets, .73, .5, 30, width: .4),
          _stat('volume', StoryStat.volume, .5, .7, 36),
          _text('caption', 'Keep showing up.', .5, .9, 20),
        ],
      ),
    ),
    StoryTemplate(
      id: 'silver',
      name: 'Silver',
      description: 'A bright, editorial finish',
      design: StoryDesign(
        background: const StoryBackground(
          kind: StoryBackgroundKind.solid,
          color: AppColors.platinum,
          glow: false,
        ),
        layers: [
          _text('brand', 'AEON', .5, .1, 20, color: AppColors.onyx, spacing: 4),
          _text(
            'title',
            'A SESSION\nWELL SPENT.',
            .5,
            .28,
            30,
            width: .94,
            color: AppColors.onyx,
          ),
          _stat(
            'duration',
            StoryStat.duration,
            .5,
            .5,
            36,
            color: AppColors.onyx,
          ),
          _stat('volume', StoryStat.volume, .5, .7, 36, color: AppColors.onyx),
          _text(
            'caption',
            'One workout at a time.',
            .5,
            .91,
            20,
            color: AppColors.onyx,
          ),
        ],
      ),
    ),
    StoryTemplate(
      id: 'minimal',
      name: 'After hours',
      description: 'OLED black with silver numbers',
      design: StoryDesign(
        background: const StoryBackground(
          kind: StoryBackgroundKind.solid,
          color: AppColors.pureBlack,
          glow: false,
        ),
        layers: [
          _text('brand', 'AEON / TRAINING', .5, .13, 18, spacing: 2),
          _stat('duration', StoryStat.duration, .5, .34, 52),
          _stat('sets', StoryStat.sets, .5, .56, 52),
          _stat('volume', StoryStat.volume, .5, .78, 38),
        ],
      ),
    ),
    StoryTemplate(
      id: 'momentum',
      name: 'Momentum',
      description: 'Big encouragement, grounded in your work',
      design: StoryDesign(
        background: const StoryBackground(
          color: AppColors.charcoal,
          color2: AppColors.onyx,
        ),
        layers: [
          _text('brand', 'AEON', .21, .12, 18, width: .3, spacing: 3),
          _text(
            'title',
            'SHOWED UP.\nPUT IN\nTHE WORK.',
            .5,
            .34,
            30,
            width: .94,
            color: AppColors.primary,
            align: TextAlign.left,
          ),
          _stat('duration', StoryStat.duration, .27, .66, 28, width: .4),
          _stat('exercises', StoryStat.exercises, .73, .66, 28, width: .4),
          _text('caption', 'Progress starts here.', .5, .9, 20),
        ],
      ),
    ),
    StoryTemplate(
      id: 'photo',
      name: 'Photo frame',
      description: 'Open space for your photo, totals below',
      design: StoryDesign(
        background: const StoryBackground(glow: false),
        layers: [
          _text('brand', 'AEON', .5, .12, 20, spacing: 4, shadow: true),
          _text(
            'title',
            'Your workout.\nYour progress.',
            .5,
            .32,
            30,
            width: .94,
            shadow: true,
          ),
          _stat(
            'duration',
            StoryStat.duration,
            .26,
            .69,
            26,
            width: .44,
            panel: true,
            label: 'Time',
          ),
          _stat(
            'sets',
            StoryStat.sets,
            .74,
            .69,
            26,
            width: .44,
            panel: true,
            label: 'Sets',
          ),
          _stat('volume', StoryStat.volume, .5, .86, 28, panel: true),
        ],
      ),
    ),
    StoryTemplate(
      id: 'progress',
      name: 'Personal best',
      description: 'Celebrate the records you actually earned',
      design: StoryDesign(
        layers: [
          _text('brand', 'AEON', .5, .1, 20, spacing: 4),
          _text(
            'title',
            'PROGRESS\nADDS UP.',
            .5,
            .29,
            40,
            width: .94,
            color: AppColors.amber,
          ),
          _stat(
            'prs',
            StoryStat.personalRecords,
            .5,
            .56,
            58,
            color: AppColors.amber,
          ),
          _stat('volume', StoryStat.volume, .5, .78, 30),
          _text('caption', 'Every session counts.', .5, .94, 18),
        ],
      ),
    ),
  ]);

  static StoryDesign create(String id, {StoryFormat? format}) {
    final template = all.firstWhere(
      (template) => template.id == id,
      orElse: () => all.first,
    );
    final target = format ?? StoryFormat.story;
    if (target == StoryFormat.story) return template.design;
    // Shorter preset canvases keep the type floor and give every row room.
    // User-authored designs are never adapted by a format switch.
    final factor = target == StoryFormat.square ? .8 : .9;
    final squarePositions = target == StoryFormat.square
        ? switch (template.id) {
            'minimal' => {
              'brand': .09,
              'duration': .31,
              'sets': .56,
              'volume': .81,
            },
            'progress' => {
              'title': .27,
              'prs': .55,
              'volume': .79,
              'caption': .95,
            },
            'photo' => {
              'brand': .10,
              'title': .30,
              'duration': .66,
              'sets': .66,
              'volume': .86,
            },
            _ => <String, double>{},
          }
        : <String, double>{};
    return template.design.copyWith(
      format: target,
      layers: template.design.layers
          .map(
            (layer) => layer.copyWith(
              fontSize: layer.fontSize * factor,
              y: squarePositions[layer.id] ?? layer.y,
            ),
          )
          .toList(),
    );
  }

  static StoryLayer _text(
    String id,
    String text,
    double x,
    double y,
    double size, {
    double width = .84,
    Color color = AppColors.textPrimary,
    double spacing = 0,
    TextAlign align = TextAlign.center,
    bool shadow = false,
  }) => StoryLayer(
    id: id,
    text: text,
    x: x,
    y: y,
    width: width,
    fontSize: size,
    color: color,
    letterSpacing: spacing,
    align: align,
    shadow: shadow,
  );

  static StoryLayer _stat(
    String id,
    StoryStat stat,
    double x,
    double y,
    double size, {
    double width = .84,
    Color color = AppColors.textPrimary,
    bool panel = false,
    String? label,
  }) => StoryLayer(
    id: id,
    stat: stat,
    x: x,
    y: y,
    width: width,
    fontSize: size,
    fontFamily: AppTypography.fontMono,
    color: color,
    panel: panel,
    label: label,
  );
}
