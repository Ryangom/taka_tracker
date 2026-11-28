import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/money_text.dart';
import '../../widgets/state_views.dart';
import '../../widgets/status_badge.dart';
import '../quick_add/quick_add_sheet.dart';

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

  @override
  void initState() {
    super.initState();
    // Move initial sync out of build().
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = ref.read(currentUserProvider);
      if (user != null && _lastSyncedUserId != user.id) {
        _lastSyncedUserId = user.id;
        ref.read(syncControllerProvider.notifier).ensureInitialSync(user.id);
      }
    });
  }

  Future<void> _handleSync() async {
    final res = await ref.read(syncControllerProvider.notifier).syncNow();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message ?? (res.ok ? 'Synced' : 'Sync failed'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(dashboardSnapshotProvider);
    final syncState = ref.watch(syncControllerProvider);
    final privacy = ref.watch(privacyModeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(size: 28, borderRadius: 8),
            SizedBox(width: 10),
            Text('Taka Tracker'),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(privacy
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,),
            tooltip: privacy ? 'Show balances' : 'Hide balances',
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
              tooltip: 'Sync with Supabase',
              onPressed: _handleSync,
            ),
        ],
      ),
      body: snapshot.when(
        data: (data) => RefreshIndicator(
          onRefresh: _handleSync,
          child: _DashboardBody(data: data),
        ),
        loading: () => ListView(
          children: const [
            SkeletonCard(height: 140),
            SkeletonCard(height: 120),
            SkeletonCard(height: 120),
          ],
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
    final monthly = ref.watch(monthlySummaryProvider);
    final loans = ref.watch(upcomingLoansProvider);
    final dueRecurring = ref.watch(dueRecurringProvider);
    final accounts = ref.watch(accountBalancesProvider);
    final budgetWatch = ref.watch(budgetWatchProvider);
    final txns = ref.watch(txnViewsProvider);

    final watchItems = budgetWatch.asData?.value ??
        const <BudgetWatchItem>[];
    final alertItems =
        watchItems.where((w) => w.pctUsed >= 0.8).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _HeroCard(data: data, safeToSpend: safeToSpend),
        const _KpiGrid(),
        const _QuickActionsRow(),
        if (monthly.asData != null) _CashFlowCard(summary: monthly.asData!.value),
        _ActionStrip(
          loans: loans.asData?.value ?? const [],
          dueRecurring: dueRecurring.asData?.value ?? const [],
        ),
        if (accounts.asData != null)
          _AccountsStrip(items: accounts.asData!.value),
        if (alertItems.isNotEmpty)
          _BudgetWatchAlert(items: alertItems),
        _RecentActivity(
          txns: txns.asData?.value ?? const [],
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.data, required this.safeToSpend});

  final DashboardSnapshot data;
  final AsyncValue<int> safeToSpend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gradient =
        theme.brightness == Brightness.dark ? AppGradients.heroDark : AppGradients.hero;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Container(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Net Position',
                style: TextStyle(color: Colors.white70, fontSize: 13),),
            const SizedBox(height: 4),
            MoneyText(
              paisa: data.netPosition,
              respectPrivacy: true,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.bolt_rounded, color: Colors.white, size: 16),
                  const SizedBox(width: 6),
                  const Text('Safe to spend',
                      style: TextStyle(color: Colors.white70, fontSize: 12),),
                  const SizedBox(width: 6),
                  safeToSpend.when(
                    data: (v) => MoneyText(
                      paisa: v,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    loading: () => const SizedBox(width: 12, height: 12),
                    error: (_, __) => const Text('—',
                        style: TextStyle(color: Colors.white),),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SubStat(
                    label: 'Assets',
                    paisa: data.cashAndBank + data.totalSavings,
                  ),
                ),
                Expanded(
                  child: _SubStat(
                    label: 'Liabilities',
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
        MoneyText(
          paisa: paisa,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15,),
        ),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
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
    final items = [
      ('Cash & Bank', data.cashAndBank, AppColors.green, Icons.account_balance_wallet_outlined),
      ('Credit Card Owed', data.cardOwed, AppColors.red, Icons.credit_card_rounded),
      ('EMI Outstanding', data.emiOutstanding, AppColors.amber, Icons.event_repeat_rounded),
      ('Savings', data.totalSavings, AppColors.teal, Icons.savings_outlined),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (title, value, color, icon) in items)
            SizedBox(
              width: (MediaQuery.sizeOf(context).width - 32) / 2,
              child: Card(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: color, width: 4)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 16, color: color),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(title,
                                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: MoneyText(
                          paisa: value,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickActionsRow extends StatelessWidget {
  const _QuickActionsRow();

  @override
  Widget build(BuildContext context) {
    final actions = [
      ('Expense', Icons.north_east_rounded, AppColors.red, 'expense'),
      ('Income', Icons.south_west_rounded, AppColors.green, 'income'),
      ('Transfer', Icons.swap_horiz_rounded, AppColors.teal, 'transfer'),
      ('Pay EMI', Icons.credit_card_rounded, AppColors.amber, 'debtPayment'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          for (final (label, icon, color, type) in actions)
            _QuickAction(
              label: label,
              icon: icon,
              color: color,
              onTap: () => showQuickAdd(context, prefill: QuickAddPrefill(type: type)),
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
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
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
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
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
    final rate = summary.savingsRatePerMille;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This Month',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _FlowItem(label: 'Income', paisa: summary.income, color: AppColors.green),
                _FlowItem(label: 'Expenses', paisa: summary.expenses, color: AppColors.red),
                _FlowItem(label: 'Debt Paid', paisa: summary.debtPaid, color: AppColors.amber),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Net cash flow:'),
                const SizedBox(width: 6),
                MoneyText(
                  paisa: summary.netCashFlow,
                  colorizeBySign: true,
                  showSign: true,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('Saved ${(rate / 10).toStringAsFixed(0)}%',
                      style: const TextStyle(
                        color: AppColors.teal,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),),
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
  const _FlowItem({required this.label, required this.paisa, required this.color});
  final String label;
  final int paisa;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        MoneyText(paisa: paisa, style: const TextStyle(fontWeight: FontWeight.w700)),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Action Required'),
        for (final lp in dueLoans.take(3))
          _ActionRow(
            icon: Icons.credit_card_rounded,
            color: AppColors.amber,
            title: '${lp.loan.name} EMI',
            subtitle: 'Next ${dateFmt.format(lp.nextDue!)}',
            amount: lp.loan.monthlyEmi,
            actionLabel: 'Pay',
            onAction: () => showQuickAdd(
              context,
              prefill: QuickAddPrefill(
                type: 'debtPayment',
                linkedTo: lp.loan.name,
                amountPaisa: lp.loan.monthlyEmi,
              ),
            ),
          ),
        for (final r in dueRecurring.take(3))
          _ActionRow(
            icon: r.isIncome ? Icons.south_west_rounded : Icons.north_east_rounded,
            color: r.isIncome ? AppColors.green : AppColors.red,
            title: r.title,
            subtitle: 'Due ${dateFmt.format(r.nextDueDate)}',
            amount: r.amount,
            actionLabel: 'Log',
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
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.14),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MoneyText(paisa: amount, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Accounts',
          trailing: TextButton(
            onPressed: () => context.push('/accounts'),
            child: const Text('See all'),
          ),
        ),
        SizedBox(
          height: 116,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final it = items[i];
              final color = it.account.type.isCreditCard ? AppColors.red : AppColors.teal;
              return SizedBox(
                width: 160,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(it.account.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),),
                        const SizedBox(height: 6),
                        MoneyText(
                          paisa: it.balance,
                          style: TextStyle(color: color, fontWeight: FontWeight.w700),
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
                                    backgroundColor: AppColors.red.withValues(alpha: 0.15),
                                    color: AppColors.red,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              StatusBadge.utilization(it.utilization!),
                            ],
                          )
                        else
                          Text(it.account.type.name,
                              style: Theme.of(context).textTheme.labelSmall,),
                      ],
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
    final worst = items.reduce((a, b) => a.pctUsed >= b.pctUsed ? a : b);
    return Card(
      color: AppColors.amber.withValues(alpha: 0.12),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        leading: const Icon(Icons.warning_amber_rounded, color: AppColors.amber),
        title: Text('${worst.line.category} at ${(worst.pctUsed * 100).round()}%'),
        subtitle: const Text('Budget watch — 80% or more used'),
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
    final recent = txns.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Recent Activity',
          trailing: TextButton(
            onPressed: () => context.go('/transactions'),
            child: const Text('See all'),
          ),
        ),
        if (recent.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('No transactions yet. Tap + to add one.'),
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