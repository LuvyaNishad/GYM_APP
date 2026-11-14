import 'dart:convert';

import '../../../services/hive_service.dart';
import '../models/app_tour_state.dart';

/// This key is intentionally outside portable/cloud preference allowlists.
class AppTourStorage {
  const AppTourStorage(this.hive);

  static const key = 'app_tour_v1';
  final HiveService hive;

  AppTourState read() {
    try {
      final raw = hive.getSetting<String>(key);
      if (raw == null) return const AppTourState();
      return AppTourState.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      // Unknown/corrupt metadata cannot force an automatic first-use overlay.
      return const AppTourState();
    }
  }

  Future<void> write(AppTourState progress) =>
      hive.putSettingChecked(key, jsonEncode(progress.toJson()));
}
