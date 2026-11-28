import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';

/// Home (Dashboard) screen showing Net Position, four balance cards, and live
/// Supabase sync controls.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(syncControllerProvider.notifier).ensureInitialSync(user.id);
      });
    }

    final snapshot = ref.watch(dashboardSnapshotProvider);
    final syncState = ref.watch(syncControllerProvider);

    Future<void> handleSync() async {
      final res = await ref.read(syncControllerProvider.notifier).syncNow();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message ?? (res.ok ? 'Synced' : 'Sync failed')),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Taka Tracker'),
        actions: [
          if (syncState.isSyncing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.sync_rounded),
              tooltip: 'Sync with Supabase',
              onPressed: handleSync,
            ),
        ],
      ),
      body: snapshot.when(
        data: (data) => RefreshIndicator(
          onRefresh: handleSync,
          child: _DashboardBody(data: data, syncState: syncState),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.data,
    required this.syncState,
  });

  final DashboardSnapshot data;
  final SyncUiState syncState;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final syncLabel = syncState.isSyncing
        ? 'Syncing with Supabase…'
        : (syncState.lastResult?.message ?? 'Pull down to sync with Supabase');

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        // Net position banner.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Net Position',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    data.netPositionDisplay,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: data.netPosition < 0
                          ? theme.colorScheme.error
                          : theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Four balance cards in a 2x2 grid.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _BalanceCard(
                title: 'Cash & Bank',
                value: data.cashAndBankDisplay,
                accentColor: const Color(0xFF1E8E5A),
              ),
              _BalanceCard(
                title: 'Credit Card Owed',
                value: data.cardOwedDisplay,
                accentColor: const Color(0xFFC0392B),
              ),
              _BalanceCard(
                title: 'EMI Outstanding',
                value: data.emiOutstandingDisplay,
                accentColor: const Color(0xFFD98E04),
              ),
              _BalanceCard(
                title: 'Savings',
                value: data.totalSavingsDisplay,
                accentColor: const Color(0xFF0F8B8D),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(
                syncState.lastResult?.ok == false
                    ? Icons.cloud_off_rounded
                    : Icons.cloud_done_outlined,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  syncLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.title,
    required this.value,
    required this.accentColor,
  });

  final String title;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: (MediaQuery.sizeOf(context).width - 32) / 2,
      child: Card(
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: accentColor, width: 4),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
