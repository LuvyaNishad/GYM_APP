import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/persistence_feedback.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../onboarding/providers/onboarding_provider.dart';
import '../../workout_session/providers/active_session_provider.dart';
import '../providers/app_tour_provider.dart';

/// Optional entry for established installs and interrupted walkthroughs.
class AppTourPrompt extends ConsumerWidget {
  const AppTourPrompt({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tour = ref.watch(appTourProvider);
    final retryStart = tour.shouldAutoStart && tour.error != null;
    final auth = ref.watch(authProvider);
    final needsAccountChoice =
        ref.watch(accountChoicePendingProvider) &&
        !(auth.status == AuthStatus.authenticated && !auth.isAnonymous);
    if (!(tour.showInvitation || tour.canContinue || retryStart) ||
        ref.watch(activeSessionProvider.select((state) => state.isActive)) ||
        !ref.watch(onboardingCompleteProvider) ||
        needsAccountChoice) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.explore_outlined, color: AppColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tour.canContinue ? 'PICK UP YOUR TOUR' : 'MEET AEON',
                    style: AppTypography.titleLarge,
                  ),
                ),
                if (tour.showInvitation)
                  IconButton(
                    tooltip: 'Dismiss tour invitation',
                    onPressed: tour.busy
                        ? null
                        : () async {
                            final saved = await ref
                                .read(appTourProvider.notifier)
                                .dismissInvitation();
                            if (!saved && context.mounted) {
                              showAppFeedback(
                                context,
                                'Could not save tour progress. Please try again.',
                              );
                            }
                          },
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              retryStart
                  ? 'The tour could not start. Try again whenever you are ready.'
                  : tour.canContinue
                  ? 'Continue where you left off, or explore at your own pace.'
                  : 'A quick look at your workouts, progress and tools.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: tour.busy
                    ? null
                    : () async {
                        if (ModalRoute.of(context)?.isCurrent == false) return;
                        final controller = ref.read(appTourProvider.notifier);
                        final saved = tour.canContinue
                            ? await controller.start(resume: true)
                            : await controller.openChoice();
                        if (!saved && context.mounted) {
                          showAppFeedback(
                            context,
                            'Could not start the tour. Please try again.',
                          );
                        }
                      },
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(tour.canContinue ? 'Continue tour' : 'Start tour'),
              ),
            ),
            if (tour.canContinue && tour.mode != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: tour.busy
                      ? null
                      : () async {
                          if (ModalRoute.of(context)?.isCurrent == false) {
                            return;
                          }
                          final saved = await ref
                              .read(appTourProvider.notifier)
                              .openChoice();
                          if (!saved && context.mounted) {
                            showAppFeedback(
                              context,
                              'Could not start the tour. Please try again.',
                            );
                          }
                        },
                  child: const Text('Choose another tour'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
