import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/widgets/app_startup.dart';

void main() {
  testWidgets('slow initialization settles without exposing app data', (
    tester,
  ) async {
    final initialization = Completer<void>();
    var destinationBuilds = 0, readyCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AppStartup(
          initialize: () => initialization.future,
          onReady: () => readyCalls++,
          failureBuilder: (_) => const Text('Cannot open data'),
          child: Builder(
            builder: (_) {
              destinationBuilds++;
              return const Text('Saved workouts');
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(destinationBuilds, 0);
    expect(find.byType(LaunchLogo), findsOneWidget);
    initialization.complete();
    await tester.pump();
    await tester.pump();
    expect(destinationBuilds, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump();
    expect(find.byType(LaunchLogo), findsNothing);
    expect(readyCalls, 1);
  });

  testWidgets('reduced motion during reveal finishes once without waiting', (
    tester,
  ) async {
    var ready = false, reduced = false, finished = 0;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, setState) {
            update = setState;
            return MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: LaunchLogo(ready: ready, onFinished: () => finished++),
            );
          },
        ),
      ),
    );
    update(() => ready = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(finished, 0);
    update(() => reduced = true);
    await tester.pump();
    await tester.pump();
    expect(finished, 1);
    update(() => ready = true);
    await tester.pump(const Duration(seconds: 1));
    expect(finished, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'withdrawn readiness cancels reveal and permits a later ready app',
    (tester) async {
      var ready = false, finished = 0;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (_, setState) {
              update = setState;
              return LaunchLogo(ready: ready, onFinished: () => finished++);
            },
          ),
        ),
      );
      update(() => ready = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      update(() => ready = false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(finished, 0);
      update(() => ready = true);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();
      expect(finished, 1);
    },
  );

  testWidgets('dispose cancels pending reveal callbacks', (tester) async {
    var finished = 0;
    await tester.pumpWidget(
      MaterialApp(home: LaunchLogo(ready: true, onFinished: () => finished++)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(finished, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reveal opens only the centre before reaching the viewport edges',
    (tester) async {
      tester.view.physicalSize = const Size(200, 200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      var ready = false;
      late StateSetter update;
      const appColor = Color(0xFF00CC66);
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: boundary,
            child: StatefulBuilder(
              builder: (_, setState) {
                update = setState;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: appColor),
                    LaunchLogo(ready: ready, onFinished: () {}),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/images/aeon_logo_static.png'),
          tester.element(find.byType(LaunchLogo)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      update(() => ready = true);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 330));
      await tester.runAsync(() async {
        final image =
            await (boundary.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final pixels = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        Color pixel(int x, int y) {
          final offset = (y * image.width + x) * 4;
          return Color.fromARGB(
            pixels!.getUint8(offset + 3),
            pixels.getUint8(offset),
            pixels.getUint8(offset + 1),
            pixels.getUint8(offset + 2),
          );
        }

        expect(pixel(100, 100), appColor);
        expect(pixel(4, 4), isNot(appColor));
        expect(pixel(195, 195), isNot(appColor));
        expect(pixel(100, 4), isNot(appColor));
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
