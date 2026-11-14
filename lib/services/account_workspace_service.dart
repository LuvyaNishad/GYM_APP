import 'dart:convert';

import '../features/app_tour/models/app_tour_state.dart';
import '../features/app_tour/services/app_tour_storage.dart';
import 'backup_service.dart';
import 'cloud_sync_engine.dart';
import 'hive_service.dart';
import 'supabase_service.dart';
import 'sync_service.dart';
import 'avatar_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Session identity selects storage; record contents never select an owner.
class AccountWorkspaceService {
  AccountWorkspaceService(this.supabase, {this.transport});
  final SupabaseService supabase;
  final CloudTransport? transport;
  static const readyKey = 'cloud_account_ready_v1';
  static const importSourceKey = 'pending_guest_import_source_v1';

  Future<HiveService> selectSession() async {
    final previousOwner = supabase.currentUserId;
    if (previousOwner != null && HiveService.isAccountDeleted(previousOwner)) {
      await supabase.client.auth.signOut(scope: SignOutScope.local);
    }
    final user = supabase.currentUser;
    final current = HiveService.activeWorkspaceId;
    final workspace = user == null
        ? (current.startsWith('guest') ? current : HiveService.guestWorkspaceId)
        : HiveService.accountWorkspaceId(user.id);
    final hive = await HiveService.openWorkspace(workspace);
    final source = HiveService.pendingGuestSource;
    if (user != null && source != null) {
      if (source != workspace) {
        await hive.putSettingChecked(importSourceKey, source);
      }
      await HiveService.clearGuestSource();
    }
    if (supabase.currentUserId != user?.id) {
      throw StateError('Account changed.');
    }
    await HiveService.selectWorkspace(workspace);
    if (supabase.currentUserId != user?.id) {
      throw StateError('Account changed.');
    }
    return hive;
  }

  bool needsEntry(HiveService hive) =>
      hive.ownerUserId != null &&
      (hive.getSetting<bool>(readyKey) != true ||
          hive.getSetting<String>(importSourceKey) != null);

  Future<BackupPreview?> prepare(HiveService hive) async {
    final engine = CloudSyncEngine(
      hive,
      transport ??
          SupabaseCloudTransport(
            supabase,
            avatars: AvatarService(
              hive,
              transport: SupabaseAvatarTransport(supabase),
            ),
          ),
    );
    await engine.synchronize();
    if (supabase.currentUserId != hive.ownerUserId) {
      throw StateError('Account changed.');
    }
    final source = hive.getSetting<String>(importSourceKey);
    if (source == null) {
      await hive.putSettingChecked(readyKey, true);
      return null;
    }
    if (!_isGuestSource(source)) {
      throw StateError('Guest data source is invalid.');
    }
    final guest = await HiveService.openWorkspace(source);
    final bytes = await BackupService(guest).export();
    final preview = await BackupService(hive).preview(bytes);
    // An early sign-in on a fresh install has no guest records to review.
    if (preview.documents.values.every((box) => (box as Map).isEmpty) &&
        preview.settings.isEmpty) {
      await finish(hive, preview, null);
      return null;
    }
    // A newly provisioned anonymous identity is this guest's own workspace.
    if (supabase.currentUser?.isAnonymous == true) {
      await finish(hive, preview, RestoreMode.keepExisting);
      return null;
    }
    return preview;
  }

  Future<void> finish(
    HiveService hive,
    BackupPreview preview,
    RestoreMode? mode,
  ) async {
    _requireOwner(hive);
    final source = hive.getSetting<String>(importSourceKey);
    if (source != (preview.current['settings'] as Map)[importSourceKey]) {
      throw StateError('Guest data changed. Please review it again.');
    }
    AppTourState? guestTour;
    if (mode != null && source != null) {
      if (!_isGuestSource(source)) {
        throw StateError('Guest data source is invalid.');
      }
      final guest = await HiveService.openWorkspace(source);
      _requireOwner(hive);
      _requireSource(hive, source);
      final progress = AppTourStorage(guest).read();
      if (progress.registered) guestTour = progress;
    }
    if (mode != null) {
      await BackupService(hive).restore(
        preview,
        mode,
        beforeBoxWrite: (_) async {
          _requireOwner(hive);
          _requireSource(hive, source);
        },
      );
      _requireOwner(hive);
    }
    // Tour history stays local. Copy it only as part of an accepted import,
    // using the latest destination state so existing progress always wins.
    await hive.changeSnapshot((snapshot) {
      _requireOwner(hive);
      final settings = snapshot['settings'] as Map;
      if (settings[importSourceKey] != source) {
        throw StateError('Guest data changed. Please review it again.');
      }
      if (guestTour != null && !AppTourStorage(hive).read().registered) {
        settings[AppTourStorage.key] = jsonEncode(guestTour.toJson());
      }
      settings[readyKey] = true;
      settings.remove(importSourceKey);
      return snapshot;
    });
    _requireOwner(hive);
  }

  bool _isGuestSource(String id) =>
      id == HiveService.guestWorkspaceId ||
      RegExp(r'^guest_[a-z0-9]+$').hasMatch(id);

  void _requireSource(HiveService hive, String? source) {
    if (hive.getSetting<String>(importSourceKey) != source) {
      throw StateError('Guest data changed. Please review it again.');
    }
  }

  void _requireOwner(HiveService hive) {
    if (hive.ownerUserId == null ||
        supabase.currentUserId != hive.ownerUserId) {
      throw StateError('Account changed.');
    }
  }
}
