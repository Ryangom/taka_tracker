import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../data/update/app_update_service.dart';
import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/dashboard_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/app_update_dialog.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import '../../widgets/status_badge.dart';
import '../quick_add/quick_add_sheet.dart';
import 'dashboard_breakdown_sheet.dart';

/// Executive dashboard: Hero Net Position + Safe to Spend, KPI grid, quick
/// actions, monthly cash flow, action-required strip, accounts strip, budget
/// watch and recent activity.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String? _lastSyncedUserId;
  bool _ranAutoLog = false;

  @override
  void initState() {
    super.initState();
    // Move initial sync and recurring auto-log out of build().
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_ranAutoLog) {
        _ranAutoLog = true;
        unawaited(_runAutoLogRecurring());
      }
      final user = ref.read(currentUserProvider);
      if (user != null && _lastSyncedUserId != user.id) {
        _lastSyncedUserId = user.id;
        ref.read(syncControllerProvider.notifier).ensureInitialSync(user.id);
      }
      unawaited(_checkForAppUpdate());
    });
  }

  Future<void> _checkForAppUpdate() async {
    try {
      // Remove stale .tmp files and any cached APK that is already installed.
      unawaited(ref.read(appUpdateServiceProvider).cleanupObsoleteCachedApks());
      final result = await ref
          .read(appUpdateControllerProvider.notifier)
          .checkForUpdate(manual: false);
      if (!mounted) return;
      if (result.status == UpdateCheckStatus.updateAvailable &&
          result.release != null) {
        await showAppUpdateDialog(
          context,
          release: result.release!,
          installedVersion: result.installedVersion,
          allowSkip: true,
        );
      }
    } catch (_) {
      // Safe no-op in standalone tests or offline environments.
    }
  }

  Future<void> _runAutoLogRecurring() async {
    try {
      final posted =
          await ref.read(databaseProvider).recurringDao.processAutoLogDueRules();
      if (posted > 0) {
        unawaited(ref.read(syncControllerProvider.notifier).syncNow());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Auto-logged $posted recurring '
                '${posted == 1 ? 'transaction' : 'transactions'}.',
              ),
            ),
          );
        }
      }
    } catch (_) {
      // Safe no-op in tests or when DB isn't ready.
    }
  }

  Future<void> _handleSync() async {
    final res = await ref.read(syncControllerProvider.notifier).syncNow();
    if (!mounted) return;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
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

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(dashboardSnapshotProvider);
    final syncState = ref.watch(syncControllerProvider);
    final privacy = ref.watch(privacyModeProvider);

    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 28, borderRadius: 8),
            const SizedBox(width: 10),
            Text(l10n?.appTitle ?? 'Taka Tracker'),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(privacy
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,),
            tooltip: privacy
                ? (l10n?.homeShowBalances ?? 'Show balances')
                : (l10n?.homeHideBalances ?? 'Hide balances'),
            onPressed: () =>
                ref.read(privacyModeNotifierProvider.notifier).toggle(),
          ),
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
              tooltip: l10n?.homeSyncTooltip ?? 'Sync with Supabase',
              onPressed: _handleSync,
            ),
        ],
      ),
      body: snapshot.when(
        data: (data) => RefreshIndicator(
          onRefresh: _handleSync,
          child: _DashboardBody(data: data),
        ),
        loading: () => ResponsiveCenter(
          maxWidth: 1020,
          child: ListView(
            children: const [
              SkeletonCard(height: 140),
              SkeletonCard(height: 120),
              SkeletonCard(height: 120),
            ],
          ),
        ),
        error: (e, _) => ErrorStateView(
          message: 'Could not load dashboard: $e',
          onRetry: _handleSync,
        ),
      ),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({required this.data});

  final DashboardSnapshot data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final safeToSpend = ref.watch(safeToSpendProvider);
    final breakdown = ref.watch(dashboardBreakdownProvider);
    final monthly = ref.watch(monthlySummaryProvider);
    final loans = ref.watch(upcomingLoansProvider);
    final dueRecurring = ref.watch(dueRecurringProvider);
    final accounts = ref.watch(accountBalancesProvider);
    final budgetWatch = ref.watch(budgetWatchProvider);
    final iouSummary = ref.watch(iouSummaryProvider).asData?.value;
    final txns = ref.watch(txnViewsProvider);

    final watchItems = budgetWatch.asData?.value ??
        const <BudgetWatchItem>[];
    final alertItems =
        watchItems.where((w) => w.pctUsed >= 0.8).toList();

    return ResponsiveCenter(
      maxWidth: 1020,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _HeroCard(
            data: data,
            safeToSpend: safeToSpend,
            breakdown: breakdown.asData?.value,
          ),
          const _KpiGrid(),
          const _QuickActionsRow(),
          if (monthly.asData != null)
            _CashFlowCard(summary: monthly.asData!.value),
          _ActionStrip(
            loans: loans.asData?.value ?? const [],
            dueRecurring: dueRecurring.asData?.value ?? const [],
          ),
          if (accounts.asData != null)
            _AccountsStrip(items: accounts.asData!.value),
          if (iouSummary != null &&
              (iouSummary.totalPabo > 0 ||
                  iouSummary.totalDibo > 0 ||
                  iouSummary.openCount > 0))
            _PaboDiboHomeCard(summary: iouSummary),
          if (alertItems.isNotEmpty) _BudgetWatchAlert(items: alertItems),
          _RecentActivity(
            txns: txns.asData?.value ?? const [],
          ),
        ],
      ),
    );
  }
}

class _PaboDiboHomeCard extends StatelessWidget {
  const _PaboDiboHomeCard({required this.summary});

  final IouSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => unawaited(context.push('/ious')),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const TintedIconBadge(
                      icon: Icons.handshake_outlined,
                      color: AppColors.teal,
                      size: 32,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n?.paboDiboTitle ?? 'Pabo / Dibo',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      l10n?.dashboardSeeAll ?? 'See all',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n?.totalPabo ?? 'Total Pabo',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          MoneyText(
                            paisa: summary.totalPabo,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.green,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n?.totalDibo ?? 'Total Dibo',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          MoneyText(
                            paisa: summary.totalDibo,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.red,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          l10n?.iouNet ?? 'Net',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        MoneyText(
                          paisa: summary.net,
                          showSign: true,
                          colorizeBySign: true,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.data,
    required this.safeToSpend,
    this.breakdown,
  });

  final DashboardSnapshot data;
  final AsyncValue<int> safeToSpend;
  final DashboardBreakdown? breakdown;

  void _openBreakdown(
    BuildContext context,
    DashboardBreakdown value, {
    required bool focusSafeToSpend,
  }) {
    unawaited(
      showAppBottomSheet<void>(
        context: context,
        builder: (sheetCtx) => DashboardBreakdownSheet(
          breakdown: value,
          focusSafeToSpend: focusSafeToSpend,
          onViewAssumptions: () {
            Navigator.of(sheetCtx).pop();
            unawaited(context.push('/assumptions'));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final gradient = theme.brightness == Brightness.dark
        ? AppGradients.heroDark
        : AppGradients.hero;
    final breakdownValue = breakdown;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Container(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n?.dashboardNetPosition ?? 'Net Position',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
                IconButton(
                  key: const Key('hero_breakdown_button'),
                  onPressed: breakdownValue == null
                      ? null
                      : () => _openBreakdown(
                            context,
                            breakdownValue,
                            focusSafeToSpend: false,
                          ),
                  icon: const Icon(
                    Icons.info_outline_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                  tooltip: l10n?.breakdownTitle ?? 'How this is calculated',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: MoneyText(
                paisa: data.netPosition,
                respectPrivacy: true,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: const Key('safe_to_spend_pill'),
                borderRadius: BorderRadius.circular(999),
                onTap: breakdownValue == null
                    ? null
                    : () => _openBreakdown(
                          context,
                          breakdownValue,
                          focusSafeToSpend: true,
                        ),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.bolt_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n?.dashboardSafeToSpend ?? 'Safe to spend',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: safeToSpend.when(
                            data: (v) => MoneyText(
                              paisa: v,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            loading: () =>
                                const SizedBox(width: 12, height: 12),
                            error: (_, __) => const Text(
                              '—',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.info_outline_rounded,
                        color: Colors.white70,
                        size: 14,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SubStat(
                    label: l10n?.dashboardAssets ?? 'Assets',
                    paisa: data.cashAndBank + data.totalSavings,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SubStat(
                    label: l10n?.dashboardLiabilities ?? 'Liabilities',
                    paisa: data.cardOwed + data.emiOutstanding,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SubStat extends StatelessWidget {
  const _SubStat({required this.label, required this.paisa});
  final String label;
  final int paisa;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: MoneyText(
            paisa: paisa,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white60, fontSize: 11),
        ),
      ],
    );
  }
}

class _KpiGrid extends ConsumerWidget {
  const _KpiGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(dashboardSnapshotProvider);
    final data = snapshot.asData?.value;
    if (data == null) return const SizedBox.shrink();
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final items = [
      (
        l10n?.dashboardCashAndBank ?? 'Cash & Bank',
        data.cashAndBank,
        AppColors.green,
        Icons.account_balance_wallet_outlined,
      ),
      (
        l10n?.dashboardCardOwed ?? 'Credit Card Owed',
        data.cardOwed,
        AppColors.red,
        Icons.credit_card_rounded,
      ),
      (
        l10n?.dashboardEmiOutstanding ?? 'EMI Outstanding',
        data.emiOutstanding,
        AppColors.amber,
        Icons.event_repeat_rounded,
      ),
      (
        l10n?.dashboardSavings ?? 'Savings',
        data.totalSavings,
        AppColors.teal,
        Icons.savings_outlined,
      ),
    ];
    return ResponsiveGrid(
      phoneColumns: 2,
      tabletColumns: 4,
      desktopColumns: 4,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      children: [
        for (final (title, value, color, icon) in items)
          Card(
            margin: EdgeInsets.zero,
            child: Container(
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: color, width: 4)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 16, color: color),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: MoneyText(
                      paisa: value,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _QuickActionsRow extends ConsumerWidget {
  const _QuickActionsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountViewsProvider).asData?.value;
    const calc = AccountCalculator();
    String? defaultFor(String typeName) {
      if (accounts == null) return null;
      final account = calc.defaultAccountFor(
        TransactionType.fromName(typeName),
        accounts,
      );
      return account?.name;
    }

    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final actions = [
      (
        l10n?.typeExpense ?? 'Expense',
        Icons.north_east_rounded,
        AppColors.red,
        'expense',
      ),
      (
        l10n?.typeIncome ?? 'Income',
        Icons.south_west_rounded,
        AppColors.green,
        'income',
      ),
      (
        l10n?.typeTransfer ?? 'Transfer',
        Icons.swap_horiz_rounded,
        AppColors.teal,
        'transfer',
      ),
      (
        l10n?.homePayEmi ?? 'Pay EMI',
        Icons.event_repeat_rounded,
        AppColors.amber,
        'debtPayment',
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Row(
        children: [
          for (final (label, icon, color, type) in actions)
            Expanded(
              child: _QuickAction(
                label: label,
                icon: icon,
                color: color,
                onTap: () => showQuickAdd(
                  context,
                  prefill: QuickAddPrefill(
                    type: type,
                    accountFrom: defaultFor(type),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _CashFlowCard extends StatelessWidget {
  const _CashFlowCard({required this.summary});
  final MonthlySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final rate = summary.savingsRatePerMille;
    final savedPct = (rate / 10).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n?.dashboardThisMonth ?? 'This Month',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _FlowItem(
                    label: l10n?.typeIncome ?? 'Income',
                    paisa: summary.income,
                    color: AppColors.green,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FlowItem(
                    label: l10n?.homeExpenses ?? 'Expenses',
                    paisa: summary.expenses,
                    color: AppColors.red,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _FlowItem(
                    label: l10n?.homeDebtPaid ?? 'Debt Paid',
                    paisa: summary.debtPaid,
                    color: AppColors.amber,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n?.homeNetCashFlow ?? 'Net cash flow:'),
                    const SizedBox(width: 6),
                    MoneyText(
                      paisa: summary.netCashFlow,
                      colorizeBySign: true,
                      showSign: true,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    l10n?.homeSavedPct(savedPct) ?? 'Saved $savedPct%',
                    style: const TextStyle(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FlowItem extends StatelessWidget {
  const _FlowItem({
    required this.label,
    required this.paisa,
    required this.color,
  });
  final String label;
  final int paisa;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: MoneyText(
            paisa: paisa,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _ActionStrip extends ConsumerWidget {
  const _ActionStrip({required this.loans, required this.dueRecurring});
  final List<LoanProgress> loans;
  final List<RecurringRuleView> dueRecurring;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dueLoans = loans.where((l) => l.nextDue != null).toList();
    final hasAny = dueLoans.isNotEmpty || dueRecurring.isNotEmpty;
    if (!hasAny) return const SizedBox.shrink();

    final dateFmt = DateFormat('d MMM yyyy');
    final accounts = ref.watch(accountViewsProvider).asData?.value;
    final defaultFrom = accounts == null
        ? null
        : const AccountCalculator()
            .defaultAccountFor(TransactionType.debtPayment, accounts)
            ?.name;

    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n?.dashboardActionRequired ?? 'Action Required',
        ),
        for (final lp in dueLoans.take(3))
          _ActionRow(
            icon: Icons.event_repeat_rounded,
            color: AppColors.amber,
            title: '${lp.loan.name} EMI',
            subtitle: 'Next ${dateFmt.format(lp.nextDue!)}',
            amount: lp.loan.monthlyEmi,
            actionLabel: l10n?.actionPay ?? 'Pay',
            onAction: () => showQuickAdd(
              context,
              prefill: QuickAddPrefill(
                type: 'debtPayment',
                linkedTo: lp.loan.name,
                amountPaisa:
                    lp.loan.monthlyEmi > 0 ? lp.loan.monthlyEmi : null,
                accountFrom: defaultFrom,
              ),
            ),
          ),
        for (final r in dueRecurring.take(3))
          _ActionRow(
            icon: r.isIncome
                ? Icons.south_west_rounded
                : Icons.north_east_rounded,
            color: r.isIncome ? AppColors.green : AppColors.red,
            title: r.title,
            subtitle: 'Due ${dateFmt.format(r.nextDueDate)}',
            amount: r.amount,
            actionLabel: l10n?.actionLog ?? 'Log',
            onAction: () async {
              final db = ref.read(databaseProvider);
              await db.transactionsDao.upsert(
                date: DateTime.now().toUtc(),
                type: r.type.name,
                category: r.category,
                accountFrom: r.accountFrom,
                amount: r.amount,
                description: r.title,
              );
              await db.recurringDao.markPosted(r.id);
              unawaited(ref.read(syncControllerProvider.notifier).syncNow());
            },
          ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.actionLabel,
    required this.onAction,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final int amount;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            TintedIconBadge(icon: icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 112),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: MoneyText(
                      paisa: amount,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      minimumSize: const Size(56, 32),
                    ),
                    onPressed: onAction,
                    child: Text(actionLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountsStrip extends StatelessWidget {
  const _AccountsStrip({required this.items});

  final List<AccountBalance> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n?.moreAccounts ?? 'Accounts',
          trailing: TextButton(
            onPressed: () => context.push('/accounts'),
            child: Text(l10n?.dashboardSeeAll ?? 'See all'),
          ),
        ),
        SizedBox(
          height: 124,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final it = items[i];
              final color =
                  it.account.type.isCreditCard ? AppColors.red : AppColors.teal;
              return SizedBox(
                width: 168,
                child: Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: InkWell(
                    onTap: () => context.push('/accounts/${it.account.id}'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              TintedIconBadge(
                                icon: AppIcons.forAccountType(it.account.type),
                                color: AppIcons.colorForAccountType(
                                  it.account.type,
                                ),
                                size: 28,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  it.account.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (it.account.isPrimary) ...[
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primaryContainer,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    l10n?.mainBadge ?? 'Main',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onPrimaryContainer,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: MoneyText(
                              paisa: it.balance,
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (it.utilization != null)
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: it.utilization!.clamp(0.0, 1.0),
                                      minHeight: 6,
                                      backgroundColor: AppColors.red
                                          .withValues(alpha: 0.15),
                                      color: AppColors.red,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                StatusBadge.utilization(it.utilization!),
                              ],
                            )
                          else
                            Text(
                              AppIcons.labelForAccountType(it.account.type),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BudgetWatchAlert extends StatelessWidget {
  const _BudgetWatchAlert({required this.items});
  final List<BudgetWatchItem> items;

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final worst = items.reduce((a, b) => a.pctUsed >= b.pctUsed ? a : b);
    return Card(
      color: AppColors.amber.withValues(alpha: 0.12),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: const Icon(Icons.warning_amber_rounded, color: AppColors.amber),
        title: Text('${worst.line.category} at ${(worst.pctUsed * 100).round()}%'),
        subtitle: Text(
          l10n?.homeBudgetWatchSubtitle ?? 'Budget watch — 80% or more used',
        ),
        trailing: StatusBadge.budget(worst.status),
      ),
    );
  }
}

class _RecentActivity extends StatelessWidget {
  const _RecentActivity({required this.txns});
  final List<TxnView> txns;

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final recent = txns.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n?.dashboardRecentActivity ?? 'Recent Activity',
          trailing: TextButton(
            onPressed: () => context.go('/transactions'),
            child: Text(l10n?.dashboardSeeAll ?? 'See all'),
          ),
        ),
        if (recent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              l10n?.transactionsEmpty ?? 'No transactions yet. Tap + to add one.',
            ),
          )
        else
          for (final t in recent)
            ListTile(
              leading: CategoryBadge(
                iconKey: CategoryIconCatalog.keyForName(t.category),
                colorValue: CategoryIconCatalog.colorForName(t.category).toARGB32(),
              ),
              title: Text(t.description.isEmpty ? t.category : t.description,
                  maxLines: 1, overflow: TextOverflow.ellipsis,),
              subtitle: Text('${t.category} • ${t.accountFrom}'),
              trailing: TxnAmountText(txn: t),
            ),
      ],
    );
  }
}