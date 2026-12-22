import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/database.dart';
import '../../../data/security/app_lock_service.dart';
import '../../../data/sms/sms_ingestion_service.dart';
import '../../providers.dart';
import '../../sms_providers.dart';
import '../../widgets/money_text.dart';
import '../../widgets/state_views.dart';

/// SMS Sync setup + Pending Review queue.
/// Android personal builds only (see `SmsInbox` for Play Store / iOS notes).
class SmsSyncScreen extends ConsumerStatefulWidget {
  const SmsSyncScreen({super.key});

  @override
  ConsumerState<SmsSyncScreen> createState() => _SmsSyncScreenState();
}

class _SmsSyncScreenState extends ConsumerState<SmsSyncScreen> {
  bool _enabled = false;
  bool _busy = false;
  String? _status;
  DateTime? _cutoff;
  DateTime? _last;
  bool _restoreLockSecure = false;

  @override
  void initState() {
    super.initState();
    _restoreLockSecure = ref.read(appLockEnabledProvider);
    // Block screenshots / screen-recording apps while viewing SMS review data.
    unawaited(ScreenSecurity.setSecure(true));
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(ScreenSecurity.setSecure(_restoreLockSecure));
    super.dispose();
  }

  Future<void> _load() async {
    final svc = ref.read(smsIngestionServiceProvider);
    final en = await svc.isEnabled;
    final c = await svc.installCutoffUtc;
    final l = await svc.lastScan;
    if (!mounted) return;
    setState(() {
      _enabled = en;
      _cutoff = c;
      _last = l;
    });
  }

  Future<void> _toggle(bool on) async {
    if (_busy) return;
    final svc = ref.read(smsIngestionServiceProvider);
    final inbox = ref.read(smsInboxProvider);
    if (!inbox.isSupported) {
      setState(() => _status = 'SMS sync is only available on Android.');
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      if (!on) {
        await svc.disable();
        await _load();
        return;
      }
      final granted = await inbox.requestPermission();
      if (!mounted) return;
      if (!granted) {
        setState(() => _status = 'SMS permission was denied.');
        return;
      }
      await svc.enable();
      await _load();
      await _runScanBody();
    } catch (e) {
      if (mounted) {
        setState(() => _status = 'Could not update SMS sync: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _runScanBody();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runScanBody() async {
    try {
      final r = await ref.read(smsIngestionServiceProvider).scan();
      if (!mounted) return;
      setState(() {
        _status = 'Scanned ${r.scanned}: ${r.added} added, '
            '${r.pending} to review, ${r.duplicates} duplicates.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = 'Scan failed: $e');
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(pendingSmsProvider);
    final privacy = ref.watch(privacyModeProvider);
    final svc = ref.read(smsIngestionServiceProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('SMS Sync')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Import bKash, Rocket & Meghna alerts'),
                  subtitle: Text(
                    _cutoff == null
                        ? 'On-device only. OTP & PIN alerts are strictly '
                            'blocked and never leave your phone.'
                        : 'Looking back to ${_fmt(_cutoff!)} '
                            '(30 days before install). '
                            'Last scan: ${_last == null ? 'never' : _fmt(_last!)}',
                  ),
                  value: _enabled,
                  onChanged: _busy ? null : (v) => unawaited(_toggle(v)),
                ),
                if (_enabled)
                  ListTile(
                    leading: const Icon(Icons.sync_rounded),
                    title: const Text('Scan now'),
                    trailing: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    onTap: _busy ? null : () => unawaited(_scan()),
                  ),
              ],
            ),
          ),
          if (_status != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_status!),
            ),
          const SizedBox(height: 8),
          const SectionHeader(title: 'Pending review'),
          pending.when(
            loading: () => const SkeletonCard(),
            error: (e, _) => ErrorStateView(message: 'Error: $e'),
            data: (rows) => rows.isEmpty
                ? const EmptyStateView(
                    icon: Icons.mark_email_read_outlined,
                    title: 'Nothing to review',
                    message: 'Low-confidence or ambiguous alerts appear here.',
                  )
                : Column(
                    children: [
                      for (final r in rows)
                        _PendingTile(
                          key: ValueKey(r.fingerprint),
                          row: r,
                          svc: svc,
                          privacyMode: privacy,
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  static String _fmt(DateTime d) {
    final l = d.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-'
        '${l.day.toString().padLeft(2, '0')}';
  }
}

class _PendingTile extends StatefulWidget {
  const _PendingTile({
    super.key,
    required this.row,
    required this.svc,
    required this.privacyMode,
  });

  final SmsMessage row;
  final SmsIngestionService svc;
  final bool privacyMode;

  @override
  State<_PendingTile> createState() => _PendingTileState();
}

class _PendingTileState extends State<_PendingTile> {
  bool _saving = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Action failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final known = row.direction != null;
    final guessIncome = row.direction == 'credit';
    final guessExpense = row.direction == 'debit';
    final titleStyle = Theme.of(context).textTheme.titleMedium;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${row.label}  ·', style: titleStyle),
                MoneyText(
                  paisa: row.amount,
                  showDecimals: true,
                  style: titleStyle,
                ),
                if (row.fee > 0) ...[
                  Text('(fee', style: Theme.of(context).textTheme.bodySmall),
                  MoneyText(
                    paisa: row.fee,
                    showDecimals: true,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(')', style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              widget.privacyMode
                  ? 'SMS text hidden while Privacy Mode is on.'
                  : row.rawBody,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Confidence ${(row.confidence * 100).round()}%'
              '${row.trxId == null ? ' · no TrxID' : ''}'
              '${known ? '' : ' · direction unclear'}',
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                if (guessIncome || !known)
                  FilledButton.tonal(
                    onPressed: _saving
                        ? null
                        : () => unawaited(
                              _run(
                                () => widget.svc
                                    .accept(row.fingerprint, asIncome: true),
                              ),
                            ),
                    child: const Text('Add as income'),
                  )
                else
                  OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => unawaited(
                              _run(
                                () => widget.svc
                                    .accept(row.fingerprint, asIncome: true),
                              ),
                            ),
                    child: const Text('Add as income'),
                  ),
                if (guessExpense || !known)
                  FilledButton.tonal(
                    onPressed: _saving
                        ? null
                        : () => unawaited(
                              _run(
                                () => widget.svc
                                    .accept(row.fingerprint, asIncome: false),
                              ),
                            ),
                    child: const Text('Add as expense'),
                  )
                else
                  OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => unawaited(
                              _run(
                                () => widget.svc
                                    .accept(row.fingerprint, asIncome: false),
                              ),
                            ),
                    child: const Text('Add as expense'),
                  ),
                TextButton(
                  onPressed: _saving
                      ? null
                      : () => unawaited(
                            _run(() => widget.svc.reject(row.fingerprint)),
                          ),
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
