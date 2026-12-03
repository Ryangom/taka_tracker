import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/account_picker_field.dart';
import '../../widgets/form_help.dart';

/// Add / edit a recurring bill or salary rule.
class RecurringFormSheet extends ConsumerStatefulWidget {
  const RecurringFormSheet({super.key, this.editing});

  final RecurringRuleView? editing;

  @override
  ConsumerState<RecurringFormSheet> createState() => _RecurringFormSheetState();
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
    final accounts =
        ref.read(accountViewsProvider).asData?.value ?? const <AccountView>[];
    final categories =
        ref.read(categoryViewsProvider).asData?.value ?? const <CategoryView>[];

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
    final day = _frequency == RecurringFrequency.weekly
        ? null
        : int.tryParse(_day.text.trim());
    if (day != null && (day < 1 || day > 31)) {
      _toast('Day of month must be 1–31.');
      return;
    }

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
      setState(
        () => _nextDue = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = ref.watch(categoryViewsProvider).asData?.value ??
        const <CategoryView>[];
    final accounts =
        ref.watch(accountViewsProvider).asData?.value ?? const <AccountView>[];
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
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final numberGrouping = ref.watch(numberGroupingProvider);
    final banglaDigits = ref.watch(banglaDigitsProvider);
    final parsedAmount = AmountParser.tryParsePaisa(_amount.text) ?? 0;
    final nextDueLabel = DateFormat('d MMM yyyy').format(_nextDue.toLocal());
    final isExpense = _type == TransactionType.expense;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormSheetHeader(
              title: widget.editing == null
                  ? (l10n?.recurringFormAddTitle ?? 'Add Recurring')
                  : (l10n?.recurringFormEditTitle ?? 'Edit Recurring'),
              subtitle: l10n?.recurringFormSubtitle ??
                  'Automate recurring bills and salary so they are logged '
                      'with one tap — or automatically when due.',
            ),
            const SizedBox(height: 12),
            FormFieldCaption(
              label: l10n?.recurringFormTypeLabel ?? 'Rule type',
              helper: isExpense
                  ? (l10n?.recurringFormTypeExpenseHelper ??
                      'Expense rules due within 30 days reduce Safe-to-Spend.')
                  : (l10n?.recurringFormTypeIncomeHelper ??
                      'Income rules track expected salary and other inflows.'),
              child: SegmentedButton<TransactionType>(
                segments: [
                  ButtonSegment(
                    value: TransactionType.expense,
                    label: Text(l10n?.typeExpense ?? 'Expense'),
                  ),
                  ButtonSegment(
                    value: TransactionType.income,
                    label: Text(l10n?.typeIncome ?? 'Income'),
                  ),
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
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              decoration: InputDecoration(
                labelText: 'Title',
                prefixIcon: const Icon(Icons.title_rounded),
                hintText: l10n?.recurringFormTitleHint ??
                    'e.g. House Rent, Internet Bill, Salary',
                helperText: l10n?.recurringFormTitleHelper ??
                    'Used as the transaction description when logged.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.payments_outlined),
                prefixText: '৳ ',
                labelText: 'Amount',
                hintText: l10n?.recurringFormAmountHint ?? 'e.g. 15000',
                helperText: l10n?.recurringFormAmountHelper ??
                    'Default amount logged each cycle.',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('recurringCategory:$safeCategory'),
              initialValue: safeCategory,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Category',
                prefixIcon: const Icon(Icons.category_outlined),
                helperText: l10n?.recurringFormCategoryHelper ??
                    'Auto-filtered by Expense/Income and applied when logged.',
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
              label: isExpense
                  ? (l10n?.recurringFormFromAccount ?? 'From account')
                  : (l10n?.recurringFormToAccount ?? 'To account'),
              showArchivedWarning: true,
              helperText: isExpense
                  ? (l10n?.recurringFormAccountExpenseHelper ??
                      'This account is debited each time the rule is logged.')
                  : (l10n?.recurringFormAccountIncomeHelper ??
                      'This account is credited each time the rule is logged.'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<RecurringFrequency>(
              initialValue: _frequency,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Frequency',
                prefixIcon: const Icon(Icons.repeat_rounded),
                helperText: l10n?.recurringFormFrequencyHelper ??
                    'Weekly = +7 days, Monthly = +1 month, Yearly = +1 year.',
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
            if (_frequency != RecurringFrequency.weekly) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _day,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Day of month (opt)',
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  hintText: l10n?.recurringFormDayOfMonthHint ?? '1–31',
                  helperText: l10n?.recurringFormDayOfMonthHelper ??
                      'Optional anchor day; keeps monthly and yearly rules '
                          'from drifting.',
                  suffixIcon: FieldInfoButton(
                    title: l10n?.recurringFormDayInfoTitle ??
                        'Day of Month (Anchoring)',
                    body: l10n?.recurringFormDayInfoBody ??
                        'This day keeps the rule on the same date each cycle. '
                            'Short months are clamped, then the original day is '
                            'restored on the next month.',
                    example: l10n?.recurringFormDayInfoExample ??
                        'Day 31 → 31 Jan, 28 Feb, 31 Mar — no permanent drift.',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            FormFieldCaption(
              label: l10n?.recurringFormNextDueLabel ?? 'Next due date',
              helper: l10n?.recurringFormNextDueHelper ??
                  'The next date this rule will be logged; advances '
                      'automatically after each log.',
              child: OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text('Next due: $nextDueLabel'),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _autoLog,
              onChanged: (v) => setState(() => _autoLog = v),
              title: Text(l10n?.recurringFormAutoLog ?? 'Auto-log when due'),
              subtitle: Text(
                _autoLog
                    ? (l10n?.recurringFormAutoLogOnSubtitle ??
                        'Automatically logs the transaction when you open the '
                            'app on/after the due date.')
                    : (l10n?.recurringFormAutoLogOffSubtitle ??
                        'Shows a 1-tap Log button in Action Required instead.'),
              ),
            ),
            const SizedBox(height: 8),
            FormImpactBanner(
              icon: isExpense
                  ? Icons.north_east_rounded
                  : Icons.south_west_rounded,
              text: _impactText(
                l10n,
                amountPaisa: parsedAmount,
                account: displayedAccount,
                dateLabel: nextDueLabel,
                grouping: numberGrouping,
                banglaDigits: banglaDigits,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(l10n?.quickAddSave ?? 'Save'),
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
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: theme.colorScheme.error,
                  size: 18,
                ),
                label: Text(
                  l10n?.actionDelete ?? 'Delete',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _impactText(
    AppLocalizations? l10n, {
    required int amountPaisa,
    required String? account,
    required String dateLabel,
    required String grouping,
    required bool banglaDigits,
  }) {
    if (amountPaisa <= 0 || account == null || account.isEmpty) {
      return l10n?.recurringFormImpactEnterDetails ??
          'Enter an amount and pick an account to preview this schedule.';
    }
    final amount = MoneyFormat.takaWhole(
      amountPaisa,
      grouping: grouping,
      banglaDigits: banglaDigits,
    );
    final template = _type == TransactionType.expense
        ? (l10n?.recurringFormImpactExpense ??
            '<amount> leaves <account> on <date>, then repeats <frequency>.')
        : (l10n?.recurringFormImpactIncome ??
            '<amount> arrives in <account> on <date>, then repeats '
                '<frequency>.');
    return template
        .replaceAll('<amount>', amount)
        .replaceAll('<account>', account)
        .replaceAll('<date>', dateLabel)
        .replaceAll('<frequency>', _frequency.label);
  }
}
