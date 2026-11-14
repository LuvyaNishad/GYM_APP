import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../services/account_deletion_service.dart';
import '../../../services/hive_service.dart';
import '../../../services/sync_service.dart';
import '../../workout_session/providers/active_session_provider.dart';
import '../widgets/export_data_dialog.dart';

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _confirmation = TextEditingController();
  bool _busy = false, _done = false;
  String? _error;
  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy) return;
    final hive = ref.read(hiveServiceProvider);
    final owner = hive.ownerUserId;
    if (owner == null) return;
    if (ref.read(activeSessionProvider).isActive) {
      setState(
        () => _error =
            'Finish or discard your active workout before deleting your account.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await ref.read(activeSessionProvider.notifier).flushPendingChanges();
      await ref.read(syncServiceProvider.notifier).pauseForAccountDeletion();
      await ref.read(accountDeletionServiceProvider).delete(hive, owner);
      if (mounted) setState(() => _done = true);
    } catch (_) {
      if (mounted) {
        final pending =
            hive.getSetting<bool>(AccountDeletionService.pendingKey) == true ||
            HiveService.isAccountDeleted(owner);
        if (!pending) {
          ref.read(syncServiceProvider.notifier).resumeAfterUnstartedDeletion();
        }
        setState(
          () => _error = pending
              ? 'Deletion could not finish. Connect to the internet and retry. Cloud uploads remain paused. Your local records are retained until cloud deletion is confirmed. If cleanup has started, some cloud pictures may already be removed.'
              : 'Deletion could not start. Your data is unchanged and cloud sync has resumed. Try again later.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hive = ref.watch(hiveServiceProvider);
    final pending =
        hive.getSetting<bool>(AccountDeletionService.pendingKey) == true ||
        (hive.ownerUserId != null &&
            HiveService.isAccountDeleted(hive.ownerUserId!));
    final sync = ref.watch(syncServiceProvider);
    final active = ref.watch(activeSessionProvider).isActive;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: MediaQuery.textScalerOf(context).scale(20) * 2 + 16,
          title: const Text('Delete account', maxLines: 2),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text(
                    'Permanently delete your account',
                    style: AppTypography.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'This removes your sign-in account, cloud workouts, routines, measurements, profile and private pictures. After confirmation from the server, this account’s local data and unsynced changes on this device are also erased.',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${sync.pendingCount} changes are waiting to sync. Export a backup first if you want to keep a copy.',
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => showExportDataSheet(context),
                    child: const Text('Backup & export'),
                  ),
                  const Text(
                    'Separate guest data, other accounts, other devices and exported files are not erased. Deletion cannot be undone once started. Provider backups follow the hosting provider’s retention rules.',
                  ),
                  const SizedBox(height: 16),
                  if (active)
                    const Text('Finish or discard your active workout first.'),
                  if (pending)
                    const Text(
                      'A deletion request is pending. Retry to finish picture cleanup and account deletion. Cloud uploads are paused.',
                    ),
                  if (!pending && !_done)
                    TextField(
                      controller: _confirmation,
                      enabled: !_busy,
                      autocorrect: false,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Type DELETE',
                        helperText: 'Confirm account deletion.',
                        helperMaxLines: 3,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: const TextStyle(color: AppColors.warning),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed:
                        _busy ||
                            active ||
                            _done ||
                            hive.ownerUserId == null ||
                            (!pending && _confirmation.text.trim() != 'DELETE')
                        ? null
                        : _delete,
                    child: Text(
                      _done
                          ? 'Account deleted'
                          : _busy
                          ? 'Deleting…'
                          : pending
                          ? 'Retry deletion'
                          : 'Delete account permanently',
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
