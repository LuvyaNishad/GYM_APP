/// Minimal, high-performance Monthly & Collapsible Calendar for AEON History.
///
/// Features:
/// - Protruding bottom notch tab with grab handle pill (RE4 / HUD aesthetic)
/// - Collapsible between 1-Week view (when collapsed) and Full Month view (when expanded)
/// - Direct drag & tap notch interaction with smooth spring animation
/// - Dark day tiles with static attendance light and independent amber selection.
/// - Neutral outlined today/paused dates; high contrast uses readable status tints.
/// - Month & year quick-jump navigation (Days, Months, and Years picker grids)
/// - Selected date filter state integration
/// - Apple HIG compliant typography (>= 11.0 pt) and WCAG AA contrast (>= 4.5:1)
library;

import 'package:flutter/material.dart';
import '../../../core/providers/local_date_provider.dart';
import 'package:leon/core/theme/app_typography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/notched_header_painter.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../../dashboard/widgets/bento_edge_glow.dart';
import '../providers/history_provider.dart';

enum _CalendarNavView { days, months, years }

enum DayStatus { workedOut, missed, rest, future, paused }

class LeonMonthlyCalendar extends ConsumerStatefulWidget {
  const LeonMonthlyCalendar({
    super.key,
    this.initialMonth,
    this.initialCollapsed = true,
    this.onDateSelected,
  });

  final DateTime? initialMonth;
  final bool initialCollapsed;
  final ValueChanged<DateTime>? onDateSelected;

  @override
  ConsumerState<LeonMonthlyCalendar> createState() =>
      _LeonMonthlyCalendarState();
}

class _LeonMonthlyCalendarState extends ConsumerState<LeonMonthlyCalendar>
    with SingleTickerProviderStateMixin {
  late DateTime _displayedMonth;
  late DateTime _focusedDate;
  _CalendarNavView _navView = _CalendarNavView.days;
  late int _yearAnchor;
  late final AnimationController _collapseController;

  static const double _tabHeight = 18.0;

  static const List<String> _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _weekdayLabels = [
    'Su',
    'Mo',
    'Tu',
    'We',
    'Th',
    'Fr',
    'Sa',
  ];

  @override
  void initState() {
    super.initState();
    final now = ref.read(localDateProvider);
    _displayedMonth = widget.initialMonth ?? DateTime(now.year, now.month, 1);
    _focusedDate = DateTime(now.year, now.month, now.day);
    _yearAnchor = _displayedMonth.year;

    _collapseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: widget.initialCollapsed ? 0.0 : 1.0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _collapseController.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
  }

  @override
  void dispose() {
    _collapseController.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  DayStatus _getDayStatus(
    DateTime date,
    Set<DateTime> loggedDates,
    DateTime today,
  ) {
    final d = DateTime(date.year, date.month, date.day);

    // Any logged workout day is green
    final hasWorkout = loggedDates.any(
      (w) => w.year == d.year && w.month == d.month && w.day == d.day,
    );
    if (hasWorkout) {
      return DayStatus.workedOut;
    }
    final plan = ref.read(workoutCalendarPlanProvider);
    if (plan.isPausedOn(d)) return DayStatus.paused;

    // Future dates or today (if unworked, not yet missed)
    if (d.isAfter(today) || d.isAtSameMomentAs(today)) {
      return DayStatus.future;
    }

    return plan.isTrainingDay(d) ? DayStatus.missed : DayStatus.rest;
  }

  List<DateTime> _buildMonthGrid(DateTime month) {
    final firstOfMonth = DateTime(month.year, month.month, 1);
    final firstWeekday = firstOfMonth.weekday % 7; // Sunday = 0
    final gridStart = firstOfMonth.subtract(Duration(days: firstWeekday));

    // 42 cells (6 rows x 7 cols) for smooth uniform calendar grid
    return List.generate(42, (i) => gridStart.add(Duration(days: i)));
  }

  void _goToMonth(int offset) {
    setState(() {
      _displayedMonth = DateTime(
        _displayedMonth.year,
        _displayedMonth.month + offset,
        1,
      );
      _yearAnchor = _displayedMonth.year;
    });
  }

  void _toggleCollapse() {
    HapticFeedback.lightImpact();
    if (_collapseController.value > 0.5) {
      _collapseController.animateTo(0.0, curve: Curves.easeOutCubic);
    } else {
      _collapseController.animateTo(1.0, curve: Curves.easeOutCubic);
    }
  }

  void _onPrevPressed() {
    if (_navView == _CalendarNavView.years) {
      setState(() => _yearAnchor -= 12);
    } else if (_collapseController.value < 0.5) {
      // 1-Week view: shift focused week back by 7 days
      setState(() {
        _focusedDate = _focusedDate.subtract(const Duration(days: 7));
        if (_focusedDate.month != _displayedMonth.month ||
            _focusedDate.year != _displayedMonth.year) {
          _displayedMonth = DateTime(_focusedDate.year, _focusedDate.month, 1);
          _yearAnchor = _displayedMonth.year;
        }
      });
      ref.read(selectedCalendarDateProvider.notifier).select(_focusedDate);
      widget.onDateSelected?.call(_focusedDate);
    } else {
      _goToMonth(-1);
    }
  }

  void _onNextPressed() {
    if (_navView == _CalendarNavView.years) {
      setState(() => _yearAnchor += 12);
    } else if (_collapseController.value < 0.5) {
      // 1-Week view: shift focused week forward by 7 days
      setState(() {
        _focusedDate = _focusedDate.add(const Duration(days: 7));
        if (_focusedDate.month != _displayedMonth.month ||
            _focusedDate.year != _displayedMonth.year) {
          _displayedMonth = DateTime(_focusedDate.year, _focusedDate.month, 1);
          _yearAnchor = _displayedMonth.year;
        }
      });
      ref.read(selectedCalendarDateProvider.notifier).select(_focusedDate);
      widget.onDateSelected?.call(_focusedDate);
    } else {
      _goToMonth(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loggedDates = ref.watch(loggedWorkoutDatesProvider);
    final selectedDate = ref.watch(selectedCalendarDateProvider);
    final today = ref.watch(workoutCalendarPlanProvider).today;
    final topPadding = MediaQuery.paddingOf(context).top;

    return AnimatedBuilder(
      animation: _collapseController,
      builder: (context, _) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (details) {
            _collapseController.value += details.primaryDelta! / 180.0;
          },
          onVerticalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0.0;
            if (velocity > 300) {
              _collapseController.animateTo(1.0, curve: Curves.easeOutCubic);
            } else if (velocity < -300) {
              _collapseController.animateTo(0.0, curve: Curves.easeOutCubic);
            } else {
              if (_collapseController.value > 0.5) {
                _collapseController.animateTo(1.0, curve: Curves.easeOutCubic);
              } else {
                _collapseController.animateTo(0.0, curve: Curves.easeOutCubic);
              }
            }
          },
          child: CustomPaint(
            painter: NotchedHeaderPainter(
              backgroundColor: AppColors.background,
              borderColor: AppColors.steel.withValues(alpha: 0.5),
              handleColor: AppColors.platinum.withValues(alpha: 0.5),
              bottomRadius: 24.0,
              tabHeight: _tabHeight,
              tabWidth: 76.0,
            ),
            child: Stack(
              children: [
                // ── Main Content Area ─────────────────────────────────────
                Padding(
                  padding: EdgeInsets.only(
                    top: topPadding + 8,
                    left: 16,
                    right: 16,
                    bottom: 10 + _tabHeight,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header: Prev, Month | Year Quick Nav, Next
                      _buildHeader(),

                      const SizedBox(height: 8),

                      // Animated Switcher: Days Grid vs Months vs Years
                      AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: switch (_navView) {
                          _CalendarNavView.days => _buildDaysView(
                            loggedDates: loggedDates,
                            selectedDate: selectedDate,
                            today: today,
                          ),
                          _CalendarNavView.months => _buildMonthsView(),
                          _CalendarNavView.years => _buildYearsView(),
                        },
                      ),

                      // Minimal Legend (Smoothly slides/fades out when collapsed)
                      if (_navView == _CalendarNavView.days)
                        ClipRect(
                          child: Align(
                            alignment: Alignment.topCenter,
                            heightFactor: _collapseController.value,
                            child: Opacity(
                              opacity: _collapseController.value.clamp(
                                0.0,
                                1.0,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: _buildMinimalLegend(),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // ── Dedicated Notch Click & Tap Affordance ────────────────
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  height: _tabHeight + 20,
                  child: Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggleCollapse,
                      child: Container(
                        width: 120,
                        height: _tabHeight + 20,
                        color: Colors.transparent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    final monthName = _monthNames[_displayedMonth.month - 1];
    Widget choice(String label, _CalendarNavView view) => Semantics(
      selected: _navView == view,
      child: TextButton(
        onPressed: () => setState(() {
          _navView = _navView == view ? _CalendarNavView.days : view;
          if (view == _CalendarNavView.years) {
            _yearAnchor = _displayedMonth.year;
          }
        }),
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: _navView == view
              ? AppColors.amber
              : AppColors.pureWhite,
          backgroundColor: _navView == view
              ? AppColors.amber.withValues(alpha: .15)
              : Colors.transparent,
          textStyle: AppTypography.bodyMedium.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth < 380 ||
            MediaQuery.textScalerOf(context).scale(13) > 18;
        final month = choice(monthName.toUpperCase(), _CalendarNavView.months);
        final year = choice('${_displayedMonth.year}', _CalendarNavView.years);
        return Row(
          children: [
            IconButton(
              tooltip: 'Previous calendar page',
              onPressed: _onPrevPressed,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: stacked
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [month, year],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(child: month),
                        year,
                      ],
                    ),
            ),
            IconButton(
              tooltip: 'Next calendar page',
              onPressed: _onNextPressed,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDaysView({
    required Set<DateTime> loggedDates,
    required DateTime? selectedDate,
    required DateTime today,
  }) {
    final grid = _buildMonthGrid(_displayedMonth);
    final activeDate = selectedDate ?? _focusedDate;

    // Locate which row (0..5) contains the currently active/focused date
    int activeRow = 0;
    for (int r = 0; r < 6; r++) {
      for (int c = 0; c < 7; c++) {
        final d = grid[r * 7 + c];
        if (_isSameDay(d, activeDate)) {
          activeRow = r;
          break;
        }
      }
    }

    return Column(
      key: const ValueKey('days_view'),
      children: [
        // Weekday header row (always visible)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: _weekdayLabels
                .map(
                  (label) => Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontMono,
                          fontSize: 11.0,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),

        // 6-week day grid with collapse animation
        for (int row = 0; row < 6; row++)
          if (row == activeRow)
            // Active week row: always visible in both 1-week and full month modes
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.0),
              child: _buildGridRow(
                row: row,
                grid: grid,
                loggedDates: loggedDates,
                selectedDate: selectedDate,
                today: today,
              ),
            )
          else
            // Inactive week rows: collapse smoothly when _collapseController approaches 0.0
            ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: _collapseController.value,
                child: Opacity(
                  opacity: _collapseController.value.clamp(0.0, 1.0),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: 2.0 * _collapseController.value,
                    ),
                    child: _buildGridRow(
                      row: row,
                      grid: grid,
                      loggedDates: loggedDates,
                      selectedDate: selectedDate,
                      today: today,
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _buildGridRow({
    required int row,
    required List<DateTime> grid,
    required Set<DateTime> loggedDates,
    required DateTime? selectedDate,
    required DateTime today,
  }) {
    return Row(
      children: List.generate(7, (col) {
        final date = grid[row * 7 + col];
        final isCurrentMonth = date.month == _displayedMonth.month;
        final isToday = _isSameDay(date, today);
        final isSelected = _isSameDay(date, selectedDate);
        final status = _getDayStatus(date, loggedDates, today);

        return Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() {
                _focusedDate = date;
              });
              ref.read(selectedCalendarDateProvider.notifier).select(date);
              widget.onDateSelected?.call(date);
            },
            child: Semantics(
              label:
                  '${MaterialLocalizations.of(context).formatFullDate(date)}, ${status == DayStatus.paused ? 'training paused' : status.name}',
              selected: isSelected,
              button: true,
              child: SizedBox(
                height: 48,
                child: _buildDayCell(
                  date: date,
                  isCurrentMonth: isCurrentMonth,
                  isToday: isToday,
                  isSelected: isSelected,
                  status: status,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildDayCell({
    required DateTime date,
    required bool isCurrentMonth,
    required bool isToday,
    required bool isSelected,
    required DayStatus status,
  }) {
    final highContrast = MediaQuery.highContrastOf(context);
    final light = switch (status) {
      DayStatus.workedOut => AppColors.activitySteps,
      DayStatus.missed => AppColors.activityMissed,
      _ => null,
    };
    final diameter = (32 + (MediaQuery.textScalerOf(context).scale(13) - 13))
        .clamp(32.0, 44.0);
    final radius = BorderRadius.circular(9);
    return Center(
      child: Container(
        width: diameter,
        height: diameter,
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: radius,
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: isSelected
                ? AppColors.warning
                : isToday || status == DayStatus.paused
                ? AppColors.platinum
                : AppColors.subtleBorder,
            width: isSelected ? 1.6 : 1,
          ),
        ),
        child: CustomPaint(
          painter: light == null || highContrast
              ? null
              : BentoEdgeGlowPainter(
                  placement: BentoGlowPlacement.bottomCenter,
                  color: light,
                  radius: 9,
                  intensity: isCurrentMonth ? .55 : .3,
                  heightFraction: .7,
                  maxGlowHeight: 30,
                  drawRim: false,
                ),
          child: Center(
            child: Tooltip(
              message: status == DayStatus.paused
                  ? 'Training paused'
                  : MaterialLocalizations.of(context).formatFullDate(date),
              child: Text(
                '${date.day}',
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 11.5,
                  fontWeight: isSelected || isToday
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: highContrast && light != null
                      ? light
                      : isCurrentMonth
                      ? AppColors.textPrimary
                      : AppColors.textMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonthsView() {
    return GridView.builder(
      key: const ValueKey('months_view'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 12,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 2.2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemBuilder: (context, index) {
        final isSelected = _displayedMonth.month == index + 1;
        final name = _monthNames[index].substring(0, 3).toUpperCase();

        return GestureDetector(
          onTap: () {
            setState(() {
              _displayedMonth = DateTime(_displayedMonth.year, index + 1, 1);
              _navView = _CalendarNavView.days;
            });
          },
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.amber
                  : AppColors.steel.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected
                    ? AppColors.amber
                    : AppColors.steel.withValues(alpha: 0.4),
                width: 1.0,
              ),
            ),
            child: Text(
              name,
              style: TextStyle(
                fontFamily: AppTypography.fontMono,
                fontSize: 12.0,
                fontWeight: FontWeight.w700,
                color: isSelected ? AppColors.onyx : AppColors.pureWhite,
                letterSpacing: 0.6,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildYearsView() {
    final startYear = _yearAnchor - 5;

    return Column(
      key: const ValueKey('years_view'),
      children: [
        // Range label
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '$startYear – ${startYear + 11}',
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 12,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            childAspectRatio: 2.2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemBuilder: (context, index) {
            final year = startYear + index;
            final isSelected = _displayedMonth.year == year;

            return GestureDetector(
              onTap: () {
                setState(() {
                  _displayedMonth = DateTime(year, _displayedMonth.month, 1);
                  _navView = _CalendarNavView.days;
                });
              },
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.amber
                      : AppColors.steel.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.amber
                        : AppColors.steel.withValues(alpha: 0.4),
                    width: 1.0,
                  ),
                ),
                child: Text(
                  '$year',
                  style: TextStyle(
                    fontFamily: AppTypography.fontMono,
                    fontSize: 12.0,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? AppColors.onyx : AppColors.pureWhite,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMinimalLegend() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.onyx.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.steel.withValues(alpha: 0.3),
          width: 0.8,
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceEvenly,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          _buildLegendItem(color: AppColors.activitySteps, label: 'WORKOUT'),
          _buildLegendItem(color: AppColors.pureWhite, label: 'TODAY'),
          _buildLegendItem(color: AppColors.activityMissed, label: 'MISSED'),
          _buildLegendItem(color: const Color(0xFF64748B), label: 'REST'),
          _buildLegendItem(color: AppColors.platinum, label: 'PAUSED'),
        ],
      ),
    );
  }

  Widget _buildLegendItem({required Color color, required String label}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontFamily: AppTypography.fontMono,
            fontSize: 11.0,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}
