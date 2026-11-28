import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../domain/calculators/savings_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/money_text.dart';
import '../../widgets/state_views.dart';
import '../quick_add/quick_add_sheet.dart';
import 'savings_form_sheet.dart';

/// Savings goals with progress, monthly requirement, projected completion and
/// Deposit / Withdraw actions.
class SavingsScreen extends StatelessWidget {
  const SavingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Savings Goals')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => const SavingsFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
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
    final goals = ref.watch(savingsViewsProvider);
    return goals.when(
      data: (items) => items.isEmpty
          ? const EmptyStateView(
              icon: Icons.savings_outlined,
              title: 'No goals',
              message: 'Add a savings goal to start tracking.',
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [for (final g in items) _GoalCard(goal: g)],
            ),
      loading: () => ListView(
        children: const [SkeletonCard(), SkeletonCard()],
      ),
      error: (e, _) => ErrorStateView(message: 'Error: $e'),
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal});
  final SavingsGoalView goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
    final accountFrom =
        (accounts != null && accounts.isNotEmpty) ? accounts.first.name : 'Cash';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => SavingsFormSheet(editing: goal),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(goal.name,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),),
                  ),
                  Text('${(progress * 100).round()}%',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.teal,
                        fontWeight: FontWeight.w700,
                      ),),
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
                  MoneyText(
                    paisa: saved,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text('of',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),),
                  MoneyText(
                    paisa: goal.target,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                remaining == 0
                    ? 'Goal reached 🎉'
                    : '৳${(perMonth / 100).ceil()}/mo needed'
                        '${projected != null ? '  •  ETA ${projected.year}-${projected.month.toString().padLeft(2, '0')}' : ''}',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => showQuickAdd(
                      context,
                      prefill: QuickAddPrefill(
                        type: 'savingsWithdrawal',
                        linkedTo: goal.name,
                        accountFrom: accountFrom,
                      ),
                    ),
                    icon: const Icon(Icons.south_west_rounded, size: 18),
                    label: const Text('Withdraw'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => showQuickAdd(
                      context,
                      prefill: QuickAddPrefill(
                        type: 'savingsDeposit',
                        linkedTo: goal.name,
                        accountFrom: accountFrom,
                      ),
                    ),
                    icon: const Icon(Icons.north_east_rounded, size: 18),
                    label: const Text('Deposit'),
                  ),
                ],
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