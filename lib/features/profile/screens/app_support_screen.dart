import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_typography.dart';
import '../../../services/app_info_service.dart';
import '../../../services/export_file_service.dart';
import '../../../shared/widgets/glass_card.dart';

class AppSupportScreen extends ConsumerStatefulWidget {
  const AppSupportScreen({super.key, this.report = false});
  final bool report;
  @override
  ConsumerState<AppSupportScreen> createState() => _AppSupportScreenState();
}

class _AppSupportScreenState extends ConsumerState<AppSupportScreen> {
  final _description = TextEditingController();
  bool _includeInfo = true, _busy = false;
  String? _feedback;
  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  String _report(Map<String, String> info) =>
      'AEON problem report\n\n${_description.text.trim()}\n\n'
      '${_includeInfo ? info.entries.map((e) => '${e.key}: ${e.value}').join('\n') : ''}';

  Future<void> _send(Map<String, String> info, {bool copy = false}) async {
    if (_busy) return;
    if (_description.text.trim().isEmpty) {
      setState(() => _feedback = 'Describe the problem before sharing.');
      return;
    }
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      final report = _report(info);
      if (copy) {
        await Clipboard.setData(ClipboardData(text: report));
        if (mounted) setState(() => _feedback = 'Report copied.');
      } else {
        final shared = await ref
            .read(exportFileServiceProvider)
            .share(
              'AEON-problem-report.txt',
              'text/plain',
              Uint8List.fromList(utf8.encode(report)),
            );
        if (mounted) {
          setState(
            () => _feedback = shared
                ? 'Report handed to the share sheet. Delivery depends on the app you choose.'
                : 'Sharing cancelled. Your report is still here.',
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _feedback = 'Could not share. Try again or copy the report.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final infoState = ref.watch(appInfoProvider);
    final info = infoState.asData?.value ?? <String, String>{};
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: MediaQuery.textScalerOf(context).scale(20) * 2 + 16,
          title: Text(
            widget.report ? 'Report a problem' : 'About AEON',
            maxLines: 2,
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (!widget.report) ...[
                    const Text('AEON', style: AppTypography.screenTitle),
                    const SizedBox(height: 8),
                    const Text(
                      'Track workouts, build routines and follow your progress.',
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (infoState.isLoading) const LinearProgressIndicator(),
                  if (!widget.report)
                    GlassCard(
                      blur: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final entry in info.entries)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text('${entry.key}: ${entry.value}'),
                            ),
                        ],
                      ),
                    ),
                  if (widget.report) ...[
                    const Text(
                      'What happened?',
                      style: AppTypography.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Include the screen, what you tried, and what you expected. Avoid passwords and personal health details.',
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _description,
                      minLines: 4,
                      maxLines: 8,
                      maxLength: 4000,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        alignLabelWithHint: true,
                      ),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Include app and device information'),
                      subtitle: const Text(
                        'Version, build, device model and operating system only.',
                      ),
                      value: _includeInfo,
                      onChanged: _busy
                          ? null
                          : (v) => setState(() => _includeInfo = v ?? false),
                    ),
                    if (_includeInfo)
                      SelectableText(
                        info.entries
                            .map((e) => '${e.key}: ${e.value}')
                            .join('\n'),
                      ),
                    const SizedBox(height: 16),
                    const Text(
                      'Nothing is sent automatically. Choose the recipient in your device’s share sheet.',
                    ),
                    if (_feedback != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(_feedback!),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy || infoState.isLoading
                          ? null
                          : () => _send(info),
                      child: Text(_busy ? 'Preparing…' : 'Share report'),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _send(info, copy: true),
                      child: const Text('Copy report'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: MediaQuery.textScalerOf(context).scale(20) * 2 + 16,
      title: const Text('Privacy & data', maxLines: 2),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final section in const <(String, String)>[
                (
                  'On this device',
                  'Workouts, routines, measurements, profile details, preferences and unfinished workouts are stored in the app’s local storage. Each account has a separate local workspace.',
                ),
                (
                  'Cloud saves',
                  'When connected, AEON uses Supabase for account sign-in and private cloud saves. Linked accounts can restore saved training data on another device. Profile pictures are stored privately. Guest cloud saves require a linked account for recovery after reinstall.',
                ),
                (
                  'Health access',
                  'Health Connect and Apple Health are read only when you enable access. Imported health snapshots remain in memory and are not included in portable backups. You can revoke access in your device settings.',
                ),
                (
                  'Retention & deletion',
                  'Account data is retained until you delete it. Delete account removes your account, active cloud records and private profile pictures, then clears that account’s local workspace on this device. Deletion cannot be undone. Provider backups and infrastructure logs follow the hosting provider’s retention rules; AEON cannot promise immediate removal from those backups.',
                ),
                (
                  'Other copies',
                  'Separate guest workspaces, other accounts, exported backups and files shared with others are not removed by account deletion. Other devices may retain offline copies; clear their app data if you also want those local copies removed.',
                ),
                (
                  'Problem reports',
                  'Reports are shared only when you choose to share them. Optional diagnostics contain app/build, device model and operating system information. No automatic crash report is uploaded by this feature.',
                ),
              ]) ...[
                Text(section.$1, style: AppTypography.headlineSmall),
                const SizedBox(height: 8),
                Text(section.$2),
                const SizedBox(height: 24),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
