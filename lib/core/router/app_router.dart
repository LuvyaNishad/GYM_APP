import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/authentication/screens/login_screen.dart';
import '../../features/authentication/providers/auth_provider.dart';
import '../../features/authentication/screens/signup_screen.dart';
import '../../features/dashboard/screens/dashboard_screen.dart';
import '../../features/app_tour/widgets/app_tour_host.dart';
import '../../features/workout_builder/screens/workout_builder_screen.dart';
import '../../features/workout_session/screens/workout_session_screen.dart';
import '../../features/recovery/screens/recovery_screen.dart';
import '../../features/history/screens/history_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
// ── New features ──────────────────────────────────────────────────────────────
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../features/exercise_library/models/exercise_library_item.dart';
import '../../features/exercise_library/screens/exercise_detail_screen.dart';
import '../../features/exercise_library/screens/exercise_library_screen.dart';
import '../../features/workout_builder/screens/routine_library_screen.dart';
import '../../features/health_tracking/screens/health_tracking_screen.dart';
import '../../features/onboarding/providers/onboarding_provider.dart';
import '../../shared/widgets/app_shell.dart';
import '../../shared/widgets/deferred_tab.dart';
import '../../shared/widgets/retained_swipe_tabs.dart';
import '../../state/app_providers.dart';
import '../constants/app_constants.dart';

/// The app's [GoRouter], with its start location resolved from persisted state.
///
/// If onboarding has not been completed, routes directly to [AppConstants.routeOnboarding].
/// New setup resumes at account choice until the user signs in or selects guest.
/// Existing completed installs keep their Home entry.
final routerProvider = Provider<GoRouter>((ref) {
  ref.keepAlive();
  // Resolve once per owner workspace; do not dispose a live router on save.
  final isComplete = ref.read(onboardingCompleteProvider);
  final auth = ref.read(authProvider);
  final needsAccount =
      ref.read(accountChoicePendingProvider) &&
      !(auth.status == AuthStatus.authenticated && !auth.isAnonymous);
  final router = AppRouter.build(
    initialLocation: isComplete
        ? (needsAccount ? AppConstants.routeLogin : AppConstants.routeDashboard)
        : AppConstants.routeOnboarding,
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Central [GoRouter] configuration for AEON.
///
/// All routes are declared here. Feature teams should NOT create their own
/// routers; add named sub-routes to the appropriate [GoRoute] instead.
final class AppRouter {
  AppRouter._();

  static GoRouter build({
    String initialLocation = AppConstants.routeDashboard,
  }) {
    final tourPageKeys = List.generate(5, (_) => GlobalKey());
    final tourRouteChanges = ValueNotifier<int>(0);
    AppTourRouteObserver tourObserver() =>
        AppTourRouteObserver(() => tourRouteChanges.value++);
    return GoRouter(
      initialLocation: initialLocation,
      debugLogDiagnostics: kDebugMode,
      observers: [tourObserver()],
      routes: [
        // ── Main tabs ───────────────────────────────────────────────────────
        // Wrapped in the shell so the floating nav pill persists across tab
        // switches instead of being rebuilt per screen.
        // Secondary navigators preload only DeferredTab wrappers. Their
        // expensive screen trees warm individually after Home's first frame.
        StatefulShellRoute(
          navigatorContainerBuilder: (context, navigationShell, children) =>
              Consumer(
                builder: (context, ref, _) => RetainedSwipeTabs(
                  currentIndex: navigationShell.currentIndex,
                  selectionSignal: TabSelectionIntent.maybeOf(context),
                  children: children,
                  onSelected: (index) {
                    ref.read(bottomNavIndexProvider.notifier).select(index);
                    navigationShell.goBranch(index);
                  },
                ),
              ),
          builder:
              (
                BuildContext context,
                GoRouterState state,
                StatefulNavigationShell navigationShell,
              ) => AppShell.navigation(
                navigationShell: navigationShell,
                tourPageKeys: tourPageKeys,
                tourRouteChanges: tourRouteChanges,
              ),
          branches: [
            StatefulShellBranch(
              observers: [tourObserver()],
              routes: [
                GoRoute(
                  path: AppConstants.routeDashboard,
                  name: 'dashboard',
                  builder: (BuildContext context, GoRouterState state) =>
                      KeyedSubtree(
                        key: tourPageKeys[0],
                        child: const DashboardScreen(),
                      ),
                ),
              ],
            ),
            StatefulShellBranch(
              preload: true,
              observers: [tourObserver()],
              routes: [
                GoRoute(
                  path: AppConstants.routeWorkoutBuilder,
                  name: 'workout-builder',
                  builder: (BuildContext context, GoRouterState state) =>
                      KeyedSubtree(
                        key: tourPageKeys[1],
                        child: const DeferredTab(
                          index: 1,
                          child: WorkoutBuilderScreen(),
                        ),
                      ),
                ),
              ],
            ),
            StatefulShellBranch(
              preload: true,
              observers: [tourObserver()],
              routes: [
                GoRoute(
                  path: AppConstants.routeExerciseLibrary,
                  name: 'exercise-library',
                  builder: (BuildContext context, GoRouterState state) =>
                      KeyedSubtree(
                        key: tourPageKeys[2],
                        child: const DeferredTab(
                          index: 2,
                          child: ExerciseLibraryScreen(),
                        ),
                      ),
                ),
              ],
            ),
            StatefulShellBranch(
              preload: true,
              observers: [tourObserver()],
              routes: [
                GoRoute(
                  path: AppConstants.routeAnalytics,
                  name: 'analytics',
                  builder: (BuildContext context, GoRouterState state) =>
                      KeyedSubtree(
                        key: tourPageKeys[3],
                        child: const DeferredTab(
                          index: 3,
                          child: HistoryScreen(),
                        ),
                      ),
                ),
              ],
            ),
            StatefulShellBranch(
              preload: true,
              observers: [tourObserver()],
              routes: [
                GoRoute(
                  path: AppConstants.routeProfile,
                  name: 'profile',
                  builder: (BuildContext context, GoRouterState state) =>
                      KeyedSubtree(
                        key: tourPageKeys[4],
                        child: const DeferredTab(
                          index: 4,
                          child: ProfileScreen(),
                        ),
                      ),
                ),
              ],
            ),
          ],
        ),

        // ── Auth (no nav pill) ──────────────────────────────────────────────
        GoRoute(
          path: AppConstants.routeLogin,
          name: 'login',
          builder: (BuildContext context, GoRouterState state) =>
              const LoginScreen(),
        ),
        GoRoute(
          path: AppConstants.routeSignup,
          name: 'signup',
          builder: (BuildContext context, GoRouterState state) =>
              const SignupScreen(),
        ),

        // ── Onboarding (no nav pill) ────────────────────────────────────────
        GoRoute(
          path: AppConstants.routeOnboarding,
          name: 'onboarding',
          builder: (BuildContext context, GoRouterState state) =>
              const OnboardingScreen(),
        ),

        // ── Full-screen: distraction-free OLED session ──────────────────────
        GoRoute(
          path: AppConstants.routeWorkoutSession,
          name: 'workout-session',
          builder: (BuildContext context, GoRouterState state) =>
              const WorkoutSessionScreen(),
        ),

        // ── Detail screens pushed from a tab ────────────────────────────────
        GoRoute(
          path: AppConstants.routeRecovery,
          name: 'recovery',
          builder: (BuildContext context, GoRouterState state) =>
              const RecoveryScreen(),
        ),
        GoRoute(
          path: AppConstants.routeHealthTracking,
          name: 'health-tracking',
          builder: (BuildContext context, GoRouterState state) =>
              const HealthTrackingScreen(),
        ),
        GoRoute(
          path: AppConstants.routeExerciseDetail,
          name: 'exercise-detail',
          builder: (BuildContext context, GoRouterState state) {
            final exercise = state.extra is ExerciseLibraryItem
                ? state.extra as ExerciseLibraryItem
                : null;
            final exerciseId = state.uri.queryParameters['id'];
            return ExerciseDetailScreen(
              exercise: exercise,
              exerciseId: exerciseId,
            );
          },
        ),
        GoRoute(
          path: AppConstants.routeRoutineLibrary,
          name: 'routine-library',
          builder: (BuildContext context, GoRouterState state) =>
              const RoutineLibraryScreen(),
        ),
      ],

      // ── Error Page ────────────────────────────────────────────────────────
      errorBuilder: (BuildContext context, GoRouterState state) => Scaffold(
        body: Center(
          child: Text(
            'Route not found: ${state.uri.path}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ),
    );
  }
}
