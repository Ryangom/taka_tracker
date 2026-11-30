import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import 'loan_form_sheet.dart';

/// Loans & EMIs: progress cards with paid x/y, next due, final debt-free date,
/// status badge, Mark Paid (logs a DebtPayment) and edit.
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
                children: [
                  ResponsiveGrid(
                    phoneColumns: 1,
                    tabletColumns: 2,
                    desktopColumns: 2,
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final total = progress.paid + progress.left;
    final paidFraction = total == 0 ? 0.0 : progress.paid / total;
    final nextDue = progress.nextDue;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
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
                    child: Text(
                      progress.loan.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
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
                  color: AppColors.teal,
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
                  MoneyText(
                    paisa: progress.loan.monthlyEmi,
                    style: theme.textTheme.labelMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      nextDue == null
                          ? '${l10n?.statusCleared ?? 'Cleared'} 🎉'
                          : 'Next: ${nextDue.toLocal().year}-${nextDue.toLocal().month.toString().padLeft(2, '0')}-${nextDue.toLocal().day.toString().padLeft(2, '0')}'
                              '  •  Debt-free: ${progress.finalDue.toLocal().year}-${progress.finalDue.toLocal().month.toString().padLeft(2, '0')}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  if (nextDue != null) ...[
                    const SizedBox(width: 8),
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