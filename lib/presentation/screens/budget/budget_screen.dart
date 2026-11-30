import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/money_text.dart';
import '../../widgets/month_selector_bar.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import '../../widgets/status_badge.dart';
import 'budget_form_sheet.dart';

/// Monthly budget vs actual with a 12-month selector and per-category bars.
class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      appBar: AppBar(title: Text(l10n?.tabBudget ?? 'Budget')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => const BudgetFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n?.actionAdd ?? 'Add'),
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
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final month = ref.watch(selectedMonthProvider);
    final watch = ref.watch(budgetWatchProvider);
    final categories = ref.watch(categoryViewsProvider).asData?.value ??
        const <CategoryView>[];
    final catByName = {for (final c in categories) c.name: c};
    return ResponsiveCenter(
      maxWidth: 960,
      child: Column(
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
                    title: l10n?.budgetEmptyTitle ?? 'No budget lines',
                    message: l10n?.budgetEmptyMessage ??
                        'Add a category budget to start tracking.',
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
                            SnackBar(
                              content: Text(
                                l10n?.budgetLoadedStandard ??
                                    'Loaded standard BDT budget categories',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(
                        l10n?.budgetLoadStandard ??
                            'Load Standard BDT Categories',
                      ),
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
                    const SizedBox(height: 6),
                    ResponsiveGrid(
                      phoneColumns: 1,
                      tabletColumns: 2,
                      desktopColumns: 2,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        for (final it in items)
                          _BudgetRow(
                            item: it,
                            month: month,
                            category: catByName[it.line.category],
                          ),
                      ],
                    ),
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
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.totalBudget, required this.totalSpent});
  final int totalBudget;
  final int totalSpent;

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final remaining = totalBudget - totalSpent;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: _Stat(
                label: l10n?.tabBudget ?? 'Budget',
                paisa: totalBudget,
                color: AppColors.teal,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Stat(
                label: l10n?.budgetSpent ?? 'Spent',
                paisa: totalSpent,
                color: AppColors.red,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Stat(
                label: l10n?.budgetRemaining ?? 'Remaining',
                paisa: remaining,
                color: AppColors.green,
              ),
            ),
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
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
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

class _BudgetRow extends ConsumerWidget {
  const _BudgetRow({
    required this.item,
    required this.month,
    this.category,
  });

  final BudgetWatchItem item;
  final DateTime month;
  final CategoryView? category;

  void _openEdit(BuildContext context) {
    unawaited(
      showAppBottomSheet<void>(
        context: context,
        builder: (_) => BudgetFormSheet(editing: item.line),
      ),
    );
  }

  void _drillDown(BuildContext context, WidgetRef ref) {
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      _openEdit(context);
      return;
    }
    ref.read(transactionFilterProvider.notifier).set(
          TransactionFilter(
            month: DateTime(month.year, month.month, 1),
            types: const {TransactionType.expense},
            category: item.line.category,
          ),
        );
    router.go('/transactions');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final iconKey =
        category?.iconKey ?? CategoryIconCatalog.keyForName(item.line.category);
    final colorValue = category?.colorValue ??
        CategoryIconCatalog.colorForName(item.line.category).toARGB32();
    final remaining = item.line.monthlyBudget - item.spent;
    final isOver = remaining < 0;

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _drillDown(context, ref),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CategoryBadge(
                    iconKey: iconKey,
                    colorValue: colorValue,
                    size: 36,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.line.category,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 6),
                  StatusBadge.budget(item.status),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    tooltip: l10n?.budgetEditTooltip ?? 'Edit budget',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => _openEdit(context),
                  ),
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
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: MoneyText(
                        paisa: item.spent,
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
                        paisa: item.line.monthlyBudget,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isOver
                              ? (l10n?.budgetOverBy ?? 'Over by ')
                              : (l10n?.budgetLeft ?? 'Left: '),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isOver
                                ? AppColors.red
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: MoneyText(
                              paisa: remaining.abs(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isOver ? AppColors.red : AppColors.green,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n?.budgetTransactions ?? 'Transactions',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                    ],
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