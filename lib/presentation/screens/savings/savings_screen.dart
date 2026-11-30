import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/savings_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import '../quick_add/quick_add_sheet.dart';
import 'savings_form_sheet.dart';

/// Savings goals with progress, monthly requirement, projected completion and
/// Deposit / Withdraw actions.
class SavingsScreen extends StatelessWidget {
  const SavingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      appBar: AppBar(title: Text(l10n?.savingsTitle ?? 'Savings Goals')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => const SavingsFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n?.actionAdd ?? 'Add'),
      ),
      body: const SavingsTabBody(),
    );
  }
}

/// Reusable Savings Goals body hosted inside both [SavingsScreen] and PlanScreen.
class SavingsTabBody extends ConsumerWidget {
  const SavingsTabBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final goals = ref.watch(savingsViewsProvider);
    return ResponsiveCenter(
      maxWidth: 960,
      child: goals.when(
        data: (items) => items.isEmpty
            ? EmptyStateView(
                icon: Icons.savings_outlined,
                title: l10n?.savingsEmptyTitle ?? 'No goals',
                message: l10n?.savingsEmptyMessage ??
                    'Add a savings goal to start tracking.',
              )
            : ListView(
                children: [
                  ResponsiveGrid(
                    phoneColumns: 1,
                    tabletColumns: 2,
                    desktopColumns: 2,
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                    children: [for (final g in items) _GoalCard(goal: g)],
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

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal});
  final SavingsGoalView goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final txns = ref.watch(txnViewsProvider).asData?.value ?? const <TxnView>[];
    const calc = SavingsCalculator();
    final saved = calc.saved(goal, txns);
    final progress = calc.progress(goal, saved);
    final remaining = calc.remaining(goal, saved);
    final today = DateTime.now().toUtc();
    final perMonth = calc.neededPerMonth(goal, saved, today);
    final projected = _projected(today, remaining, perMonth);

    final accounts = ref.watch(accountViewsProvider).asData?.value;
    String? defaultFor(TransactionType t) {
      if (accounts == null) return null;
      return const AccountCalculator().defaultAccountFor(t, accounts)?.name;
    }

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => SavingsFormSheet(editing: goal),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const TintedIconBadge(
                    icon: Icons.savings_rounded,
                    color: AppColors.teal,
                    size: 38,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      goal.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${(progress * 100).round()}%',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: AppColors.teal.withValues(alpha: 0.15),
                  color: AppColors.teal,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: MoneyText(
                        paisa: saved,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      l10n?.labelOf ?? 'of',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: MoneyText(
                        paisa: goal.target,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                remaining == 0
                    ? (l10n?.savingsGoalReached ?? 'Goal reached 🎉')
                    : '৳${(perMonth / 100).ceil()}/mo needed'
                        '${projected != null ? '  •  ETA ${projected.year}-${projected.month.toString().padLeft(2, '0')}' : ''}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => showQuickAdd(
                        context,
                        prefill: QuickAddPrefill(
                          type: 'savingsWithdrawal',
                          linkedTo: goal.name,
                          accountFrom: defaultFor(
                            TransactionType.savingsWithdrawal,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.south_west_rounded, size: 18),
                      label: Text(l10n?.actionWithdraw ?? 'Withdraw'),
                    ),
                    FilledButton.icon(
                      onPressed: () => showQuickAdd(
                        context,
                        prefill: QuickAddPrefill(
                          type: 'savingsDeposit',
                          linkedTo: goal.name,
                          accountFrom: defaultFor(
                            TransactionType.savingsDeposit,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.north_east_rounded, size: 18),
                      label: Text(l10n?.actionDeposit ?? 'Deposit'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  DateTime? _projected(DateTime today, int remaining, int perMonth) {
    if (remaining <= 0 || perMonth <= 0) return null;
    final months = (remaining / perMonth).ceil();
    return DateTime(today.year, today.month + months, today.day);
  }
}