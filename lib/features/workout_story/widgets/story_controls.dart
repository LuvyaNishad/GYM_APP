import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../dashboard/widgets/bento_edge_glow.dart';
import '../models/story_design.dart';

/// Controls edit presentation only; a bound workout value remains unchanged.
class StoryStyleControls extends StatefulWidget {
  const StoryStyleControls({
    super.key,
    required this.layer,
    required this.onChanged,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final StoryLayer layer;
  final ValueChanged<StoryLayer> onChanged;
  final VoidCallback? onChangeStart, onChangeEnd;

  @override
  State<StoryStyleControls> createState() => _StoryStyleControlsState();
}

class _StoryStyleControlsState extends State<StoryStyleControls> {
  late final TextEditingController _text;
  late final TextEditingController _label;
  final _textFocus = FocusNode();
  final _labelFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.layer.text);
    _label = TextEditingController(text: widget.layer.label ?? '');
    _textFocus.addListener(_textFocusChanged);
    _labelFocus.addListener(_labelFocusChanged);
  }

  void _textFocusChanged() => _changeFocus(_textFocus.hasFocus);
  void _labelFocusChanged() => _changeFocus(_labelFocus.hasFocus);
  void _changeFocus(bool focused) {
    if (focused) {
      widget.onChangeStart?.call();
    } else {
      widget.onChangeEnd?.call();
    }
  }

  @override
  void didUpdateWidget(covariant StoryStyleControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController(_text, widget.layer.text);
    _syncController(_label, widget.layer.label ?? '');
  }

  void _syncController(TextEditingController controller, String value) {
    if (controller.text == value) return;
    final offset = controller.selection.extentOffset.clamp(0, value.length);
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: offset),
    );
  }

  @override
  void dispose() {
    _textFocus.removeListener(_textFocusChanged);
    _labelFocus.removeListener(_labelFocusChanged);
    _textFocus.dispose();
    _labelFocus.dispose();
    _text.dispose();
    _label.dispose();
    super.dispose();
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> changed, {
    String? valueLabel,
    int? divisions,
  }) => _StorySlider(
    label: label,
    value: value,
    min: min,
    max: max,
    onChanged: changed,
    valueLabel: valueLabel,
    divisions: divisions,
    onChangeStart: widget.onChangeStart,
    onChangeEnd: widget.onChangeEnd,
  );

  @override
  Widget build(BuildContext context) {
    final layer = widget.layer;
    final weights = _fontWeights(layer.fontFamily);
    final weightIndex = weights.indexOf(
      _nearestFontWeight(layer.fontFamily, layer.fontWeight),
    );
    void change(StoryLayer next) => widget.onChanged(next);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ControlSection(
          title: layer.stat == null ? 'Text' : layer.stat!.label,
          children: [
            if (layer.stat == null)
              TextField(
                key: const ValueKey('story-custom-text'),
                controller: _text,
                focusNode: _textFocus,
                minLines: 1,
                maxLines: 5,
                maxLength: 500,
                style: AppTypography.bodyMedium,
                decoration: const InputDecoration(labelText: 'Your text'),
                onChanged: (value) => change(layer.copyWith(text: value)),
              )
            else ...[
              TextField(
                key: const ValueKey('story-stat-label'),
                controller: _label,
                focusNode: _labelFocus,
                maxLength: 80,
                style: AppTypography.bodyMedium,
                decoration: InputDecoration(
                  labelText: 'Custom label',
                  hintText: layer.stat!.label,
                ),
                onChanged: (value) => change(
                  layer.copyWith(label: value, clearLabel: value.isEmpty),
                ),
              ),
              _StorySwitch(
                title: 'Show label',
                value: layer.showLabel,
                onChanged: (value) => change(layer.copyWith(showLabel: value)),
              ),
              if (layer.stat == StoryStat.exerciseSummary) ...[
                _StorySwitch(
                  title: 'Include weights',
                  value: layer.includeWeights,
                  onChanged: (value) =>
                      change(layer.copyWith(includeWeights: value)),
                ),
                _StorySwitch(
                  title: 'Include reps',
                  value: layer.includeReps,
                  onChanged: (value) =>
                      change(layer.copyWith(includeReps: value)),
                ),
              ],
            ],
            _StorySwitch(
              title: 'Show element',
              value: layer.visible,
              onChanged: (value) => change(layer.copyWith(visible: value)),
            ),
          ],
        ),
        _ControlSection(
          title: 'Font',
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final family in StoryFonts.families)
                  ChoiceChip(
                    label: Text(_fontLabel(family)),
                    selected: layer.fontFamily == family,
                    onSelected: (_) => change(
                      layer.copyWith(
                        fontFamily: family,
                        fontWeight: _nearestFontWeight(
                          family,
                          layer.fontWeight,
                        ),
                      ),
                    ),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _slider(
              'Font size',
              layer.fontSize,
              18,
              140,
              (value) => change(layer.copyWith(fontSize: value)),
              valueLabel: layer.fontSize.round().toString(),
              divisions: 122,
            ),
            _slider(
              'Weight',
              weightIndex.toDouble(),
              0,
              (weights.length - 1).toDouble(),
              (value) =>
                  change(layer.copyWith(fontWeight: weights[value.round()])),
              valueLabel: _weightLabel(weights[weightIndex]),
              divisions: weights.length - 1,
            ),
            _StorySwitch(
              title: 'Italic',
              value: layer.italic,
              onChanged: (value) => change(layer.copyWith(italic: value)),
            ),
            Text('Alignment', style: AppTypography.bodyMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final alignment in [
                  TextAlign.left,
                  TextAlign.center,
                  TextAlign.right,
                ])
                  ChoiceChip(
                    label: Text(switch (alignment) {
                      TextAlign.left => 'Left',
                      TextAlign.right => 'Right',
                      _ => 'Center',
                    }),
                    selected: layer.align == alignment,
                    onSelected: (_) => change(layer.copyWith(align: alignment)),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _slider(
              'Letter spacing',
              layer.letterSpacing,
              -2,
              12,
              (value) => change(layer.copyWith(letterSpacing: value)),
              valueLabel: layer.letterSpacing.toStringAsFixed(1),
              divisions: 140,
            ),
            _slider(
              'Line spacing',
              layer.lineHeight,
              .8,
              2.5,
              (value) => change(layer.copyWith(lineHeight: value)),
              valueLabel: layer.lineHeight.toStringAsFixed(2),
              divisions: 170,
            ),
          ],
        ),
        _ControlSection(
          title: 'Appearance',
          children: [
            StoryColorControl(
              label: 'Text color',
              value: layer.color,
              onChanged: (value) => change(layer.copyWith(color: value)),
            ),
            _slider(
              'Opacity',
              layer.opacity,
              0,
              1,
              (value) => change(layer.copyWith(opacity: value)),
              valueLabel: '${(layer.opacity * 100).round()}%',
              divisions: 100,
            ),
            _StorySwitch(
              title: 'Shadow',
              value: layer.shadow,
              onChanged: (value) => change(layer.copyWith(shadow: value)),
            ),
            _StorySwitch(
              title: 'Outline',
              value: layer.outline,
              onChanged: (value) => change(layer.copyWith(outline: value)),
            ),
            _StorySwitch(
              title: 'Background panel',
              value: layer.panel,
              onChanged: (value) => change(layer.copyWith(panel: value)),
            ),
            if (layer.panel)
              StoryColorControl(
                label: 'Panel color',
                value: layer.panelColor,
                onChanged: (value) => change(layer.copyWith(panelColor: value)),
              ),
          ],
        ),
        _ControlSection(
          title: 'Position and size',
          children: [
            _slider(
              'Horizontal position',
              layer.x,
              0,
              1,
              (value) => change(layer.copyWith(x: value)),
              valueLabel: '${(layer.x * 100).round()}%',
              divisions: 100,
            ),
            _slider(
              'Vertical position',
              layer.y,
              0,
              1,
              (value) => change(layer.copyWith(y: value)),
              valueLabel: '${(layer.y * 100).round()}%',
              divisions: 100,
            ),
            _slider(
              'Text width',
              layer.width,
              .12,
              1,
              (value) => change(layer.copyWith(width: value)),
              valueLabel: '${(layer.width * 100).round()}%',
              divisions: 88,
            ),
            _slider(
              'Rotation',
              layer.rotation,
              -math.pi * 2,
              math.pi * 2,
              (value) => change(layer.copyWith(rotation: value)),
              valueLabel: '${(layer.rotation * 180 / math.pi).round()}°',
              divisions: 720,
            ),
          ],
        ),
      ],
    );
  }
}

class StoryBackgroundControls extends StatelessWidget {
  const StoryBackgroundControls({
    super.key,
    required this.background,
    required this.onChanged,
    required this.onImportGallery,
    required this.onImportFile,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final StoryBackground background;
  final ValueChanged<StoryBackground> onChanged;
  final VoidCallback onImportGallery, onImportFile;
  final VoidCallback? onChangeStart, onChangeEnd;

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> changed, {
    String? valueLabel,
    int? divisions,
  }) => _StorySlider(
    label: label,
    value: value,
    min: min,
    max: max,
    onChanged: changed,
    valueLabel: valueLabel,
    divisions: divisions,
    onChangeStart: onChangeStart,
    onChangeEnd: onChangeEnd,
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _ControlSection(
        title: 'Background',
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kind in [
                StoryBackgroundKind.solid,
                StoryBackgroundKind.gradient,
              ])
                ChoiceChip(
                  label: Text(
                    kind == StoryBackgroundKind.solid ? 'Solid' : 'Gradient',
                  ),
                  selected: background.kind == kind,
                  onSelected: (_) => onChanged(background.copyWith(kind: kind)),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onImportGallery,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Choose photo'),
              ),
              OutlinedButton.icon(
                onPressed: onImportFile,
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('From files'),
              ),
              if (background.photoId != null &&
                  background.kind != StoryBackgroundKind.photo)
                OutlinedButton.icon(
                  onPressed: () => onChanged(
                    background.copyWith(kind: StoryBackgroundKind.photo),
                  ),
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Use previous photo'),
                ),
            ],
          ),
          if (background.kind != StoryBackgroundKind.photo) ...[
            const SizedBox(height: 16),
            StoryColorControl(
              label: background.kind == StoryBackgroundKind.gradient
                  ? 'First color'
                  : 'Background color',
              value: background.color,
              onChanged: (value) =>
                  onChanged(background.copyWith(color: value)),
            ),
            if (background.kind == StoryBackgroundKind.gradient)
              StoryColorControl(
                label: 'Second color',
                value: background.color2,
                onChanged: (value) =>
                    onChanged(background.copyWith(color2: value)),
              ),
          ],
          _StorySwitch(
            title: 'Soft glow',
            value: background.glow,
            onChanged: (value) => onChanged(background.copyWith(glow: value)),
          ),
        ],
      ),
      if (background.kind == StoryBackgroundKind.photo)
        _ControlSection(
          title: 'Photo adjustments',
          children: [
            _slider(
              'Zoom',
              background.zoom,
              1,
              5,
              (value) => onChanged(background.copyWith(zoom: value)),
              valueLabel: '${background.zoom.toStringAsFixed(2)}×',
              divisions: 400,
            ),
            _slider(
              'Horizontal crop',
              background.focalX,
              0,
              1,
              (value) => onChanged(background.copyWith(focalX: value)),
              valueLabel: '${(background.focalX * 100).round()}%',
              divisions: 100,
            ),
            _slider(
              'Vertical crop',
              background.focalY,
              0,
              1,
              (value) => onChanged(background.copyWith(focalY: value)),
              valueLabel: '${(background.focalY * 100).round()}%',
              divisions: 100,
            ),
            _slider(
              'Brightness',
              background.brightness,
              0,
              2,
              (value) => onChanged(background.copyWith(brightness: value)),
              valueLabel: '${(background.brightness * 100).round()}%',
              divisions: 200,
            ),
            _slider(
              'Blur',
              background.blur,
              0,
              20,
              (value) => onChanged(background.copyWith(blur: value)),
              valueLabel: background.blur.toStringAsFixed(1),
              divisions: 200,
            ),
            _slider(
              'Dark overlay',
              background.overlay,
              0,
              1,
              (value) => onChanged(background.copyWith(overlay: value)),
              valueLabel: '${(background.overlay * 100).round()}%',
              divisions: 100,
            ),
            OutlinedButton(
              onPressed: () => onChanged(
                background.copyWith(
                  focalX: .5,
                  focalY: .5,
                  zoom: 1,
                  brightness: 1,
                  blur: 0,
                  overlay: .25,
                ),
              ),
              child: const Text('Reset photo adjustments'),
            ),
          ],
        ),
    ],
  );
}

/// Supports arbitrary RGB/ARGB colors while keeping incomplete edits intact.
class StoryColorControl extends StatefulWidget {
  const StoryColorControl({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final Color value;
  final ValueChanged<Color> onChanged;

  @override
  State<StoryColorControl> createState() => _StoryColorControlState();
}

class _StoryColorControlState extends State<StoryColorControl> {
  late final TextEditingController _hex;
  final _focus = FocusNode();
  String? _error;
  static const _palette = [
    AppColors.textPrimary,
    AppColors.primary,
    AppColors.platinum,
    AppColors.background,
    AppColors.warning,
    AppColors.activitySteps,
    AppColors.activityCalories,
    AppColors.activityWater,
    AppColors.activitySleep,
    AppColors.activityMissed,
  ];

  String _format(Color color) =>
      color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();

  @override
  void initState() {
    super.initState();
    _hex = TextEditingController(text: _format(widget.value));
  }

  @override
  void didUpdateWidget(covariant StoryColorControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focus.hasFocus && _error == null) {
      _hex.text = _format(widget.value);
    }
  }

  void _edit(String input) {
    final text = input.trim().replaceFirst(RegExp(r'^#'), '');
    if (!RegExp(r'^(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(text)) {
      setState(() => _error = 'Enter 6 or 8 hex digits.');
      return;
    }
    setState(() => _error = null);
    final number = int.parse(text, radix: 16);
    widget.onChanged(Color(text.length == 6 ? number | 0xff000000 : number));
  }

  void _select(Color color) {
    _focus.unfocus();
    _hex.text = _format(color);
    setState(() => _error = null);
    widget.onChanged(color);
  }

  @override
  void dispose() {
    _hex.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: AppTypography.bodyMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final color in _palette)
              Semantics(
                selected: widget.value == color,
                label: '${widget.label} ${_format(color)}',
                button: true,
                child: Tooltip(
                  message: '#${_format(color)}',
                  child: InkWell(
                    onTap: () => _select(color),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: widget.value == color
                              ? AppColors.primary
                              : AppColors.textMuted,
                          width: widget.value == color ? 2 : 1,
                        ),
                      ),
                      child: widget.value == color
                          ? Icon(
                              Icons.check_rounded,
                              color: color.computeLuminance() > .4
                                  ? AppColors.onPrimary
                                  : AppColors.textPrimary,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          key: ValueKey('story-color-${widget.label}'),
          controller: _hex,
          focusNode: _focus,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          style: AppTypography.bodyMedium,
          decoration: InputDecoration(
            labelText: 'Custom ${widget.label.toLowerCase()}',
            helperText: 'RGB: RRGGBB · ARGB: AARRGGBB',
            helperMaxLines: 2,
            errorText: _error,
            errorMaxLines: 2,
            prefixText: '#',
          ),
          onChanged: _edit,
          onSubmitted: _edit,
        ),
      ],
    ),
  );
}

class _ControlSection extends StatelessWidget {
  const _ControlSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: GlassCard(
      blur: true,
      sharedBackdrop: true,
      padding: const EdgeInsets.all(16),
      surfacePainter: MediaQuery.highContrastOf(context)
          ? null
          : const BentoEdgeGlowPainter(
              placement: BentoGlowPlacement.bottomCenter,
              color: AppColors.primary,
              preserveColor: true,
              intensity: .12,
              maxGlowHeight: 96,
              drawRim: false,
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppTypography.headlineSmall),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );
}

class _StorySwitch extends StatelessWidget {
  const _StorySwitch({
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title, style: AppTypography.bodyMedium),
    value: value,
    onChanged: onChanged,
  );
}

class _StorySlider extends StatelessWidget {
  const _StorySlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.valueLabel,
    this.divisions,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final String label;
  final double value, min, max;
  final String? valueLabel;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final VoidCallback? onChangeStart, onChangeEnd;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 4,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(label, style: AppTypography.bodyMedium),
          Text(
            valueLabel ?? value.toStringAsFixed(1),
            style: AppTypography.monoSmall,
          ),
        ],
      ),
      Semantics(
        label: label,
        child: Slider(
          semanticFormatterCallback: (_) =>
              valueLabel ?? value.toStringAsFixed(1),
          label: valueLabel ?? value.toStringAsFixed(1),
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
          onChangeStart: (_) => onChangeStart?.call(),
          onChangeEnd: (_) => onChangeEnd?.call(),
        ),
      ),
    ],
  );
}

String _fontLabel(String family) => switch (family) {
  'JetBrainsMono' => 'JetBrains Mono',
  'SpaceGrotesk' => 'Space Grotesk',
  'PlusJakartaSans' => 'Plus Jakarta Sans',
  'ChakraPetch' => 'Chakra Petch',
  _ => family,
};

String _weightLabel(int weight) => switch (weight) {
  100 => 'Thin',
  200 => 'Extra light',
  300 => 'Light',
  400 => 'Regular',
  500 => 'Medium',
  600 => 'Semibold',
  700 => 'Bold',
  800 => 'Extra bold',
  900 => 'Black',
  _ => weight.toString(),
};

List<int> _fontWeights(String family) => switch (family) {
  'JetBrainsMono' => const [100, 200, 300, 400, 500, 600, 700, 800],
  'ChakraPetch' => const [400, 700],
  'SpaceGrotesk' => const [300, 400, 500, 600, 700],
  'PlusJakartaSans' => const [200, 300, 400, 500, 600, 700, 800],
  _ => const [100, 200, 300, 400, 500, 600, 700, 800, 900],
};

int _nearestFontWeight(String family, int weight) => _fontWeights(
  family,
).reduce((a, b) => (a - weight).abs() < (b - weight).abs() ? a : b);
