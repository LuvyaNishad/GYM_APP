import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/hive_service.dart';
import '../models/app_tour_state.dart';
import '../services/app_tour_storage.dart';

export '../models/app_tour_state.dart';

class AppTourNotifier extends Notifier<AppTourState> {
  late AppTourStorage _storage;
  var _workspaceRevision = 0;
  var _visibilityRevision = 0;

  @override
  AppTourState build() {
    ref.keepAlive();
    ++_workspaceRevision;
    ++_visibilityRevision;
    _storage = AppTourStorage(ref.watch(hiveServiceProvider));
    ref.onDispose(() {
      ++_workspaceRevision;
      ++_visibilityRevision;
    });
    return _storage.read();
  }

  /// Missing metadata on a completed install only offers an invitation.
  Future<bool> initialize({required bool isNewUser}) {
    if (state.registered) return Future.value(true);
    return _save(
      state.copyWith(
        status: isNewUser ? AppTourStatus.eligible : AppTourStatus.invitation,
        registered: true,
      ),
    );
  }

  /// Called while first setup is still incomplete, before saving its profile.
  /// Completing setup again never resets a skipped/completed/started tour.
  Future<bool> markNewUserEligible() {
    if (state.registered && state.status != AppTourStatus.invitation) {
      return Future.value(true);
    }
    return _save(
      state.copyWith(
        status: AppTourStatus.eligible,
        registered: true,
        invitationDismissed: false,
      ),
    );
  }

  Future<bool> openChoice({bool automatic = false}) {
    if (state.isActive || state.busy) return Future.value(false);
    if (automatic && !state.shouldAutoStart) return Future.value(false);
    return _save(
      state.copyWith(
        status: AppTourStatus.inProgress,
        step: 0,
        clearMode: true,
        registered: true,
        invitationDismissed: true,
        isActive: true,
      ),
    );
  }

  Future<bool> chooseMode(AppTourMode mode) {
    if (!state.isChoosing || state.busy) return Future.value(false);
    return _save(state.copyWith(mode: mode, step: 0));
  }

  Future<bool> start({
    bool automatic = false,
    bool resume = false,
    AppTourMode mode = AppTourMode.overview,
  }) {
    if (state.isActive || state.busy) return Future.value(false);
    if (automatic && !state.shouldAutoStart) return Future.value(false);
    return _save(
      state.copyWith(
        status: AppTourStatus.inProgress,
        step: resume && state.status == AppTourStatus.inProgress
            ? state.step
            : 0,
        registered: true,
        invitationDismissed: true,
        isActive: true,
        mode: resume ? state.mode : mode,
        clearMode: resume && state.mode == null,
      ),
    );
  }

  Future<bool> next() {
    if (!state.isActive || state.isChoosing || state.busy) {
      return Future.value(false);
    }
    if (state.isLastStep) return finish();
    return _save(state.copyWith(step: state.step + 1));
  }

  Future<bool> back() {
    if (!state.isActive || state.isChoosing || state.busy || state.step == 0) {
      return Future.value(false);
    }
    return _save(state.copyWith(step: state.step - 1));
  }

  Future<bool> skip() {
    if (!state.isActive || state.busy) return Future.value(false);
    return _save(
      state.copyWith(status: AppTourStatus.skipped, isActive: false),
    );
  }

  Future<bool> finish() {
    if (!state.isActive || state.busy) return Future.value(false);
    return _save(
      state.copyWith(status: AppTourStatus.completed, isActive: false),
    );
  }

  Future<bool> dismissInvitation() {
    if (state.busy) return Future.value(false);
    return _save(state.copyWith(invitationDismissed: true, registered: true));
  }

  /// Closing/backgrounding is immediate. A queued write can still persist its
  /// requested step, but can never reopen the overlay when it completes.
  void interrupt() {
    if (!ref.mounted) return;
    ++_visibilityRevision;
    if (state.isActive) state = state.copyWith(isActive: false);
  }

  Future<bool> _save(AppTourState target) async {
    if (state.busy) return false;
    final storage = _storage;
    final workspaceRevision = _workspaceRevision;
    final visibilityRevision = _visibilityRevision;
    state = state.copyWith(busy: true, clearError: true);
    try {
      await storage.write(target);
      if (!ref.mounted || workspaceRevision != _workspaceRevision) return false;
      state = target.copyWith(
        busy: false,
        isActive: visibilityRevision == _visibilityRevision && target.isActive,
        clearError: true,
      );
      return true;
    } catch (_) {
      if (ref.mounted && workspaceRevision == _workspaceRevision) {
        state = state.copyWith(
          busy: false,
          error: 'Could not save tour progress. Please try again.',
        );
      }
      return false;
    }
  }
}

final appTourProvider = NotifierProvider<AppTourNotifier, AppTourState>(
  AppTourNotifier.new,
);
