import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../data/update/app_update_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/app_update_dialog.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import '../quick_add/quick_add_sheet.dart';

/// Alias for [MoreScreen], which now serves as the visual Services hub.
typedef ServicesScreen = MoreScreen;

/// Services hub screen — profile summary, live feature search, quick actions,
/// and categorized visual grids exposing every app feature.
class MoreScreen extends ConsumerStatefulWidget {
  const MoreScreen({super.key});

  @override
  ConsumerState<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends ConsumerState<MoreScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(_ServiceItem item) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return item.title.toLowerCase().contains(q) ||
        item.subtitle.toLowerCase().contains(q) ||
        item.keywords.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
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
    final pendingCount =
        ref.watch(pendingOutboxCountProvider).asData?.value ?? 0;
    final updateState = ref.watch(appUpdateControllerProvider);
    final installedVersion =
        ref.watch(installedAppVersionProvider).asData?.value;
    final latestAvailable =
        updateState.lastResult?.status == UpdateCheckStatus.updateAvailable
            ? updateState.lastResult?.release
            : null;

    final fullName = (user?.userMetadata?['full_name'] as String?)?.trim();
    final isGuestLocal = user == null && localOnly;
    final email = isGuestLocal
        ? (l10n?.localOnlyModeSubtitle ??
            'Stored on this device • Sign in anytime to sync')
        : (user?.email ?? (l10n?.labelSignedOut ?? 'Signed out'));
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
          content: Text(
            res.message ??
                (res.ok
                    ? (l10n?.statusSynced ?? 'Synced')
                    : (l10n?.labelSyncFailed ?? 'Sync failed')),
          ),
        ),
      );
    }

    Future<void> confirmSignOut() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n?.moreSignOutTitle ?? 'Sign out?'),
          content: Text(
            l10n?.moreSignOutMessage ??
                'Local cached data on this device will be cleared. Your synced '
                    'records remain safely stored in your Supabase account.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n?.actionCancel ?? 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n?.moreSignOut ?? 'Sign out'),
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
    const indigoAccent = Color(0xFF3F51B5);

    final financeServices = <_ServiceItem>[
      _ServiceItem(
        icon: Icons.account_balance_wallet_outlined,
        accent: AppColors.teal,
        title: l10n?.moreAccounts ?? 'Accounts',
        subtitle: l10n?.moreAccountsSubtitle ?? 'Wallets, banks & cards',
        keywords: 'bank cash bkash nagad credit card balance wallet',
        onTap: () => unawaited(context.push('/accounts')),
      ),
      _ServiceItem(
        icon: Icons.handshake_outlined,
        accent: AppColors.green,
        title: l10n?.paboDiboTitle ?? 'Pabo / Dibo',
        subtitle: l10n?.paboDiboSubtitle ?? 'Money given & owed',
        keywords: 'iou lend borrow due baki receivable payable',
        onTap: () => unawaited(context.push('/ious')),
      ),
      _ServiceItem(
        icon: Icons.credit_card_outlined,
        accent: AppColors.amber,
        title: l10n?.loansTitle ?? 'Loans & EMIs',
        subtitle: l10n?.moreLoansSubtitle ?? 'EMIs & payoff schedule',
        keywords: 'debt installment interest bank loan emi',
        onTap: () => unawaited(context.push('/loans')),
      ),
      _ServiceItem(
        icon: Icons.savings_outlined,
        accent: AppColors.green,
        title: l10n?.savingsTitle ?? 'Savings Goals',
        subtitle: l10n?.moreSavingsSubtitle ?? 'Goals & projections',
        keywords: 'dps fdr target deposit emergency fund',
        onTap: () => unawaited(context.push('/savings')),
      ),
      _ServiceItem(
        icon: Icons.pie_chart_outline,
        accent: navyAccent,
        title: l10n?.tabBudget ?? 'Budget',
        subtitle: l10n?.moreBudgetSubtitle ?? 'Monthly limits vs spend',
        keywords: 'spending limit alert plan monthly',
        onTap: () => unawaited(context.push('/budget')),
      ),
      _ServiceItem(
        icon: Icons.autorenew_rounded,
        accent: purpleAccent,
        title: l10n?.moreRecurring ?? 'Recurring',
        subtitle: l10n?.moreRecurringSubtitle ?? 'Bills & salary rules',
        keywords: 'rent internet utility salary auto schedule',
        onTap: () => unawaited(context.push('/recurring')),
      ),
      _ServiceItem(
        icon: Icons.category_outlined,
        accent: AppColors.teal,
        title: l10n?.moreCategories ?? 'Categories',
        subtitle: l10n?.moreCategoriesSubtitle ?? 'Custom icons & tags',
        keywords: 'custom label icon color group',
        onTap: () => unawaited(context.push('/categories')),
      ),
      _ServiceItem(
        icon: Icons.assessment_outlined,
        accent: indigoAccent,
        title: l10n?.moreReports ?? 'Reports',
        subtitle: l10n?.moreReportsSubtitle ?? 'Charts & statements',
        keywords: 'analytics net worth cash flow donut bar chart',
        onTap: () => unawaited(context.push('/reports')),
      ),
      _ServiceItem(
        icon: Icons.sms_outlined,
        accent: AppColors.teal,
        title: 'SMS Sync',
        subtitle: 'bKash, Rocket & Meghna alerts',
        keywords: 'sms bkash rocket dbbl meghna import auto transaction pending review',
        onTap: () => unawaited(context.push('/sms-sync')),
      ),
      _ServiceItem(
        icon: Icons.checklist_rounded,
        accent: AppColors.teal,
        title: 'To-Do',
        subtitle: 'Personal tasks & reminders',
        keywords: 'todo task checklist planner reminder',
        onTap: () => unawaited(context.push('/todos')),
      ),
      _ServiceItem(
        icon: Icons.receipt_long_outlined,
        accent: slateAccent,
        title: l10n?.servicesTransactions ?? 'Activity Ledger',
        subtitle: l10n?.servicesTransactionsSubtitle ??
            'Search & filter transactions',
        keywords: 'transactions history expenses income transfer search',
        onTap: () => context.go('/transactions'),
      ),
    ];

    final syncSubtitle = syncState.isSyncing
        ? 'Syncing with Supabase…'
        : pendingCount > 0
            ? '$pendingCount ${pendingCount == 1 ? 'change' : 'changes'} waiting'
            : (syncState.lastResult?.message ??
                (l10n?.moreSyncStatusSubtitle ?? 'Cloud status & history'));

    final syncAndDataServices = <_ServiceItem>[
      _ServiceItem(
        icon: Icons.cloud_sync_outlined,
        accent: AppColors.teal,
        title: l10n?.moreSyncStatus ?? 'Sync Status & Log',
        subtitle: syncSubtitle,
        keywords: 'supabase cloud history conflicts outbox',
        badge: pendingCount > 0 ? _PendingBadge(count: pendingCount) : null,
        onTap: () => unawaited(context.push('/sync')),
      ),
      _ServiceItem(
        icon: Icons.sync_rounded,
        accent: AppColors.teal,
        title: l10n?.labelSyncNow ?? 'Sync Now',
        subtitle: syncState.isSyncing
            ? 'Sync in progress…'
            : (l10n?.moreSyncNowSubtitle ?? 'Push & pull latest changes'),
        keywords: 'refresh upload download cloud backup',
        isBusy: syncState.isSyncing,
        onTap: syncState.isSyncing ? () {} : () => unawaited(triggerSync()),
      ),
      _ServiceItem(
        icon: Icons.import_export_rounded,
        accent: AppColors.green,
        title: l10n?.moreBackupExport ?? 'Backup & Export',
        subtitle: l10n?.moreBackupSubtitle ?? 'Excel (.xlsx), CSV & PDF',
        keywords: 'spreadsheet statement import export share print',
        onTap: () => unawaited(context.push('/backup')),
      ),
      _ServiceItem(
        icon: Icons.info_outline_rounded,
        accent: AppColors.amber,
        title: l10n?.moreAssumptions ?? 'Assumptions',
        subtitle: l10n?.moreAssumptionsSubtitle ?? 'EMI & accounting rules',
        keywords: 'formula balance net position methodology',
        onTap: () => unawaited(context.push('/assumptions')),
      ),
    ];

    final updateSubtitle = updateState.isChecking
        ? 'Checking…'
        : latestAvailable != null
            ? (l10n?.settingsUpdateAvailableSubtitle(
                  latestAvailable.version.displayLabel,
                ) ??
                'Update available: ${latestAvailable.version.displayLabel}')
            : installedVersion != null
                ? (l10n?.settingsCurrentVersion(
                      installedVersion.displayLabel,
                    ) ??
                    'Current version: ${installedVersion.displayLabel}')
                : 'Fetch latest GitHub release';

    final securityServices = <_ServiceItem>[
      _ServiceItem(
        icon: Icons.settings_outlined,
        accent: slateAccent,
        title: l10n?.moreSettings ?? 'Settings',
        subtitle:
            l10n?.moreSettingsSubtitle ?? 'Theme, language, lock & alerts',
        keywords: 'dark mode bangla pin biometric reminder digits',
        onTap: () => unawaited(context.push('/settings')),
      ),
      _ServiceItem(
        icon: Icons.system_update_rounded,
        accent: AppColors.teal,
        title: l10n?.settingsCheckForUpdates ?? 'Check for Updates',
        subtitle: updateSubtitle,
        keywords: 'update version release apk upgrade latest github',
        isBusy: updateState.isChecking,
        onTap: updateState.isChecking
            ? () {}
            : () => unawaited(checkForUpdatesAndPrompt(context, ref)),
      ),
      _ServiceItem(
        icon: Icons.auto_awesome_outlined,
        accent: AppColors.teal,
        title: l10n?.moreSetupWizard ?? 'Setup Wizard',
        subtitle: l10n?.moreSetupWizardSubtitle ??
            'Re-run accounts & preferences',
        keywords: 'onboarding starter guide setup',
        onTap: () => unawaited(context.push('/onboarding')),
      ),
      if (!isGuestLocal)
        _ServiceItem(
          icon: Icons.lock_reset_rounded,
          accent: navyAccent,
          title: l10n?.moreChangePassword ?? 'Change Password',
          subtitle:
              l10n?.moreChangePasswordSubtitle ?? 'Password & device sessions',
          keywords: 'security auth account login',
          onTap: () => unawaited(context.push('/change-password')),
        ),
    ];

    final filteredFinance = financeServices.where(_matches).toList();
    final filteredSyncData = syncAndDataServices.where(_matches).toList();
    final filteredSecurity = securityServices.where(_matches).toList();
    final isSearching = _query.trim().isNotEmpty;
    final hasAnyResult = filteredFinance.isNotEmpty ||
        filteredSyncData.isNotEmpty ||
        filteredSecurity.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.moreTitle ?? 'Services'),
      ),
      body: ResponsiveCenter(
        maxWidth: 920,
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            _ProfileSummaryCard(
              initial: initial,
              displayName: displayName,
              email: email,
              isGuestLocal: isGuestLocal,
              signInLabel: l10n?.signInToSync ?? 'Sign In',
              signOutLabel: l10n?.moreSignOut ?? 'Sign out',
              onSignIn: () => unawaited(context.push('/auth')),
              onSignOut: () => unawaited(confirmSignOut()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText:
                      l10n?.servicesSearchHint ?? 'Search features & services…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: isSearching
                      ? IconButton(
                          tooltip: l10n?.servicesClearSearch ?? 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        )
                      : null,
                ),
              ),
            ),
            if (!isSearching) ...[
              SectionHeader(
                title: l10n?.servicesQuickActionsSection ?? 'Quick Actions',
              ),
              _QuickActionsBar(
                actions: [
                  _QuickActionItem(
                    icon: Icons.south_west_rounded,
                    color: AppColors.red,
                    label: l10n?.typeExpense ?? 'Expense',
                    onTap: () => unawaited(
                      showQuickAdd(
                        context,
                        prefill: const QuickAddPrefill(type: 'expense'),
                      ),
                    ),
                  ),
                  _QuickActionItem(
                    icon: Icons.north_east_rounded,
                    color: AppColors.green,
                    label: l10n?.typeIncome ?? 'Income',
                    onTap: () => unawaited(
                      showQuickAdd(
                        context,
                        prefill: const QuickAddPrefill(type: 'income'),
                      ),
                    ),
                  ),
                  _QuickActionItem(
                    icon: Icons.swap_horiz_rounded,
                    color: AppColors.teal,
                    label: l10n?.typeTransfer ?? 'Transfer',
                    onTap: () => unawaited(
                      showQuickAdd(
                        context,
                        prefill: const QuickAddPrefill(type: 'transfer'),
                      ),
                    ),
                  ),
                  _QuickActionItem(
                    icon: Icons.payments_outlined,
                    color: AppColors.amber,
                    label: l10n?.typeEmi ?? 'EMI',
                    onTap: () => unawaited(
                      showQuickAdd(
                        context,
                        prefill: const QuickAddPrefill(type: 'debtPayment'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (!hasAnyResult)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 40,
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.search_off_rounded,
                      size: 48,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n?.servicesEmptySearch ??
                          'No matching services found',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      child: Text(
                        l10n?.servicesClearSearch ?? 'Clear search',
                      ),
                    ),
                  ],
                ),
              ),
            if (filteredFinance.isNotEmpty) ...[
              SectionHeader(title: l10n?.moreFinanceSection ?? 'Finance'),
              _ServiceGrid(
                items: filteredFinance,
                compactColumns: 2,
                phoneColumns: 3,
                tabletColumns: 4,
              ),
            ],
            if (filteredSyncData.isNotEmpty) ...[
              SectionHeader(
                title: l10n?.moreSyncDataSection ?? 'Sync & Data',
              ),
              _ServiceGrid(
                items: filteredSyncData,
                compactColumns: 2,
                phoneColumns: 2,
                tabletColumns: 4,
              ),
            ],
            if (filteredSecurity.isNotEmpty) ...[
              SectionHeader(
                title: l10n?.moreSecuritySection ?? 'Security & Preferences',
              ),
              _ServiceGrid(
                items: filteredSecurity,
                compactColumns: 2,
                phoneColumns: 2,
                tabletColumns: 3,
              ),
            ],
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
                      l10n?.moreFooter ?? 'Taka Tracker • Personal Finance (BDT)',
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

class _ProfileSummaryCard extends StatelessWidget {
  const _ProfileSummaryCard({
    required this.initial,
    required this.displayName,
    required this.email,
    required this.isGuestLocal,
    required this.signInLabel,
    required this.signOutLabel,
    required this.onSignIn,
    required this.onSignOut,
  });

  final String initial;
  final String displayName;
  final String email;
  final bool isGuestLocal;
  final String signInLabel;
  final String signOutLabel;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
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
            final actionButton = isGuestLocal
                ? FilledButton.tonalIcon(
                    onPressed: onSignIn,
                    icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: Text(signInLabel),
                  )
                : TextButton.icon(
                    onPressed: onSignOut,
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: Text(signOutLabel),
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
                    child: actionButton,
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
                actionButton,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _QuickActionsBar extends StatelessWidget {
  const _QuickActionsBar({required this.actions});

  final List<_QuickActionItem> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Row(
            children: [
              for (final action in actions)
                Expanded(
                  child: InkWell(
                    onTap: action.onTap,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 4,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TintedIconBadge(
                            icon: action.icon,
                            color: action.color,
                            size: 40,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            action.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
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

class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({
    required this.items,
    required this.compactColumns,
    required this.phoneColumns,
    required this.tabletColumns,
  });

  final List<_ServiceItem> items;
  final int compactColumns;
  final int phoneColumns;
  final int tabletColumns;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final cols = width >= AppBreakpoints.tablet
              ? tabletColumns
              : (width < AppBreakpoints.compact
                  ? compactColumns
                  : phoneColumns);
          final safeCols = cols < 1 ? 1 : cols;
          const spacing = 10.0;

          final rows = <Widget>[];
          for (var i = 0; i < items.length; i += safeCols) {
            final rowChildren = <Widget>[];
            for (var c = 0; c < safeCols; c++) {
              final idx = i + c;
              if (c > 0) rowChildren.add(const SizedBox(width: spacing));
              rowChildren.add(
                Expanded(
                  child: idx < items.length
                      ? _ServiceCard(item: items[idx])
                      : const SizedBox.shrink(),
                ),
              );
            }
            if (i > 0) rows.add(const SizedBox(height: spacing));
            rows.add(
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: rowChildren,
                ),
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          );
        },
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.item});

  final _ServiceItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = item.accent ?? theme.colorScheme.primary;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TintedIconBadge(
                    icon: item.icon,
                    color: accent,
                    size: 40,
                  ),
                  const Spacer(),
                  if (item.isBusy)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: accent,
                        ),
                      ),
                    )
                  else if (item.badge != null)
                    Flexible(
                      flex: 2,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: item.badge!,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                item.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count pending',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppColors.amber,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _QuickActionItem {
  const _QuickActionItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
}

class _ServiceItem {
  const _ServiceItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.keywords = '',
    this.accent,
    this.badge,
    this.isBusy = false,
  });

  final IconData icon;
  final Color? accent;
  final String title;
  final String subtitle;
  final String keywords;
  final VoidCallback onTap;
  final Widget? badge;
  final bool isBusy;
}
