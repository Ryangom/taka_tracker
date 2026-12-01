import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/responsive_layout.dart';

/// Explains the four core financial tracking assumptions used across
/// Taka Tracker's calculators and provides direct edit actions.
class AssumptionsScreen extends ConsumerWidget {
  const AssumptionsScreen({super.key});

  static final DateFormat _dateFmt = DateFormat('d MMM yyyy');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final appSettings = ref.watch(appSettingsProvider).asData?.value;
    final startLabel = appSettings != null
        ? _dateFmt.format(appSettings.trackingStartDate.toLocal())
        : (l10n?.mainBankNotSet ?? 'Not set');

    return Scaffold(
      appBar: AppBar(title: Text(l10n?.moreAssumptions ?? 'Assumptions')),
      body: ResponsiveCenter(
        maxWidth: 840,
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.calculate_outlined,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n?.assumptionsHeading ??
                                'How Taka Tracker Calculates Your Numbers',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n?.assumptionsIntro(startLabel) ??
                                'Every figure is derived deterministically from '
                                'your accounts, loans, goals, and transactions. '
                                'Active tracking start date: $startLabel.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ResponsiveGrid(
              phoneColumns: 1,
              tabletColumns: 2,
              desktopColumns: 2,
              spacing: 12,
              runSpacing: 12,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              children: [
                _AssumptionCard(
                  icon: Icons.credit_card_outlined,
                  accent: AppColors.amber,
                  title: l10n?.assumptionsEmiTitle ?? 'Monthly EMIs',
                  body: l10n?.assumptionsEmiBody ??
                      'Each loan is treated as a monthly EMI installment. '
                          'Remaining installments decrease by 1 for each linked '
                          'Debt Payment transaction on or after your Tracking '
                          'Start Date. If an EMI amount actually covers several '
                          'months, edit the loan to record the correct monthly '
                          'installment.',
                  actionLabel: l10n?.assumptionsEditLoans ?? 'Edit Loans',
                  onAction: () => context.push('/loans'),
                ),
                _AssumptionCard(
                  icon: Icons.calendar_month_outlined,
                  accent: AppColors.teal,
                  title: l10n?.assumptionsCycleTitle ??
                      'Cycle Obligations vs Historical Expenses',
                  body: l10n?.assumptionsCycleBody ??
                      'Safe-to-Spend deducts upcoming next-cycle obligations '
                          '(credit card owed, EMIs due within 30 days, and '
                          'recurring bills due within 30 days) from your liquid '
                          'Cash & Bank balance. That next-cycle total is separate '
                          'from historical monthly expenses shown in Activity, '
                          'Budget, and Reports.',
                ),
                _AssumptionCard(
                  icon: Icons.flag_outlined,
                  accent: AppColors.navy,
                  title: l10n?.assumptionsTrackingTitle ??
                      'Tracking Start Date & Opening Balances',
                  body: l10n?.assumptionsTrackingBody ??
                      'Each account starts from its Opening Balance on the '
                          'Tracking Start Date (credit cards use a negative '
                          'opening balance for amount currently owed). Current '
                          'balances, loan installments paid, and dashboard '
                          'snapshots reconcile from that anchor forward.',
                  actionLabel: l10n?.assumptionsEditAccounts ?? 'Edit Accounts',
                  onAction: () => context.push('/accounts'),
                  secondaryActionLabel:
                      l10n?.assumptionsChangeStartDate ?? 'Change Start Date',
                  onSecondaryAction: () => context.push('/settings'),
                ),
                _AssumptionCard(
                  icon: Icons.swap_horiz_rounded,
                  accent: AppColors.green,
                  title: l10n?.assumptionsTransferTitle ?? 'Transfer Neutrality',
                  body: l10n?.assumptionsTransferBody ??
                      'Transfers between your own accounts (such as Bank → Cash, '
                          'Bank → mobile wallet, or paying off a Credit Card bill '
                          'from Bank) adjust both account balances accurately '
                          'without inflating monthly Income or Expense totals.',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AssumptionCard extends StatelessWidget {
  const _AssumptionCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accent, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              body,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null || secondaryActionLabel != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (actionLabel != null && onAction != null)
                    OutlinedButton.icon(
                      onPressed: onAction,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: Text(actionLabel!),
                    ),
                  if (secondaryActionLabel != null && onSecondaryAction != null)
                    OutlinedButton.icon(
                      onPressed: onSecondaryAction,
                      icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                      label: Text(secondaryActionLabel!),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
