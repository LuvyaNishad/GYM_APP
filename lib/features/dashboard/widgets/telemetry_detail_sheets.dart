import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/app_sheet.dart';
import 'activity_detail_surface.dart';
import 'bento_metric_chart.dart';
import '../../../shared/widgets/liquid_glass_date_picker.dart';
import '../models/daily_telemetry_model.dart';
import '../providers/habit_log_provider.dart';
import 'calories_detail_sheet.dart';
import 'steps_detail_sheet.dart';

void _show(BuildContext context, Widget child) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  isDismissible: false,
  enableDrag: false,
  backgroundColor: Colors.transparent,
  builder: (_) => child,
);
void showStepsDetailSheet(BuildContext context, DailyTelemetry telemetry) =>
    _show(
      context,
      StepsDetailSheet(
        requestGoal: (context, goal) async {
          final value = await _number(
            context,
            title: 'Daily step goal',
            label: 'Steps',
            initial: goal.toDouble(),
            min: 500,
            max: 100000,
          );
          return value?.round();
        },
      ),
    );
void showCaloriesDetailSheet(BuildContext context, DailyTelemetry telemetry) =>
    _show(
      context,
      CaloriesDetailSheet(
        requestCalories: (context) async {
          final amount = await _number(
            context,
            title: 'Log active calories',
            label: 'kcal',
            initial: 100,
            min: 1,
            max: 10000,
          );
          return amount?.round();
        },
      ),
    );
void showHydrationDetailSheet(BuildContext context, DailyTelemetry telemetry) =>
    _show(context, const _WaterSheet());
void showSleepDetailSheet(BuildContext context, DailyTelemetry telemetry) =>
    _show(context, const _SleepSheet());

Future<double?> _number(
  BuildContext context, {
  required String title,
  required String label,
  required double initial,
  required double min,
  required double max,
}) async {
  var input = initial == initial.roundToDouble()
      ? initial.toInt().toString()
      : initial.toString();
  final key = GlobalKey<FormState>();
  final value = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Form(
        key: key,
        child: TextFormField(
          initialValue: input,
          onChanged: (value) => input = value,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label),
          validator: (text) {
            final n = double.tryParse(text ?? '');
            return n == null || !n.isFinite || n < min || n > max
                ? 'Enter $min–$max'
                : null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) {
              Navigator.pop(ctx, double.parse(input));
            }
          },
          child: const Text('Apply'),
        ),
      ],
    ),
  );
  return value;
}

Widget _description(String text) => Text(
  text,
  style: AppTypography.bodyMedium.copyWith(
    color: AppColors.platinum,
    height: 1.5,
  ),
);
Widget _error(String? error) => error == null
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          error,
          style: const TextStyle(fontSize: 13, color: AppColors.warning),
        ),
      );

class _WaterSheet extends ConsumerStatefulWidget {
  const _WaterSheet();
  @override
  ConsumerState<_WaterSheet> createState() => _WaterSheetState();
}

class _WaterSheetState extends ConsumerState<_WaterSheet> {
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  bool _busy = false;
  String? _errorText;
  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorText =
              'Could not save. Your entries have not changed. Try again.',
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final log = ref.watch(habitLogProvider);
    final day = log.day(_date);
    final notifier = ref.read(habitLogProvider.notifier);
    final local = MaterialLocalizations.of(context);
    return AppSheet(
      title: 'Hydration',
      busy: _busy,
      children: [
        ActivityDetailHero(
          dateLabel: DateUtils.isSameDay(_date, DateTime.now())
              ? 'Today'
              : local.formatMediumDate(_date),
          value: day.waterMl.toString(),
          unit: 'ml',
          caption: 'Daily goal: ${log.waterGoalMl} ml',
          accent: AppColors.activityWater,
          icon: Icons.water_drop_outlined,
          graphic: SizedBox(
            width: 80,
            height: 80,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: BentoMetricChart(
                    data: BentoChartData(BentoChartKind.water, [
                      day.waterMl / log.waterGoalMl,
                    ]),
                    color: AppColors.activityWater,
                    description:
                        '${(day.waterMl / log.waterGoalMl * 100).round()} percent of daily water goal',
                  ),
                ),
                const Icon(
                  Icons.water_drop_rounded,
                  color: AppColors.activityWater,
                  size: 26,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  final date = await showLiquidGlassDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (date != null && mounted) setState(() => _date = date);
                },
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(local.formatMediumDate(_date)),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final amount in [250, 500])
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() => notifier.addWater(amount, date: _date)),
                child: Text('+$amount ml'),
              ),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final n = await _number(
                        context,
                        title: 'Log water',
                        label: 'Milliliters',
                        initial: 350,
                        min: 1,
                        max: 5000,
                      );
                      if (n != null && mounted) {
                        await _run(
                          () => notifier.addWater(n.round(), date: _date),
                        );
                      }
                    },
              child: const Text('Custom'),
            ),
          ],
        ),
        TextButton.icon(
          onPressed: _busy || day.water.isEmpty
              ? null
              : () => _run(() => notifier.undoWater(date: _date)),
          icon: const Icon(Icons.undo_rounded),
          label: Text(
            day.water.isEmpty
                ? 'Nothing to undo'
                : 'Undo last ${day.water.last.ml} ml',
          ),
        ),
        _error(_errorText),
        const SizedBox(height: 8),
        Text('Entries', style: AppTypography.headlineSmall),
        const SizedBox(height: 10),
        if (day.water.isEmpty)
          _description('No water logged for this date.')
        else
          ActivityDetailSurface(
            accent: AppColors.activityWater,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (final entry in day.water.reversed)
                  _WaterEntryRow(entry: entry),
              ],
            ),
          ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  final n = await _number(
                    context,
                    title: 'Daily water goal',
                    label: 'Milliliters',
                    initial: log.waterGoalMl.toDouble(),
                    min: 250,
                    max: 10000,
                  );
                  if (n != null && mounted) {
                    await _run(() => notifier.setGoals(waterMl: n.round()));
                  }
                },
          child: const Text('Edit water goal'),
        ),
      ],
    );
  }
}

class _WaterEntryRow extends StatelessWidget {
  const _WaterEntryRow({required this.entry});
  final WaterEntry entry;

  @override
  Widget build(BuildContext context) {
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(entry.time));
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
    final timestamp = Text(time, style: AppTypography.bodySmall);
    return Semantics(
      label: '${entry.ml} milliliters, $time',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Icon(
                Icons.water_drop_outlined,
                color: AppColors.activityWater,
                size: 20,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Text(
                          entry.ml.toString(),
                          style: AppTypography.monoMedium,
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text('ml', style: AppTypography.bodyMedium),
                        ),
                      ],
                    ),
                    if (largeText) ...[const SizedBox(height: 4), timestamp],
                  ],
                ),
              ),
              if (!largeText) ...[const SizedBox(width: 12), timestamp],
            ],
          ),
        ),
      ),
    );
  }
}

class _SleepSheet extends ConsumerStatefulWidget {
  const _SleepSheet();
  @override
  ConsumerState<_SleepSheet> createState() => _SleepSheetState();
}

class _SleepSheetState extends ConsumerState<_SleepSheet> {
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  TimeOfDay _bed = const TimeOfDay(hour: 23, minute: 0),
      _wake = const TimeOfDay(hour: 7, minute: 0);
  final _duration = TextEditingController();
  bool _times = true, _busy = false;
  String? _feeling, _errorText;
  double get _hoursFromTimes {
    final minutes =
        (_wake.hour * 60 + _wake.minute - _bed.hour * 60 - _bed.minute + 1440) %
        1440;
    return minutes / 60;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final day = ref.read(habitLogProvider).day(_date);
    _times = day.bedtime != null || day.sleepHours == 0;
    _bed = day.bedtime == null
        ? const TimeOfDay(hour: 23, minute: 0)
        : TimeOfDay.fromDateTime(day.bedtime!);
    _wake = day.wakeTime == null
        ? const TimeOfDay(hour: 7, minute: 0)
        : TimeOfDay.fromDateTime(day.wakeTime!);
    _duration.text = (day.sleepHours > 0 ? day.sleepHours : _hoursFromTimes)
        .toStringAsFixed(2);
    _feeling = day.feeling;
    _errorText = null;
  }

  @override
  void dispose() {
    _duration.dispose();
    super.dispose();
  }

  Future<void> _pick(bool bed) async {
    final time = await showTimePicker(
      context: context,
      initialTime: bed ? _bed : _wake,
    );
    if (time != null && mounted) {
      setState(() {
        if (bed) {
          _bed = time;
        } else {
          _wake = time;
        }
        _duration.text = _hoursFromTimes.toStringAsFixed(2);
      });
    }
  }

  Future<void> _save() async {
    final hours = _times ? _hoursFromTimes : double.tryParse(_duration.text);
    if (hours == null || !hours.isFinite || hours <= 0 || hours > 24) {
      setState(
        () =>
            _errorText = 'Enter a duration greater than 0 and up to 24 hours.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _errorText = null;
    });
    final wake = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _wake.hour,
      _wake.minute,
    );
    final bed = wake.subtract(Duration(minutes: (hours * 60).round()));
    try {
      await ref
          .read(habitLogProvider.notifier)
          .saveSleep(
            date: _date,
            hours: hours,
            bedtime: _times ? bed : null,
            wakeTime: _times ? wake : null,
            feeling: _feeling ?? 'Not set',
          );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _errorText =
              'Could not save sleep. Your entry is still here; try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final goal = ref.watch(habitLogProvider.select((s) => s.sleepGoalHours));
    final local = MaterialLocalizations.of(context);
    final hours = _times
        ? _hoursFromTimes
        : double.tryParse(_duration.text) ?? 0;
    final validDuration = hours.isFinite && hours >= 0;
    final progress = validDuration ? (hours / goal).clamp(0.0, 1.0) : 0.0;
    return AppSheet(
      title: 'Log sleep',
      busy: _busy,
      children: [
        _description('Night ending on'),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  final date = await showLiquidGlassDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (date != null && mounted) {
                    setState(() {
                      _date = date;
                      _load();
                    });
                  }
                },
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(local.formatMediumDate(_date)),
        ),
        const SizedBox(height: 16),
        ActivityDetailHero(
          dateLabel: 'Sleep duration',
          value: validDuration ? hours.toStringAsFixed(1) : '—',
          unit: 'hours',
          caption: 'Goal: ${goal.toStringAsFixed(1)} hours',
          accent: AppColors.activitySleep,
          icon: Icons.bedtime_outlined,
          graphic: SizedBox(
            width: 96,
            height: 48,
            child: BentoMetricChart(
              data: BentoChartData(BentoChartKind.sleep, [progress]),
              color: AppColors.activitySleep,
              description:
                  '${(progress * 100).round()} percent of sleep duration goal. Not sleep stages.',
            ),
          ),
        ),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Bed & wake')),
            ButtonSegment(value: false, label: Text('Duration')),
          ],
          selected: {_times},
          onSelectionChanged: _busy
              ? null
              : (s) => setState(() {
                  if (s.first) {
                    final total = ((double.tryParse(_duration.text) ?? 8) * 60)
                        .round()
                        .clamp(1, 1439);
                    final bedMinutes =
                        (_wake.hour * 60 + _wake.minute - total + 1440) % 1440;
                    _bed = TimeOfDay(
                      hour: bedMinutes ~/ 60,
                      minute: bedMinutes % 60,
                    );
                  } else {
                    _duration.text = _hoursFromTimes.toStringAsFixed(2);
                  }
                  _times = s.first;
                }),
        ),
        const SizedBox(height: 18),
        if (_times)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _pick(true),
                icon: const Icon(Icons.bedtime_outlined),
                label: Text('Bedtime ${local.formatTimeOfDay(_bed)}'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _pick(false),
                icon: const Icon(Icons.wb_sunny_outlined),
                label: Text('Wake ${local.formatTimeOfDay(_wake)}'),
              ),
            ],
          )
        else
          TextField(
            controller: _duration,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Hours slept',
              helperText: 'For example, 7.5 means 7 hours 30 minutes',
            ),
          ),
        const SizedBox(height: 20),
        Text('How did you feel?', style: AppTypography.headlineSmall),
        const SizedBox(height: 4),
        Text('Optional', style: AppTypography.bodySmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final feeling in ['Rested', 'Okay', 'Tired'])
              ChoiceChip(
                label: Text(feeling),
                selected: _feeling == feeling,
                onSelected: _busy
                    ? null
                    : (selected) =>
                          setState(() => _feeling = selected ? feeling : null),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Manual sleep logs do not measure sleep stages or sleep quality.',
          style: AppTypography.bodySmall.copyWith(height: 1.5),
        ),
        _error(_errorText),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'SAVING…' : 'SAVE SLEEP'),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  final n = await _number(
                    context,
                    title: 'Sleep goal',
                    label: 'Hours',
                    initial: goal,
                    min: 1,
                    max: 16,
                  );
                  if (n != null) {
                    try {
                      await ref
                          .read(habitLogProvider.notifier)
                          .setGoals(sleepHours: n);
                    } catch (_) {
                      if (mounted) {
                        setState(
                          () => _errorText = 'Could not save goal. Try again.',
                        );
                      }
                    }
                  }
                },
          child: const Text('Edit sleep goal'),
        ),
      ],
    );
  }
}
