import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../data/database/database.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';

/// Displays live sync status, pending outbox count, auto-sync toggle, and
/// scrollable sync history from [syncLogsProvider].
class SyncStatusScreen extends ConsumerWidget {
  const SyncStatusScreen({super.key});

  static final DateFormat _timestampFmt = DateFormat('d MMM yyyy, h:mm a');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final syncState = ref.watch(syncControllerProvider);
    final pendingAsync = ref.watch(pendingOutboxCountProvider);
    final logsAsync = ref.watch(syncLogsProvider);
    final autoSyncEnabled = ref.watch(autoSyncEnabledProvider);

    final pendingCount = pendingAsync.asData?.value ?? 0;
    final logs = logsAsync.asData?.value ?? const <SyncLog>[];

    final latestCompletedLog = logs.cast<SyncLog?>().firstWhere(
          (l) => l != null && (l.result == 'ok' || l.result == 'conflict'),
          orElse: () => null,
        );
    final lastSyncedAt = syncState.lastSyncedAt ?? latestCompletedLog?.at;

    final statusInfo = _resolveStatus(
      syncState: syncState,
      latestLog: logs.isNotEmpty ? logs.first : null,
      l10n: l10n,
    );

    Future<void> triggerSync() async {
      final result = await ref.read(syncControllerProvider.notifier).syncNow();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.message ?? (result.ok ? 'Sync completed.' : 'Sync failed.'),
          ),
        ),
      );
    }

    Future<void> toggleAutoSync(bool value) async {
      await ref
          .read(databaseProvider)
          .settingsDao
          .put('autoSyncEnabled', value ? '1' : '0');
      if (value && pendingCount > 0) {
        ref.read(syncControllerProvider.notifier).scheduleSync();
      }
    }

    final pendingLabel = pendingCount == 0
        ? '0 changes waiting to sync'
        : '$pendingCount ${pendingCount == 1 ? 'change' : 'changes'} waiting to sync';

    return Scaffold(
      appBar: AppBar(title: Text(l10n?.moreSyncStatus ?? 'Sync Status & Log')),
      body: ResponsiveCenter(
        maxWidth: 840,
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: statusInfo.color.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: syncState.isSyncing
                              ? SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: statusInfo.color,
                                  ),
                                )
                              : Icon(
                                  statusInfo.icon,
                                  color: statusInfo.color,
                                  size: 22,
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                statusInfo.title,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                lastSyncedAt != null
                                    ? 'Last synced: ${_timestampFmt.format(lastSyncedAt.toLocal())}'
                                    : 'Last synced: Never',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: (pendingCount > 0
                                  ? AppColors.amber
                                  : AppColors.green)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              pendingCount > 0
                                  ? Icons.upload_rounded
                                  : Icons.check_circle_outline_rounded,
                              size: 14,
                              color: pendingCount > 0
                                  ? AppColors.amber
                                  : AppColors.green,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                pendingLabel,
                                style: TextStyle(
                                  color: pendingCount > 0
                                      ? AppColors.amber
                                      : AppColors.green,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (syncState.lastResult?.message != null &&
                        syncState.lastResult!.message!.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        syncState.lastResult!.message!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: syncState.isSyncing ? null : triggerSync,
                      icon: syncState.isSyncing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync_rounded, size: 18),
                      label: Text(
                        syncState.isSyncing
                            ? (l10n?.labelSyncing ?? 'Syncing…')
                            : (l10n?.labelSyncNow ?? 'Sync Now'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: SwitchListTile(
                secondary: Icon(
                  Icons.autorenew_rounded,
                  color: theme.colorScheme.primary,
                ),
                title: Text(l10n?.syncAutoSync ?? 'Auto-sync'),
                subtitle: Text(
                  l10n?.syncAutoSyncSubtitle ??
                      'Automatically sync local changes when back online',
                ),
                value: autoSyncEnabled,
                onChanged: toggleAutoSync,
              ),
            ),
            SectionHeader(title: l10n?.syncHistory ?? 'Sync History'),
            logsAsync.when(
              loading: () => const Column(
                children: [
                  SkeletonCard(height: 72),
                  SkeletonCard(height: 72),
                ],
              ),
              error: (err, _) => ErrorStateView(
                message: 'Could not load sync history: $err',
              ),
              data: (entries) {
                if (entries.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.cloud_done_outlined,
                    title: l10n?.syncNoHistoryTitle ?? 'No sync history yet',
                    message: l10n?.syncNoHistoryMessage ??
                        'Tap Sync Now to run your first cloud sync.',
                  );
                }
                return Column(
                  children: [
                    for (final log in entries) _SyncLogCard(log: log),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  _SyncStatusDisplay _resolveStatus({
    required SyncUiState syncState,
    required SyncLog? latestLog,
    AppLocalizations? l10n,
  }) {
    if (syncState.isSyncing) {
      return const _SyncStatusDisplay(
        title: 'Syncing with Supabase…',
        icon: Icons.cloud_sync_rounded,
        color: AppColors.teal,
      );
    }
    final lastResult = syncState.lastResult;
    if (lastResult != null) {
      if (!lastResult.ok) {
        return _SyncStatusDisplay(
          title: l10n?.syncStatusFailed ?? 'Last sync failed',
          icon: Icons.cloud_off_rounded,
          color: AppColors.red,
        );
      }
      if (lastResult.conflicts > 0) {
        return _SyncStatusDisplay(
          title: l10n?.syncStatusConflicts ?? 'Synced with conflicts',
          icon: Icons.warning_amber_rounded,
          color: AppColors.amber,
        );
      }
      return _SyncStatusDisplay(
        title: l10n?.syncStatusUpToDate ?? 'Synced & up to date',
        icon: Icons.cloud_done_rounded,
        color: AppColors.green,
      );
    }
    if (latestLog != null) {
      switch (latestLog.result) {
        case 'ok':
          return _SyncStatusDisplay(
            title: l10n?.syncStatusUpToDate ?? 'Synced & up to date',
            icon: Icons.cloud_done_rounded,
            color: AppColors.green,
          );
        case 'conflict':
          return _SyncStatusDisplay(
            title: l10n?.syncStatusConflicts ?? 'Synced with conflicts',
            icon: Icons.warning_amber_rounded,
            color: AppColors.amber,
          );
        default:
          return _SyncStatusDisplay(
            title: l10n?.syncStatusFailed ?? 'Last sync failed',
            icon: Icons.cloud_off_rounded,
            color: AppColors.red,
          );
      }
    }
    return _SyncStatusDisplay(
      title: l10n?.syncStatusReady ?? 'Ready to sync',
      icon: Icons.cloud_outlined,
      color: AppColors.teal,
    );
  }
}

class _SyncLogCard extends StatelessWidget {
  const _SyncLogCard({required this.log});

  final SyncLog log;

  static final DateFormat _fmt = DateFormat('d MMM yyyy, h:mm a');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (IconData icon, Color color, String label) = switch (log.result) {
      'ok' => (Icons.check_circle_rounded, AppColors.green, 'Success'),
      'conflict' => (
          Icons.warning_amber_rounded,
          AppColors.amber,
          'Conflict resolved',
        ),
      _ => (Icons.error_rounded, AppColors.red, 'Error'),
    };

    final countsSummary = '↑${log.rowsPushed} ↓${log.rowsPulled}';
    final message = log.message?.trim();

    return Card(
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(icon, color: color),
          title: Text(
            _fmt.format(log.at.toLocal()),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                countsSummary,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (log.conflicts > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${log.conflicts} ${log.conflicts == 1 ? 'conflict' : 'conflicts'}',
                    style: const TextStyle(
                      color: AppColors.amber,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Status: $label • Pushed ${log.rowsPushed} • Pulled ${log.rowsPulled} • Conflicts ${log.conflicts}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (message != null && message.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      message,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncStatusDisplay {
  const _SyncStatusDisplay({
    required this.title,
    required this.icon,
    required this.color,
  });

  final String title;
  final IconData icon;
  final Color color;
}
