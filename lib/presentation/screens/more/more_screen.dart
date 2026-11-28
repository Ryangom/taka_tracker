import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers.dart';

/// More screen — account info, Supabase cloud sync controls, sign out, and
/// links to Accounts, Reports, Settings, and Assumptions.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final user = ref.watch(currentUserProvider);
    final syncState = ref.watch(syncControllerProvider);

    final fullName = (user?.userMetadata?['full_name'] as String?)?.trim();
    final email = user?.email ?? 'Signed out';
    final displayName =
        (fullName != null && fullName.isNotEmpty) ? fullName : email;
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : '?';

    Future<void> triggerSync() async {
      final res = await ref.read(syncControllerProvider.notifier).syncNow();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message ?? (res.ok ? 'Synced' : 'Sync failed')),
        ),
      );
    }

    Future<void> confirmSignOut() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Sign out?'),
          content: const Text(
            'Local cached data on this device will be cleared. Your synced '
            'records remain safely stored in your Supabase account.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Sign out'),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await ref.read(syncControllerProvider.notifier).signOut();
      }
    }

    final destinations = <_Destination>[
      _Destination(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Accounts',
        subtitle: 'View and reconcile balances',
        onTap: () => context.push('/accounts'),
      ),
      _Destination(
        icon: Icons.credit_card_outlined,
        title: 'Loans & EMIs',
        subtitle: 'Track EMIs and payoff',
        onTap: () => context.push('/loans'),
      ),
      _Destination(
        icon: Icons.savings_outlined,
        title: 'Savings Goals',
        subtitle: 'Track goals and projections',
        onTap: () => context.push('/savings'),
      ),
      _Destination(
        icon: Icons.pie_chart_outline,
        title: 'Budget',
        subtitle: 'Monthly budget vs actual',
        onTap: () => context.push('/budget'),
      ),
      _Destination(
        icon: Icons.autorenew_rounded,
        title: 'Recurring',
        subtitle: 'Bills & salary automation',
        onTap: () => context.push('/recurring'),
      ),
      _Destination(
        icon: Icons.category_outlined,
        title: 'Categories',
        subtitle: 'Manage income & expense categories',
        onTap: () => context.push('/categories'),
      ),
      _Destination(
        icon: Icons.assessment_outlined,
        title: 'Reports',
        subtitle: 'Monthly report, PDF / Excel export',
        onTap: () => _todo(context, 'Reports — Phase 3'),
      ),
      _Destination(
        icon: Icons.cloud_sync_outlined,
        title: 'Sync now',
        subtitle: syncState.isSyncing
            ? 'Syncing with Supabase…'
            : (syncState.lastResult?.message ?? 'Supabase cloud sync'),
        onTap: syncState.isSyncing ? () {} : triggerSync,
      ),
      _Destination(
        icon: Icons.lock_reset_rounded,
        title: 'Change Password',
        subtitle: 'Update your account password & device sessions',
        onTap: () => context.push('/change-password'),
      ),
      _Destination(
        icon: Icons.settings_outlined,
        title: 'Settings',
        subtitle: 'Theme, currency grouping, reminders',
        onTap: () => _todo(context, 'Settings — Phase 4/5'),
      ),
      _Destination(
        icon: Icons.info_outline,
        title: 'Assumptions',
        subtitle: 'Editable assumptions from the seed snapshot',
        onTap: () => _todo(context, 'Assumptions — Phase 4'),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  initial,
                  style: TextStyle(
                    color: theme.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(displayName),
              subtitle: Text(email),
              trailing: TextButton.icon(
                onPressed: confirmSignOut,
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Sign out'),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < destinations.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              leading: Icon(
                destinations[i].icon,
                color: theme.colorScheme.primary,
              ),
              title: Text(destinations[i].title),
              subtitle: Text(destinations[i].subtitle),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: destinations[i].onTap,
            ),
          ],
        ],
      ),
    );
  }

  void _todo(BuildContext context, String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(label)),
    );
  }
}

class _Destination {
  const _Destination({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}
