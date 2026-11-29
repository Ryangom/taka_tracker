import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';

/// More screen — account info, Finance navigation, Sync & Data tools, and
/// Security & Preferences.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    User? user;
    try {
      user = ref.watch(currentUserProvider);
    } catch (_) {
      user = null;
    }
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final localOnly = ref.watch(localOnlyModeProvider);
    final syncState = ref.watch(syncControllerProvider);
    final pendingCount = ref.watch(pendingOutboxCountProvider).asData?.value ?? 0;

    final fullName = (user?.userMetadata?['full_name'] as String?)?.trim();
    final isGuestLocal = user == null && localOnly;
    final email = isGuestLocal
        ? (l10n?.localOnlyModeSubtitle ??
            'Stored on this device • Sign in anytime to sync')
        : (user?.email ?? 'Signed out');
    final displayName = isGuestLocal
        ? (l10n?.localOnlyModeTitle ?? 'Local-Only Mode')
        : ((fullName != null && fullName.isNotEmpty) ? fullName : email);
    final initial = isGuestLocal
        ? 'L'
        : (displayName.isNotEmpty ? displayName[0].toUpperCase() : '?');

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

    final isDark = theme.brightness == Brightness.dark;
    final navyAccent = isDark ? theme.colorScheme.primary : AppColors.navy;
    final slateAccent =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    const purpleAccent = Color(0xFF6A4C93);

    final financeDestinations = <_Destination>[
      _Destination(
        icon: Icons.account_balance_wallet_outlined,
        accent: AppColors.teal,
        title: l10n?.moreAccounts ?? 'Accounts',
        subtitle: 'View and reconcile balances',
        onTap: () => context.push('/accounts'),
      ),
      _Destination(
        icon: Icons.handshake_outlined,
        accent: AppColors.green,
        title: l10n?.paboDiboTitle ?? 'Pabo / Dibo',
        subtitle:
            l10n?.paboDiboSubtitle ?? 'Track money given & borrowed (IOUs)',
        onTap: () => context.push('/ious'),
      ),
      _Destination(
        icon: Icons.credit_card_outlined,
        accent: AppColors.amber,
        title: 'Loans & EMIs',
        subtitle: 'Track EMIs and payoff',
        onTap: () => context.push('/loans'),
      ),
      _Destination(
        icon: Icons.savings_outlined,
        accent: AppColors.green,
        title: 'Savings Goals',
        subtitle: 'Track goals and projections',
        onTap: () => context.push('/savings'),
      ),
      _Destination(
        icon: Icons.pie_chart_outline,
        accent: navyAccent,
        title: l10n?.tabBudget ?? 'Budget',
        subtitle: 'Monthly budget vs actual',
        onTap: () => context.push('/budget'),
      ),
      _Destination(
        icon: Icons.autorenew_rounded,
        accent: purpleAccent,
        title: l10n?.moreRecurring ?? 'Recurring',
        subtitle: 'Bills & salary automation',
        onTap: () => context.push('/recurring'),
      ),
      _Destination(
        icon: Icons.category_outlined,
        accent: AppColors.teal,
        title: l10n?.moreCategories ?? 'Categories',
        subtitle: 'Manage income & expense categories',
        onTap: () => context.push('/categories'),
      ),
      _Destination(
        icon: Icons.assessment_outlined,
        accent: navyAccent,
        title: l10n?.moreReports ?? 'Reports',
        subtitle: 'Monthly statement & trend charts',
        onTap: () => context.push('/reports'),
      ),
    ];

    final syncSubtitle = syncState.isSyncing
        ? 'Syncing with Supabase…'
        : pendingCount > 0
            ? '$pendingCount ${pendingCount == 1 ? 'change' : 'changes'} waiting to sync'
            : (syncState.lastResult?.message ?? 'Cloud sync status & history');

    final syncAndDataDestinations = <_Destination>[
      _Destination(
        icon: Icons.cloud_sync_outlined,
        accent: AppColors.teal,
        title: 'Sync Status & Log',
        subtitle: syncSubtitle,
        badge: pendingCount > 0 ? _PendingBadge(count: pendingCount) : null,
        onTap: () => context.push('/sync'),
      ),
      _Destination(
        icon: Icons.sync_rounded,
        accent: AppColors.teal,
        title: 'Sync Now',
        subtitle: syncState.isSyncing
            ? 'Sync in progress…'
            : 'Push & pull latest changes with Supabase',
        onTap: syncState.isSyncing ? () {} : triggerSync,
      ),
      _Destination(
        icon: Icons.import_export_rounded,
        accent: AppColors.green,
        title: 'Backup & Export',
        subtitle: 'Excel (.xlsx) backup & Monthly PDF',
        onTap: () => context.push('/backup'),
      ),
      _Destination(
        icon: Icons.info_outline_rounded,
        accent: AppColors.amber,
        title: 'Assumptions',
        subtitle: 'EMIs, cycle obligations, opening balances & transfers',
        onTap: () => context.push('/assumptions'),
      ),
    ];

    final securityDestinations = <_Destination>[
      _Destination(
        icon: Icons.settings_outlined,
        accent: slateAccent,
        title: l10n?.moreSettings ?? 'Settings',
        subtitle: 'Theme, language, number grouping, app lock & reminders',
        onTap: () => context.push('/settings'),
      ),
      _Destination(
        icon: Icons.auto_awesome_outlined,
        accent: AppColors.teal,
        title: l10n?.moreSetupWizard ?? 'Setup Wizard',
        subtitle: l10n?.moreSetupWizardSubtitle ??
            'Re-run accounts & preferences setup',
        onTap: () => context.push('/onboarding'),
      ),
      if (!isGuestLocal)
        _Destination(
          icon: Icons.lock_reset_rounded,
          accent: navyAccent,
          title: l10n?.moreChangePassword ?? 'Change Password',
          subtitle: 'Update your account password & device sessions',
          onTap: () => context.push('/change-password'),
        ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l10n?.moreTitle ?? 'More')),
      body: ResponsiveCenter(
        maxWidth: 840,
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final avatar = CircleAvatar(
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Text(
                        initial,
                        style: TextStyle(
                          color: theme.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                    final identity = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );
                    final signOutButton = isGuestLocal
                        ? FilledButton.tonalIcon(
                            onPressed: () => context.push('/auth'),
                            icon: const Icon(Icons.cloud_upload_outlined,
                                size: 18,),
                            label: Text(l10n?.signInToSync ?? 'Sign In'),
                          )
                        : TextButton.icon(
                            onPressed: confirmSignOut,
                            icon: const Icon(Icons.logout_rounded, size: 18),
                            label: Text(l10n?.moreSignOut ?? 'Sign out'),
                          );

                    if (constraints.maxWidth < 380) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              avatar,
                              const SizedBox(width: 12),
                              Expanded(child: identity),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: signOutButton,
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        avatar,
                        const SizedBox(width: 12),
                        Expanded(child: identity),
                        const SizedBox(width: 8),
                        signOutButton,
                      ],
                    );
                  },
                ),
              ),
            ),
            SectionHeader(title: l10n?.moreFinanceSection ?? 'Finance'),
            _DestinationGroup(items: financeDestinations),
            SectionHeader(title: l10n?.moreSyncDataSection ?? 'Sync & Data'),
            _DestinationGroup(items: syncAndDataDestinations),
            SectionHeader(
              title: l10n?.moreSecuritySection ?? 'Security & Preferences',
            ),
            _DestinationGroup(items: securityDestinations),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const AppLogo(size: 28, borderRadius: 7),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Taka Tracker • Personal Finance (BDT)',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _DestinationGroup extends StatelessWidget {
  const _DestinationGroup({required this.items});

  final List<_Destination> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 68),
            ListTile(
              leading: TintedIconBadge(
                icon: items[i].icon,
                color: items[i].accent ?? theme.colorScheme.primary,
                size: 36,
              ),
              title: Text(items[i].title),
              subtitle: Text(items[i].subtitle),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (items[i].badge != null) ...[
                    items[i].badge!,
                    const SizedBox(width: 6),
                  ],
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              onTap: items[i].onTap,
            ),
          ],
        ],
      ),
    );
  }
}

class _PendingBadge extends StatelessWidget {
  const _PendingBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count pending',
        style: const TextStyle(
          color: AppColors.amber,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Destination {
  const _Destination({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accent,
    this.badge,
  });

  final IconData icon;
  final Color? accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? badge;
}
