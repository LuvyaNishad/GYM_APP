import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/hive_service.dart';
import '../../../state/app_providers.dart';

/// The native cue channel already handles audio focus, DND and interruptions.
abstract class CompletionCueTransport {
  Future<void> play({
    required String cue,
    required bool sound,
    required bool vibrate,
    required double intensity,
  });

  Future<void> stop();
}

class NativeCompletionCueTransport implements CompletionCueTransport {
  const NativeCompletionCueTransport({
    this.channel = const MethodChannel('leon/cues'),
  });

  final MethodChannel channel;

  bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Future<void> play({
    required String cue,
    required bool sound,
    required bool vibrate,
    required double intensity,
  }) async {
    if (!supported) return;
    await channel.invokeMethod<void>('play', {
      'cue': cue,
      'sound': sound,
      'vibrate': vibrate,
      'intensity': intensity,
    });
  }

  @override
  Future<void> stop() async {
    if (supported) await channel.invokeMethod<void>('stop');
  }
}

/// A brief acknowledgement after a saved workout, never part of persistence.
/// IDs are consumed once within the current account workspace. Muting or
/// interrupting a cue cannot make it replay when the screen rebuilds.
class CompletionFeedbackService with WidgetsBindingObserver {
  CompletionFeedbackService({
    required this.soundEnabled,
    required this.hapticsEnabled,
    CompletionCueTransport? transport,
    bool observeLifecycle = true,
  }) : _transport = transport ?? const NativeCompletionCueTransport(),
       _observeLifecycle = observeLifecycle {
    if (_observeLifecycle) {
      final binding = WidgetsBinding.instance;
      final state = binding.lifecycleState;
      _foreground = state == null || state == AppLifecycleState.resumed;
      binding.addObserver(this);
    }
  }

  final bool Function() soundEnabled;
  final bool Function() hapticsEnabled;
  final CompletionCueTransport _transport;
  final bool _observeLifecycle;
  final Set<String> _celebrated = {};
  bool _disposed = false;
  bool _foreground = true;
  int _generation = 0;

  Future<void> celebrate({
    required String workoutId,
    required bool confirmedSaved,
    bool hasPersonalRecords = false,
    bool hasNewAchievements = false,
  }) async {
    if (!confirmedSaved ||
        workoutId.isEmpty ||
        _disposed ||
        !_foreground ||
        !_celebrated.add(workoutId)) {
      return;
    }
    final sound = soundEnabled();
    final vibrate = hapticsEnabled();
    if (!sound && !vibrate) return;
    final generation = ++_generation;
    try {
      // Do not stack the success cue over a last rest-timer alert.
      await _transport.stop();
      if (_disposed || !_foreground || generation != _generation) return;
      await _transport.play(
        cue: hasPersonalRecords || hasNewAchievements
            ? 'personal_best'
            : 'workout_complete',
        sound: sound,
        vibrate: vibrate,
        intensity: .85,
      );
    } catch (_) {
      // Feedback is optional; an unavailable audio route must not fail Save.
    }
  }

  Future<void> stop() async {
    ++_generation;
    try {
      await _transport.stop();
    } catch (_) {
      // Missing plugins and interrupted routes are harmless.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) unawaited(stop());
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_observeLifecycle) WidgetsBinding.instance.removeObserver(this);
    unawaited(stop());
  }
}

final completionFeedbackServiceProvider = Provider<CompletionFeedbackService>((
  ref,
) {
  // Account containers own distinct instances, so deduplication cannot leak
  // between guest/account workspaces.
  ref.watch(hiveServiceProvider);
  final service = CompletionFeedbackService(
    soundEnabled: () => ref.read(userProfileProvider)?.audioCuesEnabled ?? true,
    hapticsEnabled: () =>
        ref.read(userProfileProvider)?.hapticFeedbackEnabled ?? true,
  );
  ref.onDispose(service.dispose);
  return service;
});
