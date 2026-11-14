import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/theme/app_colors.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/workout_story/models/story_design.dart';
import 'package:leon/features/workout_story/widgets/story_controls.dart';

Widget _host(Widget child, {double textScale = 1, double keyboard = 0}) =>
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          viewInsets: EdgeInsets.only(bottom: keyboard),
          disableAnimations: true,
        ),
        child: child!,
      ),
    );

void main() {
  testWidgets('invalid custom color retains input and last accepted color', (
    tester,
  ) async {
    final changes = <Color>[];
    await tester.pumpWidget(
      _host(
        StoryColorControl(
          label: 'Text color',
          value: AppColors.textPrimary,
          onChanged: changes.add,
        ),
      ),
    );
    final field = find.byKey(const ValueKey('story-color-Text color'));
    await tester.enterText(field, 'GG1200');
    await tester.pump();
    expect(changes, isEmpty);
    expect(find.text('Enter 6 or 8 hex digits.'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, 'GG1200');
    await tester.enterText(field, '1266AB');
    await tester.pump();
    expect(changes.single.toARGB32(), 0xff1266ab);
    expect(find.text('Enter 6 or 8 hex digits.'), findsNothing);
    await tester.enterText(field, '#801266AB');
    await tester.pump();
    expect(changes.last.toARGB32(), 0x801266ab);
    expect(tester.takeException(), isNull);
  });

  testWidgets('caption updates preserve cursor and the rest of the design', (
    tester,
  ) async {
    var layer = const StoryLayer(
      id: 'caption',
      text: 'Great workout',
      x: .23,
      rotation: .3,
    );
    late StateSetter update;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return StoryStyleControls(
              layer: layer,
              onChanged: (value) => setState(() => layer = value),
            );
          },
        ),
      ),
    );
    final field = find.byKey(const ValueKey('story-custom-text'));
    await tester.enterText(field, 'Great workout today');
    await tester.pump();
    final controller = tester.widget<TextField>(field).controller!;
    controller.selection = const TextSelection.collapsed(offset: 6);
    update(() => layer = layer.copyWith(color: AppColors.primary));
    await tester.pump();
    expect(controller.selection.extentOffset, 6);
    expect(layer.text, 'Great workout today');
    expect(layer.x, .23);
    expect(layer.rotation, .3);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'label changes retain stat binding and grouped slider callbacks',
    (tester) async {
      var layer = const StoryLayer(id: 'sets', stat: StoryStat.sets);
      var starts = 0, ends = 0;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => StoryStyleControls(
              layer: layer,
              onChanged: (value) => setState(() => layer = value),
              onChangeStart: () => starts++,
              onChangeEnd: () => ends++,
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('story-stat-label'));
      await tester.enterText(field, 'Sets completed');
      await tester.pump();
      expect(layer.stat, StoryStat.sets);
      expect(layer.label, 'Sets completed');
      final slider = find.byType(Slider).first;
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      final beforeStarts = starts, beforeEnds = ends;
      final oldSize = layer.fontSize;
      await tester.drag(slider, const Offset(60, 0));
      await tester.pump();
      expect(starts, beforeStarts + 1);
      expect(ends, beforeEnds + 1);
      expect(layer.fontSize, isNot(oldSize));
      expect(layer.stat, StoryStat.sets);
      expect(layer.label, 'Sets completed');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'font changes keep a supported weight and its slider uses real faces',
    (tester) async {
      var layer = const StoryLayer(
        id: 'caption',
        text: 'A strong session',
        fontWeight: 900,
        x: .23,
        rotation: .3,
      );
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, update) => StoryStyleControls(
              layer: layer,
              onChanged: (next) => update(() => layer = next),
            ),
          ),
        ),
      );
      final font = find.text('Chakra Petch');
      await tester.ensureVisible(font);
      await tester.pumpAndSettle();
      await tester.tap(font);
      await tester.pump();
      expect(layer.fontFamily, 'ChakraPetch');
      expect(layer.fontWeight, 700);
      expect(layer.x, .23);
      expect(layer.rotation, .3);
      final weightSlider = find.byType(Slider).at(1);
      await tester.ensureVisible(weightSlider);
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(weightSlider).divisions, 1);
      await tester.drag(weightSlider, const Offset(-300, 0));
      await tester.pump();
      expect(layer.fontWeight, 400);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('photo import cancellation keeps background and previous photo', (
    tester,
  ) async {
    var background = const StoryBackground(
      kind: StoryBackgroundKind.photo,
      photoId: 'photo_1',
      focalX: .3,
      zoom: 2,
    );
    var gallery = 0, files = 0;
    final changes = <StoryBackground>[];
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) => StoryBackgroundControls(
            background: background,
            onChanged: (value) => setState(() {
              background = value;
              changes.add(value);
            }),
            onImportGallery: () => gallery++,
            onImportFile: () => files++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Choose photo'));
    await tester.tap(find.text('From files'));
    await tester.pump();
    expect(gallery, 1);
    expect(files, 1);
    expect(changes, isEmpty);
    expect(background.photoId, 'photo_1');
    expect(background.zoom, 2);
    await tester.tap(find.text('Solid'));
    await tester.pump();
    expect(background.kind, StoryBackgroundKind.solid);
    expect(background.photoId, 'photo_1');
    await tester.tap(find.text('Use previous photo'));
    await tester.pump();
    expect(background.kind, StoryBackgroundKind.photo);
    expect(background.focalX, .3);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'style controls remain reachable at 320 and 200 percent text with keyboard',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _host(
          StoryStyleControls(
            layer: const StoryLayer(
              id: 'caption',
              text: 'A full workout caption',
            ),
            onChanged: (_) {},
          ),
          textScale: 2,
          keyboard: 300,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final field = find.byKey(const ValueKey('story-custom-text'));
      expect(field.hitTestable(), findsOneWidget);
      final rotation = find.text('Rotation');
      await tester.scrollUntilVisible(
        rotation,
        300,
        scrollable: find
            .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
        maxScrolls: 40,
      );
      await tester.pumpAndSettle();
      expect(rotation.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
