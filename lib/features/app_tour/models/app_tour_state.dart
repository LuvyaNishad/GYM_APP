import 'app_tour_mode.dart';
import 'app_tour_step.dart';

export 'app_tour_mode.dart';

enum AppTourStatus { invitation, eligible, inProgress, completed, skipped }

/// Tour metadata is local to one workspace; visibility is never persisted.
class AppTourState {
  const AppTourState({
    this.status = AppTourStatus.invitation,
    this.step = 0,
    this.isActive = false,
    this.busy = false,
    this.error,
    this.registered = false,
    this.invitationDismissed = false,
    this.mode = AppTourMode.overview,
  });

  static const stepCount = 7;
  static const tabIndices = [0, 1, 1, 2, 3, 3, 4];

  final AppTourStatus status;
  final int step;
  final bool isActive, busy, registered, invitationDismissed;
  final String? error;
  final AppTourMode? mode;

  int get totalSteps => appTourStepsFor(mode).length;
  int get tabIndex => mode == null ? 0 : appTourStepsFor(mode)[step].tabIndex;
  bool get isChoosing => isActive && mode == null;
  bool get isLastStep => mode != null && step == totalSteps - 1;
  bool get loading => busy && !registered;
  bool get shouldAutoStart =>
      registered && status == AppTourStatus.eligible && !isActive && !busy;
  bool get canContinue =>
      registered && status == AppTourStatus.inProgress && !isActive && !busy;
  bool get showInvitation =>
      registered &&
      status == AppTourStatus.invitation &&
      !invitationDismissed &&
      !isActive;

  AppTourState copyWith({
    AppTourStatus? status,
    int? step,
    bool? isActive,
    bool? busy,
    bool? registered,
    bool? invitationDismissed,
    String? error,
    bool clearError = false,
    AppTourMode? mode,
    bool clearMode = false,
  }) => AppTourState(
    status: status ?? this.status,
    step: step ?? this.step,
    isActive: isActive ?? this.isActive,
    busy: busy ?? this.busy,
    registered: registered ?? this.registered,
    invitationDismissed: invitationDismissed ?? this.invitationDismissed,
    error: clearError ? null : error ?? this.error,
    mode: clearMode ? null : mode ?? this.mode,
  );

  Map<String, Object?> toJson() => {
    'version': 2,
    'mode': mode?.name,
    'status': status.name,
    'step': step,
    'invitation_dismissed': invitationDismissed,
  };

  factory AppTourState.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1 && json['version'] != 2) {
      throw const FormatException('Unsupported tour metadata.');
    }
    final status = AppTourStatus.values
        .where((value) => value.name == json['status'])
        .firstOrNull;
    final step = json['step'];
    final mode = json['version'] == 1
        ? AppTourMode.overview
        : json['mode'] == null
        ? null
        : AppTourMode.values
              .where((value) => value.name == json['mode'])
              .firstOrNull;
    if (status == null ||
        (json['version'] == 2 && json['mode'] != null && mode == null) ||
        step is! int ||
        step < 0 ||
        step >= appTourStepsFor(mode).length ||
        (mode == null && step != 0)) {
      throw const FormatException('Invalid tour progress.');
    }
    return AppTourState(
      status: status,
      step: step,
      registered: true,
      invitationDismissed: json['invitation_dismissed'] == true,
      mode: mode,
    );
  }
}
