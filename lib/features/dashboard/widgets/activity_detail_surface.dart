import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/glass_card.dart';
import 'bento_edge_glow.dart';

/// The expanded counterpart of a dashboard metric: the same dark glass and
/// local bottom lighting, with enough unlit space for readable data and labels.
class ActivityDetailSurface extends StatelessWidget {
  const ActivityDetailSurface({
    super.key,
    required this.accent,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Color accent;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => GlassCard(
    blur: true,
    border: false,
    repaintBoundary: true,
    gradient: const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [AppColors.background, AppColors.background],
    ),
    surfacePainter: BentoEdgeGlowPainter(
      placement: BentoGlowPlacement.bottomCenter,
      color: accent,
      intensity: .55,
      maxGlowHeight: 84,
    ),
    padding: padding,
    child: child,
  );
}

class ActivityDetailHero extends StatelessWidget {
  const ActivityDetailHero({
    super.key,
    required this.dateLabel,
    required this.value,
    required this.unit,
    required this.caption,
    required this.accent,
    required this.icon,
    this.valueKey,
    this.graphic,
  });

  final String dateLabel, value, unit, caption;
  final Color accent;
  final IconData icon;
  final Key? valueKey;
  final Widget? graphic;

  @override
  Widget build(BuildContext context) => ActivityDetailSurface(
    accent: accent,
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
        final summary = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(dateLabel, style: AppTypography.bodyMedium),
                ),
                if (graphic == null) ...[
                  const SizedBox(width: 8),
                  Icon(icon, size: 20, color: accent),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  value,
                  key: valueKey,
                  style: AppTypography.monoLarge.copyWith(
                    fontSize: largeText ? 32 : 40,
                    height: 1.15,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    unit,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(caption, style: AppTypography.bodySmall.copyWith(height: 1.5)),
          ],
        );
        if (graphic == null) return summary;
        if (largeText || constraints.maxWidth < 290) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              summary,
              const SizedBox(height: 16),
              Align(alignment: Alignment.centerRight, child: graphic),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: summary),
            const SizedBox(width: 18),
            graphic!,
          ],
        );
      },
    ),
  );
}

/// Filter controls move to their own row before they can crowd the heading.
class ActivityHistoryHeader extends StatelessWidget {
  const ActivityHistoryHeader({
    super.key,
    required this.title,
    required this.periods,
    required this.selected,
    required this.onSelected,
    required this.accent,
  });

  final String title;
  final List<int> periods;
  final int selected;
  final ValueChanged<int> onSelected;
  final Color accent;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final heading = Text(title, style: AppTypography.headlineSmall);
      final filters = Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final days in periods)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                foregroundColor: selected == days
                    ? accent
                    : AppColors.textMuted,
                backgroundColor: selected == days
                    ? accent.withValues(alpha: .10)
                    : Colors.transparent,
              ),
              onPressed: () => onSelected(days),
              child: Text(
                days == 0 ? 'All' : '${days}d',
                style: AppTypography.bodySmall.copyWith(
                  color: selected == days ? accent : AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      );
      if (constraints.maxWidth < 360 ||
          MediaQuery.textScalerOf(context).scale(16) > 22) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [heading, const SizedBox(height: 8), filters],
        );
      }
      return Row(
        children: [
          Expanded(child: heading),
          filters,
        ],
      );
    },
  );
}
