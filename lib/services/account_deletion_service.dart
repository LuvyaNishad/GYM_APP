import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'hive_service.dart';
import 'supabase_service.dart';
import '../features/workout_story/services/story_storage_service.dart';

abstract class AccountDeletionTransport {
  String? get currentUserId;
  Future<void> begin();
  Future<void> removePictures(String owner);
  Future<void> complete();
  Future<void> signOut();
}

class SupabaseAccountDeletionTransport implements AccountDeletionTransport {
  SupabaseAccountDeletionTransport(this.supabase);
  final SupabaseService supabase;
  @override
  String? get currentUserId => supabase.currentUserId;
  @override
  Future<void> begin() async {
    await supabase.client
        .rpc('begin_account_deletion')
        .timeout(const Duration(seconds: 30));
  }

  @override
  Future<void> removePictures(String owner) async {
    final bucket = supabase.client.storage.from('avatars');
    // Re-read the first page after deleting it; offsets would skip objects.
    for (var batch = 0; batch < 1000; batch++) {
      if (currentUserId != owner) throw StateError('Account changed.');
      final files = await bucket
          .list(path: owner, searchOptions: const SearchOptions(limit: 100))
          .timeout(const Duration(seconds: 30));
      if (files.isEmpty) return;
      final names = files.map((file) => '$owner/${file.name}').toList();
      if (currentUserId != owner) throw StateError('Account changed.');
      await bucket.remove(names).timeout(const Duration(seconds: 30));
    }
    throw StateError('Picture cleanup is still pending. Retry deletion.');
  }

  @override
  Future<void> complete() async {
    final result = await supabase.client
        .rpc('complete_account_deletion')
        .timeout(const Duration(seconds: 30));
    if (result != true) throw StateError('Deletion was not confirmed.');
  }

  @override
  Future<void> signOut() =>
      supabase.client.auth.signOut(scope: SignOutScope.local);
}

/// The backend derives ownership from the token; the app also binds each step
/// to its original Hive workspace. Local erasure needs confirmed cloud deletion.
class AccountDeletionService {
  AccountDeletionService(
    this.transport, {
    Future<void> Function(String)? eraseLocal,
    Future<void> Function(String)? eraseStoryLocal,
  }) : eraseLocal = eraseLocal ?? HiveService.eraseDeletedAccount,
       eraseStoryLocal =
           eraseStoryLocal ?? StoryStorageService.eraseDeletedAccount;
  static const pendingKey = 'account_deletion_pending_v1';
  final AccountDeletionTransport transport;
  final Future<void> Function(String) eraseLocal;
  final Future<void> Function(String) eraseStoryLocal;
  Future<void>? _running;
  String? _confirmedOwner;

  Future<void> delete(HiveService hive, String owner) =>
      _running ??= _delete(hive, owner).whenComplete(() => _running = null);

  Future<void> _delete(HiveService hive, String owner) async {
    void checkOwner() {
      if (owner != hive.ownerUserId || owner != transport.currentUserId) {
        throw StateError('Sign in to this account before deleting it.');
      }
    }

    checkOwner();
    if (_confirmedOwner != owner) {
      await hive.putSettingChecked(pendingKey, true);
      checkOwner();
      try {
        await transport.begin();
      } on PostgrestException catch (error) {
        // An undeployed endpoint cannot have started deletion. Do not trap the
        // user behind the pending-deletion gate during a backend rollout.
        if (error.code == 'PGRST202' || error.code == '42883') {
          await hive.deleteSettingChecked(pendingKey);
        }
        rethrow;
      }
      checkOwner();
      await transport.removePictures(owner);
      checkOwner();
      await transport.complete();
      _confirmedOwner = owner;
    }
    checkOwner();
    await eraseLocal(owner);
    await eraseStoryLocal(owner);
    checkOwner();
    await transport.signOut();
  }
}

final accountDeletionServiceProvider = Provider(
  (ref) => AccountDeletionService(
    SupabaseAccountDeletionTransport(ref.read(supabaseServiceProvider)),
  ),
);
