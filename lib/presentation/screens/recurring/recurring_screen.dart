import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../domain/calculators/recurring_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/money_text.dart';
import '../../widgets/state_views.dart';
import 'recurring_form_sheet.dart';

/// Recurring bills & salary: due now vs upcoming, with Log / Skip / edit.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringViewsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => const RecurringFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: rules.when(
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.autorenew_rounded,
              title: 'No recurring rules',
              message: 'Add a bill or salary to automate tracking.',
            );
          }
          final today = DateTime.now().toUtc();
          const calc = RecurringCalculator();
          final due = calc.dueRules(items, today);
          final dueIds = due.map((r) => r.id).toSet();
          final upcoming = items.where((r) => !dueIds.contains(r.id)).toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              if (due.isNotEmpty) ...[
                const SectionHeader(title: 'Due now'),
                for (final r in due) _RuleRow(rule: r, due: true),
              ],
              if (upcoming.isNotEmpty) ...[
                const SectionHeader(title: 'Upcoming'),
                for (final r in upcoming) _RuleRow(rule: r, due: false),
              ],
            ],
          );
        },
        loading: () => ListView(
          children: const [SkeletonCard(), SkeletonCard()],
        ),
        error: (e, _) => ErrorStateView(message: 'Error: $e'),
      ),
    );
  }
}

class _RuleRow extends ConsumerWidget {
  const _RuleRow({required this.rule, required this.due});
  final RecurringRuleView rule;
  final bool due;

  Future<void> _log(BuildContext context, WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    await db.transactionsDao.upsert(
      date: DateTime.now().toUtc(),
      type: rule.type.name,
      category: rule.category,
      accountFrom: rule.accountFrom,
      amount: rule.amount,
      description: rule.title,
    );
    await db.recurringDao.markPosted(rule.id);
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Logged & next date advanced')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = rule.isIncome ? AppColors.green : AppColors.red;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => RecurringFormSheet(editing: rule),
        ),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.14),
            child: Icon(
              rule.isIncome ? Icons.south_west_rounded : Icons.north_east_rounded,
              color: color,
            ),
          ),
          title: Text(rule.title),
          subtitle: Text(
            '${rule.category} • ${rule.frequency.label} • ${rule.accountFrom}',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MoneyText(
                paisa: rule.amount,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              if (due)
                FilledButton(
                  onPressed: () => _log(context, ref),
                  child: const Text('Log'),
                )
              else
                TextButton(
                  onPressed: () async {
                    await ref.read(databaseProvider).recurringDao
                        .markPosted(rule.id);
                  },
                  child: const Text('Skip'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}