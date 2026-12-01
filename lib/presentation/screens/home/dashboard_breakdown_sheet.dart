import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../domain/calculators/dashboard_calculator.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/money_text.dart';

/// Modal bottom sheet explaining how Net Position and Safe to Spend are
/// computed from the current [DashboardBreakdown].
class DashboardBreakdownSheet extends StatelessWidget {
  const DashboardBreakdownSheet({
    super.key,
    required this.breakdown,
    this.focusSafeToSpend = false,
    this.onViewAssumptions,
  });

  final DashboardBreakdown breakdown;
  final bool focusSafeToSpend;
  final VoidCallback? onViewAssumptions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);

    final netPositionSection = _NetPositionCard(
      breakdown: breakdown,
      l10n: l10n,
      isFocused: !focusSafeToSpend,
    );
    final safeToSpendSection = _SafeToSpendCard(
      breakdown: breakdown,
      l10n: l10n,
      isFocused: focusSafeToSpend,
    );

    final sections = focusSafeToSpend
        ? [safeToSpendSection, const SizedBox(height: 12), netPositionSection]
        : [netPositionSection, const SizedBox(height: 12), safeToSpendSection];

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(
                  Icons.calculate_outlined,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n?.breakdownTitle ?? 'How this is calculated',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...sections,
            if (onViewAssumptions != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onViewAssumptions,
                icon: const Icon(Icons.info_outline_rounded, size: 18),
                label: Text(
                  l10n?.breakdownViewAssumptions ?? 'View Tracking Assumptions',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NetPositionCard extends StatelessWidget {
  const _NetPositionCard({
    required this.breakdown,
    required this.l10n,
    required this.isFocused,
  });

  final DashboardBreakdown breakdown;
  final AppLocalizations? l10n;
  final bool isFocused;

  @override
  Widget build(BuildContext context) {
    final cashLabel = l10n?.dashboardCashAndBank ?? 'Cash & Bank';
    final cardOwedLabel = l10n?.dashboardCardOwed ?? 'Credit Card Owed';
    final netLabel = l10n?.dashboardNetPosition ?? 'Net Position';

    return _SectionCard(
      title: netLabel,
      icon: Icons.account_balance_wallet_outlined,
      accentColor: AppColors.navy,
      isFocused: isFocused,
      children: [
        _BreakdownRow(
          label: '+ $cashLabel',
          paisa: breakdown.cashAndBank,
          isAddition: true,
        ),
        if (breakdown.cardPositiveCredit > 0)
          _BreakdownRow(
            label:
                '+ ${l10n?.breakdownCardOverpayment ?? 'Card Overpayment Credit'}',
            paisa: breakdown.cardPositiveCredit,
            isAddition: true,
          ),
        _BreakdownRow(
          label: '+ ${l10n?.breakdownEarmarkedSavings ?? 'Earmarked Savings'}',
          paisa: breakdown.totalSavings,
          isAddition: true,
        ),
        _BreakdownRow(
          label: '− $cardOwedLabel',
          paisa: -breakdown.cardOwed,
          isAddition: false,
        ),
        _BreakdownRow(
          label: '− ${l10n?.breakdownEmiCommitments ?? 'EMI Commitments'}',
          note: l10n?.breakdownEmiCommitmentsNote ??
              'Remaining scheduled installments',
          paisa: -breakdown.emiOutstanding,
          isAddition: false,
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Divider(height: 1),
        ),
        _TotalRow(
          label: '= $netLabel',
          paisa: breakdown.netPosition,
        ),
      ],
    );
  }
}

class _SafeToSpendCard extends StatelessWidget {
  const _SafeToSpendCard({
    required this.breakdown,
    required this.l10n,
    required this.isFocused,
  });

  final DashboardBreakdown breakdown;
  final AppLocalizations? l10n;
  final bool isFocused;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cashLabel = l10n?.dashboardCashAndBank ?? 'Cash & Bank';
    final cardOwedLabel = l10n?.dashboardCardOwed ?? 'Credit Card Owed';
    final safeLabel = l10n?.dashboardSafeToSpend ?? 'Safe to Spend';

    return _SectionCard(
      title: l10n?.breakdownSafeToSpendTitle ?? '$safeLabel (30 days)',
      icon: Icons.shield_outlined,
      accentColor: AppColors.teal,
      isFocused: isFocused,
      children: [
        _BreakdownRow(
          label: '+ $cashLabel',
          paisa: breakdown.cashAndBank,
          isAddition: true,
        ),
        if (breakdown.cardPositiveCredit > 0)
          _BreakdownRow(
            label:
                '+ ${l10n?.breakdownCardOverpayment ?? 'Card Overpayment Credit'}',
            paisa: breakdown.cardPositiveCredit,
            isAddition: true,
          ),
        _BreakdownRow(
          label: '− $cardOwedLabel',
          paisa: -breakdown.cardOwed,
          isAddition: false,
        ),
        _BreakdownRow(
          label: '− ${l10n?.breakdownEmisDue30d ?? 'EMIs Due (overdue + 30d)'}',
          paisa: -breakdown.emiDue30d,
          isAddition: false,
        ),
        for (final item in breakdown.emiDueItems) _SubLineRow(item: item),
        _BreakdownRow(
          label:
              '− ${l10n?.breakdownRecurringBills30d ?? 'Recurring Bills (overdue + 30d)'}',
          paisa: -breakdown.recurringBillsDue30d,
          isAddition: false,
        ),
        for (final item in breakdown.recurringDueItems) _SubLineRow(item: item),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Divider(height: 1),
        ),
        _TotalRow(
          label: '= $safeLabel',
          paisa: breakdown.safeToSpend,
        ),
        const SizedBox(height: 8),
        Text(
          l10n?.breakdownSavingsExcludedNote ??
              'Earmarked savings goals are excluded from Safe to Spend.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.isFocused,
    required this.children,
  });

  final String title;
  final IconData icon;
  final Color accentColor;
  final bool isFocused;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final borderColor = isFocused
        ? scheme.primary.withValues(alpha: 0.45)
        : scheme.outlineVariant.withValues(alpha: 0.6);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: borderColor,
          width: isFocused ? 1.4 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: accentColor),
                const SizedBox(width: 8),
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
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.paisa,
    required this.isAddition,
    this.note,
  });

  final String label;
  final int paisa;
  final bool isAddition;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final Color amountColor;
    if (paisa == 0) {
      amountColor = scheme.onSurfaceVariant;
    } else if (isAddition) {
      amountColor = paisa < 0 ? scheme.error : AppColors.green;
    } else {
      amountColor = AppColors.red;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium,
                ),
                if (note != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    note!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          MoneyText(
            paisa: paisa,
            respectPrivacy: true,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: amountColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _SubLineRow extends StatelessWidget {
  const _SubLineRow({required this.item});

  final BreakdownLineItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = item.subtitle;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 0, 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: item.label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                children: [
                  if (subtitle != null)
                    TextSpan(
                      text: ' ($subtitle)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          MoneyText(
            paisa: -item.amount,
            respectPrivacy: true,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.paisa,
  });

  final String label;
  final int paisa;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),
        MoneyText(
          paisa: paisa,
          respectPrivacy: true,
          colorizeBySign: true,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
