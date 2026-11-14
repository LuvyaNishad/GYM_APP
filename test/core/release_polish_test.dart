import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/core/providers/local_date_provider.dart';
import 'package:leon/core/theme/app_theme.dart';
import 'package:leon/features/exercise_library/screens/exercise_library_screen.dart';
import 'package:leon/features/exercise_library/providers/exercise_library_provider.dart';
import 'package:leon/features/history/screens/history_screen.dart';
import 'package:leon/features/profile/screens/app_support_screen.dart';
import 'package:leon/features/profile/screens/delete_account_screen.dart';
import 'package:leon/services/app_info_service.dart';
import 'package:leon/services/export_file_service.dart';
import 'package:leon/services/hive_service.dart';
import 'package:leon/services/account_deletion_service.dart';
import 'package:leon/services/sync_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../helpers/memory_hive_service.dart';

class _Info extends AppInfoService {
  @override
  Future<Map<String, String>> read() async => {
    'App': 'AEON',
    'Version': '1.0.0',
    'Build': '2006',
    'Platform': 'Android',
    'Device': 'Test device',
  };
}

class _Files extends ExportFileService {
  bool fail = true;
  final reports = <String>[];
  @override
  Future<bool> share(String name, String mime, Uint8List bytes) async {
    reports.add(utf8.decode(bytes));
    if (fail) throw StateError('Share unavailable');
    return false;
  }
}

class _AccountHive extends MemoryHiveService {
  @override
  String? get ownerUserId => '11111111-1111-4111-8111-111111111111';
}

class _Deletion extends AccountDeletionTransport {
  bool missing = true;
  int begins = 0;
  @override
  String? get currentUserId => '11111111-1111-4111-8111-111111111111';
  @override
  Future<void> begin() async {
    begins++;
    if (missing) {
      throw const PostgrestException(message: 'Missing', code: 'PGRST202');
    }
  }

  @override
  Future<void> removePictures(String owner) async =>
      throw const SocketException('Offline');
  @override
  Future<void> complete() async =>
      throw StateError('Must not erase on failure');
  @override
  Future<void> signOut() async =>
      throw StateError('Must not sign out on failure');
}

class _Sync extends SyncService {
  int resumed = 0;
  @override
  SyncState build() => const SyncState(pendingCount: 3);
  @override
  Future<void> pauseForAccountDeletion() async {}
  @override
  void resumeAfterUnstartedDeletion() => resumed++;
}

Future<void> _reveal(
  WidgetTester tester,
  Finder finder, {
  bool up = false,
}) async {
  await tester.scrollUntilVisible(
    finder,
    up ? -250 : 250,
    scrollable: find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first,
    maxScrolls: 40,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    for (final family in ['Outfit', 'JetBrainsMono']) {
      final loader = FontLoader(family);
      for (final weight in ['Regular', 'Medium', 'Bold']) {
        loader.addFont(rootBundle.load('assets/fonts/$family-$weight.ttf'));
      }
      await loader.load();
    }
  });
  for (final width in [320.0, 390.0, 1280.0]) {
    for (final entry in <String, Widget>{
      'history': const HistoryScreen(),
      'library': const ExerciseLibraryScreen(),
      'about': const AppSupportScreen(),
      'privacy': const PrivacyScreen(),
      'report': const AppSupportScreen(report: true),
      'delete': const DeleteAccountScreen(),
    }.entries) {
      testWidgets(
        '${entry.key} at ${width.toInt()} keeps text and controls reachable',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          final container = ProviderContainer(
            overrides: [
              hiveServiceProvider.overrideWithValue(MemoryHiveService()),
              localDateProvider.overrideWithValue(DateTime(2026, 9, 15)),
              appInfoServiceProvider.overrideWithValue(_Info()),
            ],
          );
          if (entry.key == 'library') {
            // Isolate work needs real async time; pumpAndSettle only drives frames.
            await tester.runAsync(
              () => container.read(exerciseRepositoryProvider).loadCatalog(),
            );
            expect(
              container.read(exerciseRepositoryProvider).allExercises.length,
              233,
            );
          }
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: RepaintBoundary(
                key: boundary,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.dark,
                  home: entry.value,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(width == 320 ? 2 : 1),
                      disableAnimations: true,
                    ),
                    child: child!,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: entry.key);
          if (entry.key == 'history') {
            final heading = find.text('SEPTEMBER');
            expect(heading, findsOneWidget);
            expect(
              tester.renderObject<RenderParagraph>(heading).didExceedMaxLines,
              isFalse,
            );
          }
          if (entry.key == 'library') {
            expect(
              tester
                  .renderObject<RenderParagraph>(find.text('EXERCISE LIBRARY'))
                  .didExceedMaxLines,
              isFalse,
            );
            expect(find.text('CUSTOM').hitTestable(), findsOneWidget);
          }
          if (const bool.fromEnvironment('CAPTURE_RELEASE')) {
            await tester.runAsync(() async {
              await Directory('build/release_polish').create(recursive: true);
              final picture =
                  await (boundary.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage(pixelRatio: 1);
              final bytes = await picture.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                'build/release_polish/${entry.key}_${width.toInt()}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              picture.dispose();
            });
          }
          await tester.pumpWidget(const SizedBox());
          container.dispose();
        },
      );
    }
  }
  testWidgets(
    'problem report retains description on failure and shares only reviewed diagnostics',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final files = _Files();
      final container = ProviderContainer(
        overrides: [
          appInfoServiceProvider.overrideWithValue(_Info()),
          exportFileServiceProvider.overrideWithValue(files),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const AppSupportScreen(report: true),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                viewInsets: const EdgeInsets.only(bottom: 300),
              ),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _reveal(tester, find.byType(TextField));
      await tester.enterText(
        find.byType(TextField),
        'The calendar header clipped.',
      );
      final description = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      await _reveal(tester, find.text('Share report'));
      expect(find.text('Share report').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Share report'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not share. Try again or copy the report.'),
        findsOneWidget,
      );
      expect(description.text, 'The calendar header clipped.');
      expect(files.reports.single, contains('Build: 2006'));
      await _reveal(tester, find.byType(CheckboxListTile), up: true);
      await tester.tap(find.byType(CheckboxListTile));
      files.fail = false;
      await _reveal(tester, find.text('Share report'));
      await tester.tap(find.text('Share report'));
      await tester.pumpAndSettle();
      expect(files.reports.last, isNot(contains('Device:')));
      expect(
        find.text('Sharing cancelled. Your report is still here.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    },
  );
  testWidgets(
    'deletion confirmation and pending retry stay reachable above keyboard',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final hive = _AccountHive();
      final remote = _Deletion();
      final sync = _Sync();
      final container = ProviderContainer(
        overrides: [
          hiveServiceProvider.overrideWithValue(hive),
          accountDeletionServiceProvider.overrideWithValue(
            AccountDeletionService(remote),
          ),
          syncServiceProvider.overrideWith(() => sync),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const DeleteAccountScreen(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                viewInsets: const EdgeInsets.only(bottom: 300),
              ),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _reveal(tester, find.byType(FilledButton));
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await _reveal(tester, find.byType(TextField), up: true);
      await tester.enterText(find.byType(TextField), 'DELETE');
      await tester.pump();
      await _reveal(tester, find.text('Delete account permanently'));
      expect(
        find.text('Delete account permanently').hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.text('Delete account permanently'));
      await tester.pumpAndSettle();
      expect(sync.resumed, 1);
      expect(find.textContaining('Deletion could not start.'), findsOneWidget);
      expect(hive.getSetting<bool>(AccountDeletionService.pendingKey), isNull);
      remote.missing = false;
      await _reveal(tester, find.text('Delete account permanently'));
      await tester.tap(find.text('Delete account permanently'));
      await tester.pumpAndSettle();
      expect(hive.getSetting<bool>(AccountDeletionService.pendingKey), isTrue);
      expect(find.byType(TextField), findsNothing);
      await _reveal(tester, find.text('Retry deletion'));
      expect(find.text('Retry deletion').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Retry deletion'));
      await tester.pumpAndSettle();
      expect(remote.begins, 3);
      expect(sync.resumed, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
    },
  );
  test('all catalog alternatives resolve to another unique exercise', () async {
    final catalog =
        jsonDecode(
              await rootBundle.loadString('assets/data/exercise_catalog.json'),
            )
            as List;
    final ids = catalog.map((e) => e['id'] as String).toSet();
    expect(ids.length, catalog.length);
    for (final entry in catalog) {
      for (final alternative in entry['alternatives'] as List? ?? []) {
        expect(ids, contains(alternative), reason: '${entry['id']}');
        expect(alternative, isNot(entry['id']));
      }
    }
  });
}
