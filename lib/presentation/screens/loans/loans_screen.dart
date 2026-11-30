import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import '../../widgets/status_badge.dart';
import '../quick_add/quick_add_sheet.dart' show QuickAddPrefill;
import '../transactions/transaction_detail_sheet.dart';
import 'loan_form_sheet.dart';

/// Loans & EMIs: summary header + progress cards with paid x/y, outstanding
/// balance, next due, final debt-free date, status badge, payment history,
/// Mark Paid (logs a DebtPayment) and edit.
class LoansScreen extends StatelessWidget {
  const LoansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      appBar: AppBar(title: Text(l10n?.loansTitle ?? 'Loans & EMIs')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => const LoanFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n?.actionAdd ?? 'Add'),
      ),
      body: const LoansTabBody(),
    );
  }
}

/// Reusable Loans & EMIs body hosted inside both [LoansScreen] and PlanScreen.
class LoansTabBody extends ConsumerWidget {
  const LoansTabBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final loans = ref.watch(upcomingLoansProvider);
    return ResponsiveCenter(
      maxWidth: 960,
      child: loans.when(
        data: (items) => items.isEmpty
            ? EmptyStateView(
                icon: Icons.credit_card_off_outlined,
                title: l10n?.loansEmptyTitle ?? 'No loans',
                message: l10n?.loansEmptyMessage ??
                    'Add a loan to track EMIs and payoff.',
              )
            : ListView(
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  _LoansSummaryCard(items: items),
                  ResponsiveGrid(
                    phoneColumns: 1,
                    tabletColumns: 2,
                    desktopColumns: 2,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    children: [for (final lp in items) _LoanCard(progress: lp)],
                  ),
                ],
              ),
        loading: () => ListView(
          children: const [SkeletonCard(), SkeletonCard()],
        ),
        error: (e, _) => ErrorStateView(message: 'Error: $e'),
      ),
    );
  }
}

class _LoansSummaryCard extends StatelessWidget {
  const _LoansSummaryCard({required this.items});
  final List<LoanProgress> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final active = items.where((lp) => lp.left > 0).toList();
    final totalOutstanding =
        items.fold<int>(0, (sum, lp) => sum + lp.outstanding);
    final monthlyCommitment =
        active.fold<int>(0, (sum, lp) => sum + lp.loan.monthlyEmi);

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n?.dashboardEmiOutstanding ?? 'EMI Outstanding',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  MoneyText(
                    paisa: totalOutstanding,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: totalOutstanding > 0
                          ? AppColors.amber
                          : AppColors.green,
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
                    'Monthly EMI',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  MoneyText(
                    paisa: monthlyCommitment,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Chip(
              visualDensity: VisualDensity.compact,
              label: Text(
                '${active.length}/${items.length}',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoanCard extends ConsumerWidget {
  const _LoanCard({required this.progress});
  final LoanProgress progress;

  /// Opens Quick Add prefilled with the EMI payment so the user confirms or
  /// switches the funding account before any money is debited.
  Future<void> _markPaid(BuildContext context, WidgetRef ref) async {
    final accounts = await ref.read(accountViewsProvider.future);
    if (!context.mounted) return;
    final accountFrom = const AccountCalculator()
        .defaultAccountFor(TransactionType.debtPayment, accounts)
        ?.name;
    await showQuickAdd(
      context,
      prefill: QuickAddPrefill(
        type: 'debtPayment',
        linkedTo: progress.loan.name,
        amountPaisa:
            progress.loan.monthlyEmi > 0 ? progress.loan.monthlyEmi : null,
        accountFrom: accountFrom,
      ),
    );
  }

  void _showHistory(BuildContext context) {
    showAppBottomSheet<void>(
      context: context,
      builder: (_) => _LoanHistorySheet(loan: progress.loan),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final total = progress.paid + progress.left;
    final paidFraction = total == 0 ? 1.0 : progress.paid / total;
    final nextDue = progress.nextDue;
    final dateFmt = DateFormat('d MMM yyyy');
    final monthFmt = DateFormat('MMM yyyy');

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => LoanFormSheet(editing: progress.loan),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const TintedIconBadge(
                    icon: Icons.event_repeat_rounded,
                    color: AppColors.amber,
                    size: 38,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          progress.loan.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (progress.outstanding > 0)
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${l10n?.budgetRemaining ?? 'Remaining'}: ',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              MoneyText(
                                paisa: progress.outstanding,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.amber,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge.loan(progress.status),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: paidFraction.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: AppColors.teal.withValues(alpha: 0.15),
                  color: nextDue == null ? AppColors.green : AppColors.teal,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n?.loansPaidProgress(progress.paid, total) ??
                        'Paid ${progress.paid}/$total',
                    style: theme.textTheme.labelMedium,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MoneyText(
                        paisa: progress.loan.monthlyEmi,
                        style: theme.textTheme.labelMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '/mo',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (progress.loan.notes != null &&
                  progress.loan.notes!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  progress.loan.notes!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      nextDue == null
                          ? '${l10n?.statusCleared ?? 'Cleared'} 🎉'
                          : 'Next: ${dateFmt.format(nextDue.toLocal())}'
                              '  •  Debt-free: ${monthFmt.format(progress.finalDue.toLocal())}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Payment history',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showHistory(context),
                    icon: const Icon(Icons.history_rounded, size: 20),
                  ),
                  if (nextDue != null) ...[
                    const SizedBox(width: 4),
                    FilledButton(
                      onPressed: () => _markPaid(context, ref),
                      child: Text(l10n?.iouMarkPaid ?? 'Mark Paid'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoanHistorySheet extends ConsumerWidget {
  const _LoanHistorySheet({required this.loan});
  final LoanView loan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final txnsAsync = ref.watch(txnViewsProvider);
    final dateFmt = DateFormat('d MMM yyyy');

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: txnsAsync.when(
          data: (allTxns) {
            final target = loan.name.trim();
            final payments = allTxns
                .where(
                  (t) =>
                      t.type == TransactionType.debtPayment &&
                      (t.linkedTo?.trim() ?? '') == target,
                )
                .toList()
              ..sort((a, b) => b.date.compareTo(a.date));
            final totalPaid =
                payments.fold<int>(0, (sum, t) => sum + t.amount);

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${loan.name} — Payment History',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    MoneyText(
                      paisa: totalPaid,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.teal,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (payments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No EMI payments logged for ${loan.name} yet.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: payments.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final t = payments[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const TintedIconBadge(
                            icon: Icons.event_repeat_rounded,
                            color: AppColors.amber,
                            size: 36,
                          ),
                          title: Text(
                            t.description.isNotEmpty
                                ? t.description
                                : '${loan.name} EMI',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${dateFmt.format(t.date.toLocal())} • ${t.accountFrom}',
                          ),
                          trailing: MoneyText(
                            paisa: t.amount,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          onTap: () {
                            Navigator.of(context).pop();
                            showAppBottomSheet<void>(
                              context: context,
                              builder: (_) => TransactionDetailSheet(txn: t),
                            );
                          },
                        );
                      },
                    ),
                  ),
              ],
            );
          },
          loading: () => const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Text('Error: $e'),
        ),
      ),
    );
  }
}
