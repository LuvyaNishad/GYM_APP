import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/daily_telemetry_model.dart';
import 'activity_metric_card.dart';
import 'bento_edge_glow.dart';
import 'bento_metric_chart.dart';
import '../../../core/theme/app_colors.dart';
import 'telemetry_detail_sheets.dart';

class SleepBentoCard extends ConsumerWidget {
  const SleepBentoCard({super.key, this.telemetry, this.onTap});
  final DailyTelemetry? telemetry;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = telemetry != null
        ? (
            telemetry!.sleepHours,
            telemetry!.sleepRecorded,
            telemetry!.sleepSource,
            telemetry!.sleepProgress,
          )
        : ref.watch(
            dailyTelemetryProvider.select(
              (t) => (
                t.sleepHours,
                t.sleepRecorded,
                t.sleepSource,
                t.sleepProgress,
              ),
            ),
          );
    return ActivityMetricCard(
      accent: AppColors.activitySleep,
      chart: BentoChartData(BentoChartKind.sleep, [
        metrics.$2 ? metrics.$4 : null,
      ]),
      chartDescription: metrics.$2
          ? 'Sleep duration toward your sleep goal.'
          : 'No sleep duration recorded.',
      title: 'Sleep',
      glowPlacement: BentoGlowPlacement.farRight,
      icon: Icons.bedtime_outlined,
      value: metrics.$2 ? '${metrics.$1.toStringAsFixed(1)} h' : '—',
      unit: 'h',
      caption: metrics.$2
          ? '${metrics.$3 ?? 'Manual log'} · last night'
          : 'No sleep logged',
      progress: metrics.$2 ? metrics.$4 : null,
      onTap:
          onTap ??
          () => showSleepDetailSheet(
            context,
            telemetry ?? ref.read(dailyTelemetryProvider),
          ),
    );
  }
}
