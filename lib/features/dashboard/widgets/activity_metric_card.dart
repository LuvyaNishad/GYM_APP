import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/glass_card.dart';
import 'bento_edge_glow.dart';
import 'bento_metric_chart.dart';

class ActivityMetricCard extends StatelessWidget {
  const ActivityMetricCard({
    super.key,
    required this.title,
    required this.icon,
    required this.value,
    required this.caption,
    required this.onTap,
    this.unit,
    this.progress,
    this.chart,
    this.chartDescription = '',
    this.accent = AppColors.primary,
    this.glowPlacement = BentoGlowPlacement.nearLeft,
  });
  final String title, value, caption;
  final String? unit;
  final IconData icon;
  final VoidCallback onTap;
  final double? progress;
  final BentoChartData? chart;
  final String chartDescription;
  final Color accent;
  final BentoGlowPlacement glowPlacement;
  @override
  Widget build(BuildContext context) => GlassCard(
    onTap: onTap,
    border: false,
    blur: true,
    sharedBackdrop: true,
    repaintBoundary: true,
    gradient: const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [AppColors.background, AppColors.background],
    ),
    borderColor: AppColors.steel,
    surfacePainter: BentoEdgeGlowPainter(
      placement: glowPlacement,
      color: accent,
    ),
    padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 350 ? 12 : 16),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: chart == null ? 80 : 144),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _header(context),
              const SizedBox(height: 12),
              _metricValue(),
              const SizedBox(height: 4),
              Text(
                caption,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ],
          ),
          if (chart != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: BentoMetricChart(
                      data: chart!,
                      color: accent,
                      description: chartDescription,
                    ),
                  ),
                ),
              ),
            )
          else if (progress != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(
                value: progress!.clamp(0, 1),
                minHeight: 3,
                color: AppColors.platinum,
                backgroundColor: AppColors.steel,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _metricValue() {
    final style = AppTypography.monoMedium.copyWith(
      fontSize: 23,
      fontWeight: FontWeight.w700,
    );
    final suffix = unit == null ? null : ' $unit';
    if (suffix == null || !value.endsWith(suffix)) {
      return Text(value, style: style);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: value.substring(0, value.length - suffix.length)),
          TextSpan(
            text: suffix,
            style: AppTypography.bodyMedium.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
      style: style,
    );
  }

  Widget _header(BuildContext context) {
    final label = Text(
      title,
      style: AppTypography.bodyMedium.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
    );
    // Keep full labels and numbers readable at accessibility text sizes.
    // The graphic has its own space, so it never competes with this header.
    if (MediaQuery.textScalerOf(context).scale(13) > 20) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(height: 6),
          label,
        ],
      );
    }
    return Row(
      children: [
        Icon(icon, size: 18, color: accent),
        const SizedBox(width: 7),
        Expanded(child: label),
        if (chart == null)
          const Icon(
            Icons.chevron_right_rounded,
            size: 16,
            color: AppColors.platinum,
          ),
      ],
    );
  }
}
