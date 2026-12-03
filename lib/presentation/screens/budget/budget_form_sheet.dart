import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/form_help.dart';

/// Add / edit a budget line (category + monthly limit).
class BudgetFormSheet extends ConsumerStatefulWidget {
  const BudgetFormSheet({super.key, this.editing});

  final BudgetLineView? editing;

  @override
  ConsumerState<BudgetFormSheet> createState() => _BudgetFormSheetState();
}

class _BudgetFormSheetState extends ConsumerState<BudgetFormSheet> {
  String? _category;
  late final TextEditingController _budget;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _category = widget.editing?.category;
    _budget = TextEditingController(
      text: widget.editing == null
          ? ''
          : MoneyFormat.decimal(widget.editing!.monthlyBudget),
    );
  }

  @override
  void dispose() {
    _budget.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final category = _category;
    if (category == null) {
      _toast('Pick a category.');
      return;
    }
    final budget = AmountParser.tryParsePaisa(_budget.text);
    if (budget == null) {
      _toast('Enter a valid budget amount.');
      return;
    }
    setState(() => _saving = true);
    try {
      final dao = ref.read(databaseProvider).budgetDao;
      if (await dao.existsByCategory(category, excludeId: widget.editing?.id)) {
        if (mounted) _toast('A budget for "$category" already exists.');
        return;
      }
      await dao.upsert(
        id: widget.editing?.id,
        category: category,
        monthlyBudget: budget,
      );
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final categories = ref.watch(categoryViewsProvider).asData?.value ??
        const <CategoryView>[];
    final expenseCats =
        categories.where((c) => c.kind != CategoryKind.income).toList();
    final safeCategory =
        expenseCats.any((c) => c.name == _category) ? _category : null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormSheetHeader(
              title: widget.editing == null
                  ? 'Add Budget Line'
                  : 'Edit Budget Line',
              subtitle: l10n?.budgetFormSubtitle ??
                  'Set a monthly spending cap per expense category; it resets '
                      'on the 1st of every month.',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey(safeCategory),
              initialValue: safeCategory,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Category',
                prefixIcon: const Icon(Icons.category_outlined),
                helperText: l10n?.budgetFormCategoryHelper ??
                    'One budget cap per expense category, across all accounts.',
              ),
              items: expenseCats
                  .map(
                    (c) => DropdownMenuItem(
                      value: c.name,
                      child: Text(c.name),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _category = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _budget,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.pie_chart_outline_rounded),
                prefixText: '৳ ',
                labelText: 'Monthly budget',
                hintText: l10n?.budgetFormAmountHint ?? 'e.g. 15000',
                helperText: l10n?.budgetFormAmountHelper ??
                    'Drives monthly progress bars and OK / Watch / Over status '
                        'alerts.',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Save'),
            ),
            if (widget.editing != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () async {
                  await ref
                      .read(databaseProvider)
                      .budgetDao
                      .softDelete(widget.editing!.id);
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: theme.colorScheme.error,
                  size: 18,
                ),
                label: Text(
                  'Delete',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
