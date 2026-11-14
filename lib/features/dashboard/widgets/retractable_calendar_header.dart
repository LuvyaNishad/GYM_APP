import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/liquid_glass_date_picker.dart';
import '../../../shared/widgets/sync_status_indicator.dart';
import 'bento_edge_glow.dart';

enum DayStatus { workedOut, missed, rest, future }

/// Compact week header for the AEON Dashboard.
///
/// Features:
/// - Clean corner-to-corner greeting & branding header.
/// - Integrated Sync Status and Date Picker actions (account icon removed; accessible via bottom nav pill).
/// - Permanent, high-contrast 7-day capsule strip with instant date selection.
/// - Amber highlight for active day selection (Apple HIG 2-accent system).
/// - Apple HIG compliant typography (>= 11.0 pt floor) and high contrast ratios.
class RetractableCalendarHeader extends StatefulWidget {
  const RetractableCalendarHeader({
    super.key,
    required this.userName,
    this.avatarUrl,
    this.initialExpanded = true,
    this.selectedDate,
    this.onDateSelected,
    this.loggedWorkoutDates = const {},
    this.scheduledWorkoutDates = const {},
    this.pausedWorkoutDates = const {},
  });

  final String userName;
  final String? avatarUrl;
  final bool initialExpanded;
  final DateTime? selectedDate;
  final ValueChanged<DateTime>? onDateSelected;
  final Set<DateTime> loggedWorkoutDates;
  final Set<DateTime> scheduledWorkoutDates;
  final Set<DateTime> pausedWorkoutDates;

  @override
  State<RetractableCalendarHeader> createState() =>
      _RetractableCalendarHeaderState();
}

class _RetractableCalendarHeaderState extends State<RetractableCalendarHeader> {
  @override
  Widget build(BuildContext context) {
    final selected = widget.selectedDate ?? DateTime.now();
    final today = DateUtils.dateOnly(DateTime.now());
    final isSelectedToday = DateUtils.isSameDay(selected, today);

    final monday = DateUtils.dateOnly(
      selected,
    ).subtract(Duration(days: selected.weekday - 1));
    final local = MaterialLocalizations.of(context);
    final reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'AEON',
          style: AppTypography.monoSmall.copyWith(
            color: AppColors.platinum,
            letterSpacing: 2.5,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'Hi, ${widget.userName}',
          softWrap: true,
          style: AppTypography.headlineLarge.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SyncStatusIndicator(),
        if (!isSelectedToday) ...[
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => widget.onDateSelected?.call(today),
            child: Container(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.charcoal,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.5),
                  width: 0.8,
                ),
              ),
              child: Text(
                'TODAY',
                style: AppTypography.monoSmall.copyWith(
                  color: AppColors.warning,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Choose date',
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () async {
            final date = await showLiquidGlassDatePicker(
              context: context,
              initialDate: selected,
              firstDate: DateTime(2020),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              loggedWorkoutDates: widget.loggedWorkoutDates,
            );
            if (date != null) widget.onDateSelected?.call(date);
          },
          icon: const Icon(
            Icons.calendar_month_outlined,
            size: 20,
            color: AppColors.platinum,
          ),
        ),
      ],
    );

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.onyx,
        border: Border(
          bottom: BorderSide(color: Color(0x1AFFFFFF), width: 0.5),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top Row: Branding, Greeting, Sync & Date Actions ───────────
              if (largeText) ...[
                greeting,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: actions),
              ] else
                Row(
                  children: [
                    Expanded(child: greeting),
                    actions,
                  ],
                ),
              const SizedBox(height: 12),

              // ── 7-Day Capsule Strip (Permanently Visible) ───────────────────
              Row(
                children: List.generate(7, (i) {
                  final day = monday.add(Duration(days: i));
                  final active = DateUtils.isSameDay(day, selected);
                  final done = widget.loggedWorkoutDates.any(
                    (d) => DateUtils.isSameDay(d, day),
                  );
                  final isDayToday = DateUtils.isSameDay(day, today);
                  final isPast = day.isBefore(today);
                  final scheduled = widget.scheduledWorkoutDates.any(
                    (date) => DateUtils.isSameDay(date, day),
                  );
                  final paused = widget.pausedWorkoutDates.any(
                    (date) => DateUtils.isSameDay(date, day),
                  );
                  final isMissed = isPast && scheduled && !done && !paused;

                  // Attendance lights the lower edge; selection owns the border.
                  // Keeping them independent preserves completed/missed status
                  // while browsing dates, without a second animated glow.
                  final statusColor = done
                      ? AppColors.activitySteps
                      : isMissed
                      ? AppColors.activityMissed
                      : null;
                  final border = Border.all(
                    color: active
                        ? AppColors.warning
                        : isDayToday
                        ? AppColors.primary.withValues(alpha: .6)
                        : AppColors.steel,
                    width: active ? 1.3 : .8,
                  );
                  final numberTextColor = active
                      ? AppColors.pureWhite
                      : AppColors.textSecondary;

                  return Expanded(
                    child: Semantics(
                      label:
                          '${local.formatFullDate(day)}${done
                              ? ', workout completed'
                              : isMissed
                              ? ', workout missed'
                              : paused
                              ? ', training paused'
                              : scheduled
                              ? ', workout scheduled'
                              : ', no workout scheduled'}',
                      selected: active,
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => widget.onDateSelected?.call(day),
                        child: AnimatedContainer(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          key: ValueKey(
                            'activity-day-${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
                          ),
                          margin: const EdgeInsets.symmetric(horizontal: 2.5),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          foregroundDecoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: border,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: CustomPaint(
                            painter: statusColor == null
                                ? null
                                : BentoEdgeGlowPainter(
                                    placement: BentoGlowPlacement.bottomCenter,
                                    color: statusColor,
                                    radius: 10,
                                    intensity: .58,
                                    heightFraction: .5,
                                    drawRim: false,
                                  ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    const [
                                      'M',
                                      'T',
                                      'W',
                                      'T',
                                      'F',
                                      'S',
                                      'S',
                                    ][i],
                                    style: AppTypography.bodySmall.copyWith(
                                      color: AppColors.platinum,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '${day.day}',
                                    style: AppTypography.monoSmall.copyWith(
                                      color: numberTextColor,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (widget.pausedWorkoutDates.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    SizedBox(
                                      height: 11,
                                      child: paused && !done
                                          ? Icon(
                                              Icons.pause_rounded,
                                              size: 11,
                                              color: numberTextColor,
                                            )
                                          : null,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
