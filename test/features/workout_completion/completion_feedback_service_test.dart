import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leon/features/workout_completion/services/completion_feedback_service.dart';

class _Transport implements CompletionCueTransport {
  final List<({String cue, bool sound, bool vibrate, double intensity})> plays =
      [];
  int stops = 0;
  Completer<void>? nextStop;
  Object? failure;

  @override
  Future<void> play({
    required String cue,
    required bool sound,
    required bool vibrate,
    required double intensity,
  }) async {
    plays.add((cue: cue, sound: sound, vibrate: vibrate, intensity: intensity));
    if (failure != null) throw failure!;
  }

  @override
  Future<void> stop() async {
    ++stops;
    final pending = nextStop;
    nextStop = null;
    if (pending != null) await pending.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'only confirmed saved workouts trigger feedback, and only once',
    () async {
      final transport = _Transport();
      final service = CompletionFeedbackService(
        soundEnabled: () => true,
        hapticsEnabled: () => true,
        transport: transport,
        observeLifecycle: false,
      );
      addTearDown(service.dispose);

      await service.celebrate(workoutId: 'saved', confirmedSaved: false);
      await service.celebrate(workoutId: '', confirmedSaved: true);
      expect(transport.plays, isEmpty);
      await service.celebrate(workoutId: 'saved', confirmedSaved: true);
      await service.celebrate(workoutId: 'saved', confirmedSaved: true);
      expect(transport.plays, hasLength(1));
      expect(transport.plays.single.cue, 'workout_complete');
      expect(transport.stops, 1);
    },
  );

  test(
    'reads sound and haptics separately at cue time; muted never replays',
    () async {
      var sound = false;
      var haptics = false;
      final transport = _Transport();
      final service = CompletionFeedbackService(
        soundEnabled: () => sound,
        hapticsEnabled: () => haptics,
        transport: transport,
        observeLifecycle: false,
      );
      addTearDown(service.dispose);

      await service.celebrate(workoutId: 'muted', confirmedSaved: true);
      sound = true;
      await service.celebrate(workoutId: 'muted', confirmedSaved: true);
      expect(transport.plays, isEmpty);
      await service.celebrate(workoutId: 'sound', confirmedSaved: true);
      expect(transport.plays.last.sound, isTrue);
      expect(transport.plays.last.vibrate, isFalse);
      sound = false;
      haptics = true;
      await service.celebrate(workoutId: 'haptics', confirmedSaved: true);
      expect(transport.plays.last.sound, isFalse);
      expect(transport.plays.last.vibrate, isTrue);
    },
  );

  test('PR or a newly earned badge selects one richer cue', () async {
    final transport = _Transport();
    final service = CompletionFeedbackService(
      soundEnabled: () => true,
      hapticsEnabled: () => true,
      transport: transport,
      observeLifecycle: false,
    );
    addTearDown(service.dispose);
    await service.celebrate(
      workoutId: 'pr',
      confirmedSaved: true,
      hasPersonalRecords: true,
      hasNewAchievements: true,
    );
    await service.celebrate(
      workoutId: 'badge',
      confirmedSaved: true,
      hasNewAchievements: true,
    );
    expect(transport.plays.map((play) => play.cue), [
      'personal_best',
      'personal_best',
    ]);
    expect(transport.plays.every((play) => play.intensity <= 1), isTrue);
  });

  test('a route stop cancels playback still waiting to start', () async {
    final transport = _Transport();
    final gate = Completer<void>();
    transport.nextStop = gate;
    final service = CompletionFeedbackService(
      soundEnabled: () => true,
      hapticsEnabled: () => true,
      transport: transport,
      observeLifecycle: false,
    );
    addTearDown(service.dispose);
    final pending = service.celebrate(workoutId: 'saved', confirmedSaved: true);
    await service.stop();
    gate.complete();
    await pending;
    expect(transport.plays, isEmpty);
    await service.celebrate(workoutId: 'saved', confirmedSaved: true);
    expect(transport.plays, isEmpty);
  });

  test(
    'background interruption stops cues; resume and disposal do not replay',
    () async {
      final transport = _Transport();
      final service = CompletionFeedbackService(
        soundEnabled: () => true,
        hapticsEnabled: () => true,
        transport: transport,
        observeLifecycle: false,
      );
      await service.celebrate(workoutId: 'saved', confirmedSaved: true);
      service.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await service.celebrate(workoutId: 'background', confirmedSaved: true);
      expect(transport.plays, hasLength(1));
      expect(transport.stops, 2);
      service.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await service.celebrate(workoutId: 'saved', confirmedSaved: true);
      expect(transport.plays, hasLength(1));
      service.dispose();
      service.dispose();
      await service.celebrate(workoutId: 'disposed', confirmedSaved: true);
      expect(transport.plays, hasLength(1));
      expect(transport.stops, 3);
    },
  );

  test(
    'newer feedback cancels a queued older sound instead of overlapping',
    () async {
      final transport = _Transport();
      final gate = Completer<void>();
      transport.nextStop = gate;
      final service = CompletionFeedbackService(
        soundEnabled: () => true,
        hapticsEnabled: () => false,
        transport: transport,
        observeLifecycle: false,
      );
      addTearDown(service.dispose);
      final older = service.celebrate(workoutId: 'older', confirmedSaved: true);
      await service.celebrate(workoutId: 'newer', confirmedSaved: true);
      gate.complete();
      await older;
      expect(transport.plays, hasLength(1));
    },
  );

  test(
    'audio failures never escape or cause repeated success feedback',
    () async {
      final transport = _Transport()
        ..failure = PlatformException(code: 'audio_unavailable');
      final service = CompletionFeedbackService(
        soundEnabled: () => true,
        hapticsEnabled: () => true,
        transport: transport,
        observeLifecycle: false,
      );
      addTearDown(service.dispose);
      await service.celebrate(workoutId: 'saved', confirmedSaved: true);
      await service.celebrate(workoutId: 'saved', confirmedSaved: true);
      expect(transport.plays, hasLength(1));
    },
  );

  test('completion WAVs are short PCM with headroom and a silent tail', () {
    for (final (name, maximumDuration) in [
      ('workout_complete', .7),
      ('personal_best', 1.0),
    ]) {
      final bytes = File('assets/audio/$name.wav').readAsBytesSync();
      final data = ByteData.sublistView(bytes);
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WAVE');
      expect(data.getUint16(20, Endian.little), 1); // Uncompressed PCM.
      expect(data.getUint16(22, Endian.little), 1);
      expect(data.getUint32(24, Endian.little), 44100);
      expect(data.getUint16(34, Endian.little), 16);
      final frames = data.getUint32(40, Endian.little) ~/ 2;
      expect(frames / 44100, lessThan(maximumDuration));
      var peak = 0;
      for (var offset = 44; offset < bytes.length; offset += 2) {
        final sample = data.getInt16(offset, Endian.little).abs();
        if (sample > peak) peak = sample;
      }
      expect(peak / 32767, inInclusiveRange(.3, .7));
      for (var offset = bytes.length - 64; offset < bytes.length; offset += 2) {
        expect(data.getInt16(offset, Endian.little).abs(), lessThan(10));
      }
    }
  });
}
