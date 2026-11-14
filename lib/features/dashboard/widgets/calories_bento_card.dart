import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/daily_telemetry_model.dart';
import 'activity_metric_card.dart';
import 'bento_edge_glow.dart';
import 'bento_metric_chart.dart';
import '../../../core/theme/app_colors.dart';
import 'telemetry_detail_sheets.dart';
import '../../../core/providers/local_date_provider.dart';
import '../providers/habit_log_provider.dart';
import '../providers/calorie_history_provider.dart';

class CaloriesBentoCard extends ConsumerWidget {
  const CaloriesBentoCard({super.key, this.telemetry, this.onTap});
  final DailyTelemetry? telemetry;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = telemetry != null
        ? (
            telemetry!.calories,
            telemetry!.caloriesRecorded,
            telemetry!.caloriesSource,
          )
        : ref.watch(
            dailyTelemetryProvider.select(
              (t) => (t.calories, t.caloriesRecorded, t.caloriesSource),
            ),
          );
    final now = ref.watch(localDateProvider);
    final history = ref.watch(
      habitLogProvider.select((log) => CalorieHistory.fromLog(log, now, 7)),
    );
    final values = <double?>[
      ...history.values.take(6).map((v) => v?.toDouble()),
      metrics.$2 ? metrics.$1.toDouble() : null,
    ];
    return ActivityMetricCard(
      accent: AppColors.activityCalories,
      chart: BentoChartData(BentoChartKind.calories, values),
      chartDescription:
          'Active calories over seven days. Missing days are gaps.',
      title: 'Calories',
      glowPlacement: BentoGlowPlacement.nearRight,
      icon: Icons.local_fire_department_outlined,
      value: metrics.$2 ? '${metrics.$1} kcal' : '—',
      unit: 'kcal',
      caption: metrics.$2
          ? 'Active burn · ${metrics.$3 ?? 'Manual log'}'
          : 'No active burn logged',
      onTap:
          onTap ??
          () => showCaloriesDetailSheet(
            context,
            telemetry ?? ref.read(dailyTelemetryProvider),
          ),
    );
  }
}
