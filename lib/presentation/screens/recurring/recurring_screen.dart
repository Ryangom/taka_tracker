import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../domain/calculators/recurring_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import 'recurring_form_sheet.dart';

/// Recurring bills & salary: due now vs upcoming, with Log / Skip / edit.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final rules = ref.watch(recurringViewsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => const RecurringFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n?.actionAdd ?? 'Add'),
      ),
      body: ResponsiveCenter(
        maxWidth: 960,
        child: rules.when(
          data: (items) {
            if (items.isEmpty) {
              return EmptyStateView(
                icon: Icons.autorenew_rounded,
                title: l10n?.recurringEmptyTitle ?? 'No recurring rules',
                message: l10n?.recurringEmptyMessage ??
                    'Add a bill or salary to automate tracking.',
              );
            }
            final today = DateTime.now().toUtc();
            const calc = RecurringCalculator();
            final due = calc.dueRules(items, today);
            final dueIds = due.map((r) => r.id).toSet();
            final upcoming =
                items.where((r) => !dueIds.contains(r.id)).toList();
            return ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                if (due.isNotEmpty) ...[
                  SectionHeader(title: l10n?.recurringDueNow ?? 'Due now'),
                  ResponsiveGrid(
                    phoneColumns: 1,
                    tabletColumns: 2,
                    desktopColumns: 2,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final r in due) _RuleRow(rule: r, due: true),
                    ],
                  ),
                ],
                if (upcoming.isNotEmpty) ...[
                  SectionHeader(title: l10n?.recurringUpcoming ?? 'Upcoming'),
                  ResponsiveGrid(
                    phoneColumns: 1,
                    tabletColumns: 2,
                    desktopColumns: 2,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final r in upcoming) _RuleRow(rule: r, due: false),
                    ],
                  ),
                ],
              ],
            );
          },
          loading: () => ListView(
            children: const [SkeletonCard(), SkeletonCard()],
          ),
          error: (e, _) => ErrorStateView(message: 'Error: $e'),
        ),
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
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final color = rule.isIncome ? AppColors.green : AppColors.red;
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => RecurringFormSheet(editing: rule),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TintedIconBadge(
                    icon: rule.isIncome
                        ? Icons.south_west_rounded
                        : Icons.north_east_rounded,
                    color: color,
                    size: 38,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rule.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${rule.category} • ${rule.frequency.label} • ${rule.accountFrom}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      MoneyText(
                        paisa: rule.amount,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (due)
                      FilledButton(
                        onPressed: () => _log(context, ref),
                        child: Text(l10n?.actionLog ?? 'Log'),
                      )
                    else
                      TextButton(
                        onPressed: () async {
                          await ref
                              .read(databaseProvider)
                              .recurringDao
                              .markPosted(rule.id);
                        },
                        child: Text(l10n?.actionSkip ?? 'Skip'),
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
}