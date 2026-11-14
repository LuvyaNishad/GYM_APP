import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/glass_card.dart';
import '../models/app_tour_mode.dart';
import '../models/app_tour_step.dart';

class AppTourChoice extends StatelessWidget {
  const AppTourChoice({
    super.key,
    required this.onChoose,
    required this.onSkip,
    this.busy = false,
    this.error,
  });
  final ValueChanged<AppTourMode> onChoose;
  final VoidCallback onSkip;
  final bool busy;
  final String? error;

  @override
  Widget build(BuildContext context) => Semantics(
    scopesRoute: true,
    namesRoute: true,
    explicitChildNodes: true,
    label: 'Choose an app tour',
    child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!busy) onSkip();
        },
      },
      child: FocusTraversalGroup(
        child: FocusScope(
          autofocus: true,
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ModalBarrier(
                  dismissible: false,
                  color: Color(0xBF000000),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: GlassCard(
                          blur: true,
                          padding: EdgeInsets.zero,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  8,
                                  10,
                                  0,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'EXPLORE AEON',
                                        style: AppTypography.labelSmall
                                            .copyWith(
                                              color: AppColors.primary,
                                              letterSpacing: 2,
                                            ),
                                      ),
                                    ),
                                    TextButton(
                                      key: const ValueKey('tour-skip'),
                                      onPressed: busy ? null : onSkip,
                                      child: const Text('Skip'),
                                    ),
                                  ],
                                ),
                              ),
                              if (MediaQuery.textScalerOf(context).scale(1) >
                                  1.3)
                                const Padding(
                                  padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                                  child: Text(
                                    'Scroll to see both options',
                                    style: AppTypography.labelSmall,
                                  ),
                                ),
                              Flexible(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    8,
                                    20,
                                    20,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const Text(
                                        'How would you like to explore?',
                                        style: AppTypography.displayMedium,
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'Learn the basics step by step, or get a quick overview and explore at your own pace.',
                                        style: AppTypography.bodyMedium,
                                      ),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'Tour examples are read-only. Your workouts stay as they are.',
                                        style: AppTypography.bodySmall,
                                      ),
                                      const SizedBox(height: 24),
                                      _choice(
                                        AppTourMode.detailed,
                                        'Detailed tour',
                                        'Build and start a workout, change sets, use rest tools and save your progress.',
                                        '${detailedAppTourSteps.length} guided stops',
                                        Icons.school_outlined,
                                      ),
                                      const SizedBox(height: 12),
                                      _choice(
                                        AppTourMode.overview,
                                        'Look around myself',
                                        'The quick overview of Home, Workouts, Exercises, History and Account.',
                                        '${appTourSteps.length} quick stops',
                                        Icons.explore_outlined,
                                      ),
                                      if (error != null) ...[
                                        const SizedBox(height: 16),
                                        Semantics(
                                          liveRegion: true,
                                          child: Text(
                                            error!,
                                            style: AppTypography.bodySmall
                                                .copyWith(
                                                  color: AppColors.warning,
                                                ),
                                          ),
                                        ),
                                      ],
                                      if (busy) ...[
                                        const SizedBox(height: 16),
                                        const Center(
                                          child: SizedBox.square(
                                            dimension: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _choice(
    AppTourMode mode,
    String title,
    String body,
    String count,
    IconData icon,
  ) => OutlinedButton(
    key: ValueKey('tour-choice-${mode.name}'),
    onPressed: busy ? null : () => onChoose(mode),
    style: OutlinedButton.styleFrom(
      padding: const EdgeInsets.all(16),
      foregroundColor: AppColors.textPrimary,
      backgroundColor: mode == AppTourMode.detailed
          ? AppColors.selectedSurface
          : AppColors.background,
      side: BorderSide(
        color: mode == AppTourMode.detailed
            ? AppColors.primary
            : AppColors.subtleBorder,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 24, color: AppColors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTypography.headlineSmall),
              const SizedBox(height: 6),
              Text(body, style: AppTypography.bodySmall),
              const SizedBox(height: 10),
              Text(
                count,
                style: AppTypography.monoSmall.copyWith(
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
