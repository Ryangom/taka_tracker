import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../providers.dart';
import '../../widgets/money_text.dart';
import '../../widgets/month_selector_bar.dart';
import '../../widgets/state_views.dart';
import '../../widgets/status_badge.dart';
import 'budget_form_sheet.dart';

/// Monthly budget vs actual with a 12-month selector and per-category bars.
class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Budget')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => const BudgetFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: const BudgetTabBody(),
    );
  }
}

/// Reusable Budget body hosted inside both [BudgetScreen] and PlanScreen.
class BudgetTabBody extends ConsumerWidget {
  const BudgetTabBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final watch = ref.watch(budgetWatchProvider);
    return Column(
      children: [
        MonthSelectorBar(
          month: month,
          onChanged: (m) => ref.read(selectedMonthProvider.notifier).set(m),
        ),
        Expanded(
          child: watch.when(
            data: (items) {
              if (items.isEmpty) {
                return EmptyStateView(
                  icon: Icons.pie_chart_outline,
                  title: 'No budget lines',
                  message: 'Add a category budget to start tracking.',
                  action: FilledButton.icon(
                    onPressed: () async {
                      await ref
                          .read(databaseProvider)
                          .budgetDao
                          .seedDefaultBudgets();
                      unawaited(
                        ref.read(syncControllerProvider.notifier).syncNow(),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content:
                                Text('Loaded standard BDT budget categories'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Load Standard BDT Categories'),
                  ),
                );
              }
              final totalBudget =
                  items.fold<int>(0, (s, i) => s + i.line.monthlyBudget);
              final totalSpent = items.fold<int>(0, (s, i) => s + i.spent);
              return ListView(
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  _Summary(
                    totalBudget: totalBudget,
                    totalSpent: totalSpent,
                  ),
                  for (final it in items) _BudgetRow(item: it),
                ],
              );
            },
            loading: () => ListView(
              children: const [SkeletonCard(), SkeletonCard()],
            ),
            error: (e, _) => ErrorStateView(message: 'Error: $e'),
          ),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.totalBudget, required this.totalSpent});
  final int totalBudget;
  final int totalSpent;

  @override
  Widget build(BuildContext context) {
    final remaining = totalBudget - totalSpent;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _Stat(label: 'Budget', paisa: totalBudget, color: AppColors.teal),
            _Stat(label: 'Spent', paisa: totalSpent, color: AppColors.red),
            _Stat(label: 'Remaining', paisa: remaining, color: AppColors.green),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.paisa, required this.color});
  final String label;
  final int paisa;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        MoneyText(paisa: paisa, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({required this.item});
  final BudgetWatchItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => BudgetFormSheet(editing: item.line),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(item.line.category,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),),
                  ),
                  StatusBadge.budget(item.status),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: item.pctUsed.clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: AppColors.teal.withValues(alpha: 0.15),
                  color: item.pctUsed > 1.0
                      ? AppColors.red
                      : (item.pctUsed >= 0.8
                          ? AppColors.amber
                          : AppColors.teal),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  MoneyText(
                    paisa: item.spent,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text('of',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),),
                  MoneyText(
                    paisa: item.line.monthlyBudget,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}