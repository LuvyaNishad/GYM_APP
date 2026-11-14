import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_tour_step.dart';

class AppTourTargets {
  final _keys = <AppTourTarget, GlobalKey>{};
  GlobalKey keyFor(AppTourTarget target) =>
      _keys.putIfAbsent(target, GlobalKey.new);
}

final appTourTargetsProvider = Provider((ref) => AppTourTargets());

// Lets the guide reveal the library tile even when it starts outside the cache.
final appTourWorkoutScrollProvider = Provider((ref) {
  final controller = ScrollController();
  ref.onDispose(controller.dispose);
  return controller;
});

class AppTourAnchor extends ConsumerWidget {
  const AppTourAnchor({super.key, required this.target, required this.child});
  final AppTourTarget target;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) => KeyedSubtree(
    key: ref.watch(appTourTargetsProvider).keyFor(target),
    child: child,
  );
}
