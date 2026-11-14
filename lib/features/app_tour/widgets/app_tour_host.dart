import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/glass_nav_pill.dart';
import '../../authentication/providers/auth_provider.dart';
import '../../onboarding/providers/onboarding_provider.dart';
import '../../workout_session/providers/active_session_provider.dart';
import '../providers/app_tour_provider.dart';
import '../models/app_tour_step.dart';
import 'app_tour_anchor.dart';
import 'app_tour_choice.dart';
import 'app_tour_overlay.dart';

/// Keeps the tour on the existing tab navigators, outside screen data/actions.
class AppTourHost extends ConsumerStatefulWidget {
  const AppTourHost({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
    required this.child,
    this.pageKey,
    this.navKey,
    this.routeChanges,
  });

  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final Widget child;
  final GlobalKey? pageKey, navKey;
  final Listenable? routeChanges;

  @override
  ConsumerState<AppTourHost> createState() => _AppTourHostState();
}

class _AppTourHostState extends ConsumerState<AppTourHost>
    with WidgetsBindingObserver {
  bool _queued = false, _foreground = true, _wasActive = false;
  (AppTourMode?, int)? _shownStop, _revealedStop;
  bool _revealing = false;
  Rect? _target;
  late final AppTourNotifier _controller;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(appTourProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    widget.routeChanges?.addListener(_queue);
  }

  @override
  void didUpdateWidget(AppTourHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.routeChanges != widget.routeChanges) {
      oldWidget.routeChanges?.removeListener(_queue);
      widget.routeChanges?.addListener(_queue);
    }
    _queue();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      ref.read(appTourProvider.notifier).interrupt();
    }
    _queue();
  }

  bool get _ready =>
      _foreground &&
      ref.read(onboardingCompleteProvider) &&
      !_needsAccountChoice &&
      !ref.read(activeSessionProvider).isActive;

  bool get _needsAccountChoice {
    final auth = ref.read(authProvider);
    return ref.read(accountChoicePendingProvider) &&
        !(auth.status == AuthStatus.authenticated && !auth.isAnonymous);
  }

  bool get _visible {
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    final pageContext = widget.pageKey?.currentContext;
    if (pageContext != null && ModalRoute.of(pageContext)?.isCurrent == false) {
      return false;
    }
    final router = GoRouter.maybeOf(context);
    if (router == null) return true;
    final path = router.routeInformationProvider.value.uri.path;
    return kNavPillTabs.any((tab) => tab.route == path);
  }

  void _queue() {
    if (_queued || !mounted) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (mounted) unawaited(_reconcile());
    });
  }

  Future<void> _reconcile() async {
    final tour = ref.read(appTourProvider);
    final controller = ref.read(appTourProvider.notifier);
    if (!_ready || !_visible) {
      if (tour.isActive) controller.interrupt();
      return;
    }
    if (!tour.registered) {
      if (!tour.busy && tour.error == null) {
        await controller.initialize(isNewUser: false);
      }
      return;
    }
    if (tour.shouldAutoStart &&
        tour.error == null &&
        widget.currentIndex == 0) {
      await controller.openChoice(automatic: true);
      return;
    }
    if (tour.isActive) {
      _wasActive = true;
      final stop = (tour.mode, tour.step);
      if (_shownStop != stop || widget.currentIndex != tour.tabIndex) {
        _shownStop = stop;
        _revealedStop = null;
        if (_target != null) setState(() => _target = null);
        FocusManager.instance.primaryFocus?.unfocus();
        widget.onSelectTab(tour.tabIndex);
        unawaited(
          Future<void>.delayed(const Duration(milliseconds: 350), () {
            if (mounted) _queue();
          }),
        );
        return;
      }
      if (tour.isChoosing) return;
      final target = appTourStepsFor(tour.mode)[tour.step].target;
      if (target != null && _revealedStop != stop && !_revealing) {
        _revealing = true;
        try {
          await _reveal(target, stop);
        } finally {
          _revealing = false;
        }
        if (!mounted ||
            !ref.read(appTourProvider).isActive ||
            (ref.read(appTourProvider).mode, ref.read(appTourProvider).step) !=
                stop) {
          return;
        }
      }
      _measure(tour.tabIndex);
    } else if (_wasActive) {
      _wasActive = false;
      _shownStop = null;
      _revealedStop = null;
      FocusManager.instance.primaryFocus?.unfocus();
      widget.onSelectTab(0);
    }
  }

  Future<void> _reveal(AppTourTarget target, (AppTourMode?, int) stop) async {
    final key = ref.read(appTourTargetsProvider).keyFor(target);
    if (target == AppTourTarget.routineLibrary) {
      final scroll = ref.read(appTourWorkoutScrollProvider);
      for (
        var attempt = 0;
        key.currentContext == null && attempt < 5;
        attempt++
      ) {
        if (!mounted ||
            !scroll.hasClients ||
            !ref.read(appTourProvider).isActive ||
            (ref.read(appTourProvider).mode, ref.read(appTourProvider).step) !=
                stop) {
          return;
        }
        final next = (scroll.offset + 240).clamp(
          0.0,
          scroll.position.maxScrollExtent,
        );
        if (next == scroll.offset) break;
        scroll.jumpTo(next);
        await WidgetsBinding.instance.endOfFrame;
      }
    }
    if (!mounted ||
        !ref.read(appTourProvider).isActive ||
        (ref.read(appTourProvider).mode, ref.read(appTourProvider).step) !=
            stop) {
      return;
    }
    final targetContext = key.currentContext;
    if (targetContext != null && targetContext.mounted) {
      await Scrollable.ensureVisible(targetContext, alignment: .08);
    }
    _revealedStop = stop;
  }

  void _measure(int index) {
    final nav = widget.navKey?.currentContext?.findRenderObject();
    final host = context.findRenderObject();
    if (nav is! RenderBox || host is! RenderBox || !nav.hasSize) return;
    final origin = host.globalToLocal(nav.localToGlobal(Offset.zero));
    final slotWidth = (nav.size.width - 8) / kNavPillTabs.length;
    var rect = Rect.fromLTWH(
      origin.dx + 4 + slotWidth * index,
      origin.dy + 4,
      slotWidth,
      nav.size.height - 8,
    );
    final tour = ref.read(appTourProvider);
    if (!tour.isChoosing && tour.mode == AppTourMode.detailed) {
      final target = appTourStepsFor(tour.mode)[tour.step].target;
      final box = target == null
          ? null
          : ref
                .read(appTourTargetsProvider)
                .keyFor(target)
                .currentContext
                ?.findRenderObject();
      if (box is RenderBox && box.hasSize && box.attached) {
        final position = host.globalToLocal(box.localToGlobal(Offset.zero));
        final section = position & box.size;
        if (section.top >= MediaQuery.paddingOf(context).top &&
            section.bottom <= host.size.height &&
            section.left >= 0 &&
            section.right <= host.size.width &&
            section.height > 0) {
          rect = section.inflate(4);
        }
      }
    }
    if (_target != rect && mounted) setState(() => _target = rect);
  }

  Future<void> _skip() async {
    final controller = ref.read(appTourProvider.notifier);
    if (!await controller.skip() && mounted) {
      // An optional guide stays escapable even if local storage is unavailable.
      controller.interrupt();
    }
  }

  @override
  void dispose() {
    widget.routeChanges?.removeListener(_queue);
    WidgetsBinding.instance.removeObserver(this);
    scheduleMicrotask(_controller.interrupt);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tour = ref.watch(appTourProvider);
    ref.watch(onboardingCompleteProvider);
    ref.watch(accountChoicePendingProvider);
    ref.watch(
      authProvider.select((state) => (state.status, state.isAnonymous)),
    );
    ref.watch(activeSessionProvider.select((state) => state.isActive));
    _queue();
    final active = tour.isActive && _ready && _visible;
    return PopScope(
      canPop: !active,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && active) {
          ref.read(appTourProvider.notifier).interrupt();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: active,
            child: ExcludeSemantics(
              excluding: active,
              child: AbsorbPointer(absorbing: active, child: widget.child),
            ),
          ),
          if (active && tour.isChoosing)
            AppTourChoice(
              busy: tour.busy,
              error: tour.error,
              onChoose: (mode) =>
                  ref.read(appTourProvider.notifier).chooseMode(mode),
              onSkip: () => unawaited(_skip()),
            ),
          if (active && !tour.isChoosing)
            AppTourOverlay(
              step: tour.step,
              mode: tour.mode!,
              targetRect: _target,
              busy: tour.busy,
              error: tour.error,
              onNext: () => ref.read(appTourProvider.notifier).next(),
              onBack: () => ref.read(appTourProvider.notifier).back(),
              onSkip: () => unawaited(_skip()),
            ),
        ],
      ),
    );
  }
}

/// Notifies the host about branch-local dialogs as well as root routes.
class AppTourRouteObserver extends NavigatorObserver {
  AppTourRouteObserver(this.onChanged);
  final VoidCallback onChanged;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    onChanged();
  }
}
