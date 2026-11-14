import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../dashboard/widgets/bento_edge_glow.dart';
import '../models/workout_completion_report.dart';
import '../widgets/achievement_emblem.dart';
import '../widgets/completion_celebration.dart';

/// This view receives a confirmed saved result. It never saves the session,
/// changes its data, or turns a previously earned badge into a new reward.
class WorkoutFinishScreen extends StatefulWidget {
  const WorkoutFinishScreen({
    super.key,
    required this.report,
    required this.onCreateStory,
    required this.onDone,
    this.onViewAchievements,
    this.onFeedback,
    this.usePounds = false,
  });

  final WorkoutCompletionReport report;
  final VoidCallback onCreateStory, onDone;
  final VoidCallback? onViewAchievements, onFeedback;
  final bool usePounds;

  @override
  State<WorkoutFinishScreen> createState() => _WorkoutFinishScreenState();
}

class _WorkoutFinishScreenState extends State<WorkoutFinishScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        widget.onFeedback?.call();
      }
    });
  }

  String get _unit => widget.usePounds ? 'lb' : 'kg';
  double _weight(double value) =>
      widget.usePounds ? value * 2.2046226218 : value;
  String _number(double value, {int decimals = 1}) =>
      _formatNumber(value, decimals: decimals);

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 23;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          key: const ValueKey('finish-scroll'),
          padding: EdgeInsets.fromLTRB(
            largeText ? 18 : 24,
            20,
            largeText ? 18 : 24,
            28,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'AEON',
                        style: AppTypography.monoSmall.copyWith(
                          letterSpacing: 3,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: AppColors.primary,
                        size: 17,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Saved to History',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  CompletionCelebration(
                    key: ValueKey(report.workout.id),
                    size: largeText ? 156 : 204,
                    kind: report.hasPersonalRecords
                        ? AchievementKind.firstPersonalBest
                        : AchievementKind.firstWorkout,
                  ),
                  Text(
                    'Workout complete',
                    textAlign: TextAlign.center,
                    style: AppTypography.displayLarge.copyWith(
                      fontSize: largeText ? 28 : 32,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    report.workout.name,
                    textAlign: TextAlign.center,
                    style: AppTypography.headlineMedium.copyWith(
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _dateLabel(report.workout.date),
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 26),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = largeText || constraints.maxWidth < 270
                          ? 1
                          : 2;
                      final width =
                          (constraints.maxWidth - (columns - 1) * 12) / columns;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: width,
                            child: _Metric(
                              label: 'Duration',
                              value: _duration(report.workout.durationSeconds),
                              icon: Icons.timer_outlined,
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: _Metric(
                              label: 'Volume',
                              value: _number(_weight(report.totalVolumeKg)),
                              unit: _unit,
                              icon: Icons.fitness_center_rounded,
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: _Metric(
                              label: 'Working sets',
                              value: '${report.workingSets}',
                              icon: Icons.checklist_rounded,
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: _Metric(
                              label: 'Exercises',
                              value: '${report.exerciseCount}',
                              icon: Icons.grid_view_rounded,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 28),
                  if (report.hasPersonalRecords) ...[
                    _SectionHeading(
                      title: 'Personal bests',
                      detail:
                          '${report.personalRecordCount} ${report.personalRecordCount == 1 ? 'exercise' : 'exercises'}',
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Compared with your earlier workouts.',
                      style: AppTypography.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    for (final record in report.records) ...[
                      _RecordCard(record: record, usePounds: widget.usePounds),
                      const SizedBox(height: 10),
                    ],
                  ] else ...[
                    _FinishSurface(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.trending_up_rounded,
                            size: 22,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              report.newlyEarned.any(
                                    (badge) =>
                                        badge.kind ==
                                        AchievementKind.firstWorkout,
                                  )
                                  ? 'Your first workout sets a baseline. Keep building from here.'
                                  : 'Another workout in the books. Progress comes from showing up.',
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (report.newlyEarned.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionHeading(
                      title: 'Badges earned',
                      detail: '${report.newlyEarned.length} new',
                    ),
                    const SizedBox(height: 14),
                    for (final badge in report.newlyEarned) ...[
                      _EarnedBadge(badge: badge),
                      const SizedBox(height: 10),
                    ],
                  ],
                  if (widget.onViewAchievements != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.center,
                      child: TextButton.icon(
                        key: const ValueKey('finish-view-badges'),
                        onPressed: widget.onViewAchievements,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 44),
                          foregroundColor: AppColors.textSecondary,
                        ),
                        icon: const Icon(
                          Icons.workspace_premium_outlined,
                          size: 18,
                        ),
                        label: const Text('View all badges'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.background,
          border: Border(top: BorderSide(color: AppColors.subtleBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final story = FilledButton.icon(
                      key: const ValueKey('finish-create-story'),
                      onPressed: widget.onCreateStory,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 52),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 16,
                        ),
                      ),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 20),
                      label: const Text('Create story'),
                    );
                    final done = TextButton(
                      key: const ValueKey('finish-done'),
                      onPressed: widget.onDone,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(80, 48),
                        foregroundColor: AppColors.textSecondary,
                      ),
                      child: const Text('Done'),
                    );
                    if (largeText || constraints.maxWidth < 290) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [story, const SizedBox(height: 4), done],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: story),
                        const SizedBox(width: 12),
                        done,
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _duration(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    if (safe >= 3600) return '${safe ~/ 3600}h ${(safe % 3600) ~/ 60}m';
    return '${safe ~/ 60}:${(safe % 60).toString().padLeft(2, '0')}';
  }
}

class _FinishSurface extends StatelessWidget {
  const _FinishSurface({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => GlassCard(
    blur: true,
    border: false,
    boxShadow: const [],
    padding: padding,
    backgroundColor: AppColors.background,
    surfacePainter: BentoEdgeGlowPainter(
      placement: BentoGlowPlacement.bottomCenter,
      color: AppColors.primary,
      intensity: MediaQuery.highContrastOf(context) ? 0 : .27,
      maxGlowHeight: 64,
    ),
    child: child,
  );
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    required this.icon,
    this.unit,
  });
  final String label, value;
  final String? unit;
  final IconData icon;

  @override
  Widget build(BuildContext context) => _FinishSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: AppColors.textMuted),
            const SizedBox(width: 7),
            Expanded(child: Text(label, style: AppTypography.bodySmall)),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Text(
              value,
              style: AppTypography.monoMedium.copyWith(
                fontSize: 25,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (unit != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(unit!, style: AppTypography.bodySmall),
              ),
          ],
        ),
      ],
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.detail});
  final String title, detail;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 4,
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        title,
        style: AppTypography.headlineMedium.copyWith(letterSpacing: 1.5),
      ),
      Text(detail, style: AppTypography.bodySmall),
    ],
  );
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.record, required this.usePounds});
  final WorkoutPersonalRecord record;
  final bool usePounds;

  String _value(double value) => record.kind == WorkoutRecordKind.reps
      ? '${value.round()} reps'
      : '${_formatNumber(usePounds ? value * 2.2046226218 : value)} ${usePounds ? 'lb' : 'kg'}';

  @override
  Widget build(BuildContext context) => _FinishSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.emoji_events_outlined,
              color: AppColors.primary,
              size: 20,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                record.exerciseName,
                style: AppTypography.headlineSmall.copyWith(letterSpacing: 1.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${record.label}${record.sideLabel == null ? '' : ' · ${record.sideLabel}'}',
          style: AppTypography.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(_value(record.previousBest), style: AppTypography.monoSmall),
            const Icon(
              Icons.arrow_forward_rounded,
              size: 16,
              color: AppColors.textMuted,
            ),
            Text(
              _value(record.value),
              style: AppTypography.monoMedium.copyWith(
                fontSize: 20,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        if (record.kind == WorkoutRecordKind.reps) ...[
          const SizedBox(height: 7),
          Text(
            'At ${_formatNumber(usePounds ? record.weightKg * 2.2046226218 : record.weightKg)} ${usePounds ? 'lb' : 'kg'}',
            style: AppTypography.bodySmall,
          ),
        ],
      ],
    ),
  );
}

class _EarnedBadge extends StatelessWidget {
  const _EarnedBadge({required this.badge});
  final WorkoutAchievement badge;

  @override
  Widget build(BuildContext context) => _FinishSurface(
    padding: const EdgeInsets.fromLTRB(12, 12, 18, 12),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              badge.title,
              style: AppTypography.headlineSmall.copyWith(letterSpacing: 1.5),
            ),
            const SizedBox(height: 5),
            Text(badge.description, style: AppTypography.bodySmall),
          ],
        );
        if (MediaQuery.textScalerOf(context).scale(16) > 23) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AchievementEmblem(kind: badge.kind, size: 72),
              const SizedBox(height: 8),
              content,
            ],
          );
        }
        return Row(
          children: [
            AchievementEmblem(kind: badge.kind, size: 72),
            const SizedBox(width: 12),
            Expanded(child: content),
          ],
        );
      },
    ),
  );
}

String _formatNumber(double value, {int decimals = 1}) {
  final formatted = (value.isFinite ? value : 0).toStringAsFixed(
    decimals == 0 ? 0 : 1,
  );
  final parts = formatted.replaceFirst(RegExp(r'\.0$'), '').split('.');
  final whole = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return parts.length == 1 ? whole : '$whole.${parts.last}';
}

String _dateLabel(DateTime date) {
  final local = date.toLocal();
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${days[local.weekday - 1]}, ${local.day} ${months[local.month - 1]}';
}
