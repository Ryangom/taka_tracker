import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/account_picker_field.dart';

/// Add / edit a recurring bill or salary rule.
class RecurringFormSheet extends ConsumerStatefulWidget {
  const RecurringFormSheet({super.key, this.editing});

  final RecurringRuleView? editing;

  @override
  ConsumerState<RecurringFormSheet> createState() =>
      _RecurringFormSheetState();
}

class _RecurringFormSheetState extends ConsumerState<RecurringFormSheet> {
  late final TextEditingController _title;
  late final TextEditingController _amount;
  late final TextEditingController _day;
  late TransactionType _type;
  String? _category;
  String? _accountFrom;
  late RecurringFrequency _frequency;
  late DateTime _nextDue;
  bool _autoLog = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _title = TextEditingController(text: e?.title ?? '');
    _amount = TextEditingController(
      text: e == null ? '' : MoneyFormat.decimal(e.amount),
    );
    _day = TextEditingController(text: e?.dayOfMonth?.toString() ?? '');
    _type = e?.type ?? TransactionType.expense;
    _category = e?.category;
    _accountFrom = e?.accountFrom;
    _frequency = e?.frequency ?? RecurringFrequency.monthly;
    _nextDue = e?.nextDueDate ?? DateTime.now().toUtc();
    _autoLog = e?.autoLog ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _day.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      _toast('Enter a title.');
      return;
    }
    final amount = AmountParser.tryParsePaisa(_amount.text);
    if (amount == null) {
      _toast('Enter a valid amount.');
      return;
    }
    final accounts = ref.read(accountViewsProvider).asData?.value ??
        const <AccountView>[];
    final categories = ref.read(categoryViewsProvider).asData?.value ??
        const <CategoryView>[];

    final defaultAcc =
        const AccountCalculator().defaultAccountFor(_type, accounts)?.name;
    final accountFrom = _accountFrom ?? defaultAcc;
    if (accountFrom == null || accountFrom.isEmpty) {
      _toast('Select an account.');
      return;
    }
    if (!accounts.any((a) => a.name == accountFrom)) {
      _toast('Selected account is no longer available. Pick another.');
      return;
    }

    final visibleCategories = categories
        .where((c) => c.kind.accepts(_type) || c.kind == CategoryKind.both)
        .toList();
    final safeCategory =
        visibleCategories.any((c) => c.name == _category) ? _category : null;
    final category = safeCategory ??
        (visibleCategories.isNotEmpty
            ? visibleCategories.first.name
            : (_type == TransactionType.income ? 'Salary' : 'Other'));
    final day = int.tryParse(_day.text.trim());

    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).recurringDao.upsert(
            id: widget.editing?.id,
            title: title,
            type: _type.name,
            category: category,
            accountFrom: accountFrom,
            amount: amount,
            frequency: _frequency.name,
            dayOfMonth: day,
            nextDueDate: _nextDue,
            autoLog: _autoLog,
          );
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextDue.toLocal(),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _nextDue = DateTime.utc(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = ref.watch(categoryViewsProvider).asData?.value ??
        const <CategoryView>[];
    final accounts = ref.watch(accountViewsProvider).asData?.value ??
        const <AccountView>[];
    // Only categories applicable to the selected rule type (income vs expense).
    final visibleCategories = categories
        .where((c) => c.kind.accepts(_type) || c.kind == CategoryKind.both)
        .toList();
    final safeCategory =
        visibleCategories.any((c) => c.name == _category) ? _category : null;
    final defaultAccount = const AccountCalculator().defaultAccountFor(
      _type,
      accounts,
    );
    final displayedAccount = _accountFrom ?? defaultAccount?.name;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.editing == null ? 'Add Recurring' : 'Edit Recurring',
                style: theme.textTheme.titleLarge,),
            const SizedBox(height: 12),
            SegmentedButton<TransactionType>(
              segments: const [
                ButtonSegment(value: TransactionType.expense, label: Text('Expense')),
                ButtonSegment(value: TransactionType.income, label: Text('Income')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() {
                _type = s.first;
                // Reset category when it no longer applies to the new type.
                if (_category != null &&
                    !categories
                        .where(
                          (c) =>
                              c.kind.accepts(_type) ||
                              c.kind == CategoryKind.both,
                        )
                        .any((c) => c.name == _category)) {
                  _category = null;
                }
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'Title',
                prefixIcon: Icon(Icons.title_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.payments_outlined),
                prefixText: '৳ ',
                labelText: 'Amount',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('recurringCategory:$safeCategory'),
              initialValue: safeCategory,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Category',
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: visibleCategories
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
            AccountPickerField(
              key: ValueKey('recurringAccount:$displayedAccount'),
              accounts: accounts,
              selectedName: displayedAccount,
              onChanged: (v) => setState(() => _accountFrom = v),
              label: 'Account',
              showArchivedWarning: true,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<RecurringFrequency>(
              initialValue: _frequency,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Frequency',
                prefixIcon: Icon(Icons.repeat_rounded),
              ),
              items: RecurringFrequency.values
                  .map(
                    (f) => DropdownMenuItem(
                      value: f,
                      child: Text(f.label),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _frequency = v ?? _frequency),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _day,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Day of month (opt)',
                      prefixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.event_rounded, size: 18),
                    label: Text(
                      '${_nextDue.toLocal().month}/${_nextDue.toLocal().day}',
                    ),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              value: _autoLog,
              onChanged: (v) => setState(() => _autoLog = v),
              title: const Text('Auto-log when due'),
            ),
            const SizedBox(height: 8),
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
                      .recurringDao
                      .softDelete(widget.editing!.id);
                  unawaited(
                    ref.read(syncControllerProvider.notifier).syncNow(),
                  );
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: Icon(Icons.delete_outline_rounded,
                    color: theme.colorScheme.error, size: 18,),
                label: Text('Delete',
                    style: TextStyle(color: theme.colorScheme.error),),
              ),
            ],
          ],
        ),
      ),
    );
  }
}