import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/calculators/txn_validator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/account_picker_field.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/form_help.dart';

/// Pre-fill payload for the Quick Add sheet.
class QuickAddPrefill {
  const QuickAddPrefill({
    this.type,
    this.amountPaisa,
    this.accountFrom,
    this.accountTo,
    this.linkedTo,
    this.category,
    this.date,
  });

  final String? type;
  final int? amountPaisa;
  final String? accountFrom;
  final String? accountTo;
  final String? linkedTo;
  final String? category;
  final DateTime? date;
}

/// Full create/edit transaction sheet. Persists to local Drift SQLite and
/// triggers background Supabase sync. Supports all six transaction types with
/// type-specific fields, live [TxnValidator] feedback and quick amount chips.
class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.initial, this.editing});

  final QuickAddPrefill? initial;
  final TxnView? editing;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  late TransactionType _type;
  late final TextEditingController _amount;
  late final TextEditingController _description;
  late final TextEditingController _notes;

  String? _accountFrom;
  String? _accountTo;
  String? _category;
  String? _linkedTo;
  late DateTime _date;
  bool _saving = false;
  bool _notesExpanded = false;
  bool _withdrawal = false;
  bool _userPickedAccount = false;
  int? _autoFilledLoanEmi;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    _userPickedAccount = editing != null;
    final resolved = editing?.type ??
        TransactionType.fromName(widget.initial?.type ?? 'expense');
    if (resolved == TransactionType.savingsWithdrawal) {
      _type = TransactionType.savingsDeposit;
      _withdrawal = true;
    } else {
      _type = resolved;
      _withdrawal = false;
    }
    _amount = TextEditingController(
      text: editing == null
          ? (widget.initial?.amountPaisa == null
              ? ''
              : MoneyFormat.decimal(widget.initial!.amountPaisa!))
          : MoneyFormat.decimal(editing.amount),
    );
    _description = TextEditingController(text: editing?.description ?? '');
    _notes = TextEditingController(text: editing?.notes ?? '');
    _notesExpanded = (editing?.notes ?? '').isNotEmpty;
    _accountFrom = editing?.accountFrom ?? widget.initial?.accountFrom;
    _accountTo = editing?.accountTo ?? widget.initial?.accountTo;
    _linkedTo = editing?.linkedTo ?? widget.initial?.linkedTo;
    _category = editing?.category ?? widget.initial?.category;
    _date = editing?.date ?? widget.initial?.date ?? DateTime.now().toUtc();
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  static const List<TransactionType> _types = [
    TransactionType.expense,
    TransactionType.income,
    TransactionType.transfer,
    TransactionType.debtPayment,
    TransactionType.savingsDeposit,
  ];

  static String _typeLabel(TransactionType t, AppLocalizations? l10n) {
    switch (t) {
      case TransactionType.expense:
        return l10n?.typeExpense ?? 'Expense';
      case TransactionType.income:
        return l10n?.typeIncome ?? 'Income';
      case TransactionType.transfer:
        return l10n?.typeTransfer ?? 'Transfer';
      case TransactionType.debtPayment:
        return l10n?.typeEmi ?? 'EMI';
      case TransactionType.savingsDeposit:
      case TransactionType.savingsWithdrawal:
        return l10n?.typeSavings ?? 'Save';
      case TransactionType.balanceAdjustmentIn:
        return 'Adjustment (+)';
      case TransactionType.balanceAdjustmentOut:
        return 'Adjustment (−)';
    }
  }

  void _selectType(TransactionType t) {
    setState(() {
      _type = t;
      _withdrawal = false;
      _category = null;
      _linkedTo = null;
      _accountTo = null;
      if (!_userPickedAccount) {
        _accountFrom = null;
      }
    });
  }

  ({List<String> errors, List<String> warnings}) _validate({
    required List<AccountView> accounts,
    required List<String> loanNames,
    required List<String> goalNames,
    required int amount,
    required String accountFrom,
    required String? accountTo,
    required String? linkedTo,
  }) {
    return const TxnValidator().validateWithAccounts(
      accounts: accounts,
      amountPaisa: amount,
      type: _effectiveType,
      accountFrom: accountFrom,
      accountTo: accountTo,
      linkedTo: linkedTo,
      loanNames: loanNames,
      savingsGoalNames: goalNames,
    );
  }

  /// Safe default source account for the current type — never a credit card.
  String? _defaultAccountName(List<AccountView> accounts) {
    return const AccountCalculator()
        .defaultAccountFor(_effectiveType, accounts)
        ?.name;
  }

  TransactionType get _effectiveType =>
      _withdrawal ? TransactionType.savingsWithdrawal : _type;

  /// Contextual main-account label: where money lands vs where it leaves.
  String _accountFromLabel(AppLocalizations? l10n) {
    switch (_effectiveType) {
      case TransactionType.income:
      case TransactionType.savingsWithdrawal:
        return l10n?.quickAddToAccount ?? 'To account';
      case TransactionType.expense:
      case TransactionType.transfer:
      case TransactionType.debtPayment:
      case TransactionType.savingsDeposit:
      case TransactionType.balanceAdjustmentIn:
      case TransactionType.balanceAdjustmentOut:
        return l10n?.quickAddFromAccount ?? 'From account';
    }
  }

  String _typeHelp(AppLocalizations? l10n) {
    switch (_effectiveType) {
      case TransactionType.income:
        return l10n?.quickAddTypeHelpIncome ??
            'Adds to your account and counts toward monthly income.';
      case TransactionType.transfer:
        return l10n?.quickAddTypeHelpTransfer ??
            'Moves money between your accounts without changing monthly '
                'income or expense.';
      case TransactionType.debtPayment:
        return l10n?.quickAddTypeHelpEmi ??
            'Deducts from your account and counts as 1 paid installment on '
                'the linked loan.';
      case TransactionType.savingsDeposit:
      case TransactionType.savingsWithdrawal:
        return l10n?.quickAddTypeHelpSavings ??
            'Moves money between your account and a savings goal (earmarked '
                'out of Safe-to-Spend).';
      case TransactionType.expense:
      case TransactionType.balanceAdjustmentIn:
      case TransactionType.balanceAdjustmentOut:
        return l10n?.quickAddTypeHelpExpense ??
            'Deducts from your account and counts toward monthly spending & '
                'budgets.';
    }
  }

  String _accountFromHelper(AppLocalizations? l10n) {
    switch (_effectiveType) {
      case TransactionType.income:
      case TransactionType.savingsWithdrawal:
        return l10n?.quickAddToAccountHelper ??
            'Money arrives in this account.';
      case TransactionType.transfer:
        return l10n?.quickAddTransferFromHelper ??
            'The transfer leaves this account.';
      case TransactionType.expense:
      case TransactionType.debtPayment:
      case TransactionType.savingsDeposit:
      case TransactionType.balanceAdjustmentIn:
      case TransactionType.balanceAdjustmentOut:
        return l10n?.quickAddFromAccountHelper ?? 'Money leaves this account.';
    }
  }

  String _impactText(
    AppLocalizations? l10n, {
    required String? account,
    required String? toAccount,
    required String? category,
    required String? loan,
    required String? goal,
    required int amountPaisa,
    required String grouping,
    required bool banglaDigits,
  }) {
    if (account == null || account.isEmpty) {
      return l10n?.quickAddImpactChooseAccount ??
          'Pick an account to preview how this entry changes your balances.';
    }
    if (amountPaisa <= 0) {
      return l10n?.quickAddImpactEnterAmount ??
          'Enter an amount to preview how this entry changes your balances.';
    }
    final amount = amountPaisa % 100 == 0
        ? MoneyFormat.takaWhole(
            amountPaisa,
            grouping: grouping,
            banglaDigits: banglaDigits,
          )
        : MoneyFormat.taka(
            amountPaisa,
            grouping: grouping,
            banglaDigits: banglaDigits,
          );
    switch (_effectiveType) {
      case TransactionType.income:
        return l10n?.quickAddImpactIncome(account, amount) ??
            '$account +$amount • counts toward monthly income';
      case TransactionType.transfer:
        if (toAccount == null || toAccount.isEmpty) {
          return l10n?.quickAddImpactChooseToAccount ??
              'Pick a destination account to preview the transfer.';
        }
        return l10n?.quickAddImpactTransfer(account, amount, toAccount) ??
            '$account -$amount → $toAccount +$amount • neutral to monthly spend';
      case TransactionType.debtPayment:
        if (loan != null && loan.isNotEmpty) {
          return l10n?.quickAddImpactEmi(account, amount, loan) ??
              '$account -$amount • 1 paid installment on $loan';
        }
        return l10n?.quickAddImpactEmiNoLoan(account, amount) ??
            '$account -$amount • counts as 1 paid installment';
      case TransactionType.savingsDeposit:
        if (goal != null && goal.isNotEmpty) {
          return l10n?.quickAddImpactSavingsDeposit(account, amount, goal) ??
              '$account -$amount → $goal • earmarked out of Safe-to-Spend';
        }
        return l10n?.quickAddImpactSavingsDepositNoGoal(account, amount) ??
            '$account -$amount • earmarked out of Safe-to-Spend';
      case TransactionType.savingsWithdrawal:
        if (goal != null && goal.isNotEmpty) {
          return l10n?.quickAddImpactSavingsWithdrawal(
                account,
                amount,
                goal,
              ) ??
              '$account +$amount ← $goal • returns to Safe-to-Spend';
        }
        return l10n?.quickAddImpactSavingsWithdrawalNoGoal(account, amount) ??
            '$account +$amount • returns to Safe-to-Spend';
      case TransactionType.expense:
      case TransactionType.balanceAdjustmentIn:
      case TransactionType.balanceAdjustmentOut:
        if (category != null && category.isNotEmpty) {
          return l10n?.quickAddImpactExpense(account, amount, category) ??
              '$account -$amount • counts toward $category';
        }
        return l10n?.quickAddImpactExpenseNoCategory(account, amount) ??
            '$account -$amount • counts toward monthly spending';
    }
  }

  Future<void> _save({required bool keepOpen}) async {
    if (_saving) return;
    final paisa = AmountParser.tryParsePaisa(_amount.text);
    final accounts = await ref.read(accountViewsProvider.future);
    final loans = await ref.read(loanViewsProvider.future);
    final goals = await ref.read(savingsViewsProvider.future);
    final categories = await ref.read(categoryViewsProvider.future);

    final accountNames = accounts.map((a) => a.name).toList();
    final loanNames = loans.map((l) => l.name).toList();
    final goalNames = goals.map((g) => g.name).toList();

    final resolvedType = _effectiveType;
    final resolvedFrom = _isEditing
        ? _accountFrom
        : (_accountFrom ?? _defaultAccountName(accounts));

    String? resolvedTo = _accountTo;
    if (resolvedType == TransactionType.transfer && resolvedTo == null) {
      resolvedTo = accountNames.where((n) => n != resolvedFrom).firstOrNull;
    }

    String? resolvedLinked = _linkedTo;
    if (resolvedType == TransactionType.debtPayment && resolvedLinked == null) {
      final loanProgress = await ref.read(upcomingLoansProvider.future);
      final activeLoan = loanProgress
          .where((lp) => lp.left > 0)
          .map((lp) => lp.loan.name)
          .firstOrNull;
      resolvedLinked = activeLoan ?? loanNames.firstOrNull;
    } else if ((resolvedType == TransactionType.savingsDeposit ||
            resolvedType == TransactionType.savingsWithdrawal) &&
        resolvedLinked == null) {
      resolvedLinked = goalNames.firstOrNull;
    }

    final result = _validate(
      accounts: accounts,
      loanNames: loanNames,
      goalNames: goalNames,
      amount: paisa ?? 0,
      accountFrom: resolvedFrom ?? '',
      accountTo: resolvedTo,
      linkedTo: resolvedLinked,
    );

    if (!mounted) return;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    if (result.errors.isNotEmpty || paisa == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.errors.isEmpty
                ? (l10n?.quickAddAmountError ??
                    'Enter an amount greater than zero.')
                : result.errors.first,
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final visibleCategories = categories
          .where(
            (c) =>
                c.kind.accepts(_withdrawal ? TransactionType.expense : _type) ||
                c.kind == CategoryKind.both,
          )
          .toList();
      final safeCategory =
          visibleCategories.any((c) => c.name == _category) ? _category : null;
      final category =
          safeCategory ?? _fallbackCategory(resolvedType, categories);

      final trimmedDesc = _description.text.trim();
      final effectiveDescription = trimmedDesc.isNotEmpty
          ? trimmedDesc
          : (resolvedType == TransactionType.debtPayment &&
                  resolvedLinked != null)
              ? '$resolvedLinked EMI'
              : '';

      await ref.read(databaseProvider).transactionsDao.upsert(
            id: widget.editing?.id,
            date: _date,
            type: resolvedType.name,
            category: category,
            accountFrom: resolvedFrom!,
            amount: paisa,
            description: effectiveDescription,
            accountTo: resolvedTo,
            linkedTo: resolvedLinked,
            notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          );

      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (!mounted) return;
      if (keepOpen) {
        _amount.clear();
        _description.clear();
        _notes.clear();
        final savedL10n =
            Localizations.of<AppLocalizations>(context, AppLocalizations);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              savedL10n?.quickAddSavedSyncing ?? 'Saved & syncing to Supabase',
            ),
          ),
        );
      } else {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _fallbackCategory(TransactionType t, List<CategoryView> categories) {
    String preferred;
    switch (t) {
      case TransactionType.income:
        preferred = 'Salary';
      case TransactionType.debtPayment:
        preferred = 'EMI / Loan';
      case TransactionType.transfer:
        preferred = 'Transfer';
      case TransactionType.savingsDeposit:
      case TransactionType.savingsWithdrawal:
        preferred = 'Savings';
      case TransactionType.balanceAdjustmentIn:
      case TransactionType.balanceAdjustmentOut:
        preferred = 'Balance Adjustment';
      case TransactionType.expense:
        preferred = 'Food & Groceries';
    }
    if (categories.any((c) => c.name == preferred)) return preferred;
    return categories.isNotEmpty ? categories.first.name : preferred;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.toLocal(),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _date = DateTime.utc(picked.year, picked.month, picked.day);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final accountsAsync = ref.watch(accountViewsProvider);
    final loansAsync = ref.watch(loanViewsProvider);
    final loanProgressAsync = ref.watch(upcomingLoansProvider);
    final goalsAsync = ref.watch(savingsViewsProvider);
    final categoriesAsync = ref.watch(categoryViewsProvider);
    final numberGrouping = ref.watch(numberGroupingProvider);
    final banglaDigits = ref.watch(banglaDigitsProvider);

    final accounts = accountsAsync.asData?.value ?? const <AccountView>[];
    final loans = loansAsync.asData?.value ?? const <LoanView>[];
    final loanProgress =
        loanProgressAsync.asData?.value ?? const <LoanProgress>[];
    final activeLoans = loanProgress.isNotEmpty
        ? loanProgress
            .where((lp) => lp.left > 0 || lp.loan.name == _linkedTo)
            .map((lp) => lp.loan)
            .toList()
        : loans;
    final goals = goalsAsync.asData?.value ?? const <SavingsGoalView>[];
    final categories = categoriesAsync.asData?.value ?? const <CategoryView>[];

    // Auto-select first active loan and prefill its EMI when paying EMI with no
    // loan picked yet.
    if (_type == TransactionType.debtPayment &&
        !_isEditing &&
        _linkedTo == null &&
        activeLoans.isNotEmpty) {
      final firstLoan = activeLoans.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            _type != TransactionType.debtPayment ||
            _linkedTo != null) {
          return;
        }
        setState(() {
          _linkedTo = firstLoan.name;
          if (_amount.text.trim().isEmpty && firstLoan.monthlyEmi > 0) {
            _amount.text = MoneyFormat.decimal(firstLoan.monthlyEmi);
            _autoFilledLoanEmi = firstLoan.monthlyEmi;
          }
        });
      });
    }

    final visibleCategories = categories
        .where(
          (c) =>
              c.kind.accepts(_withdrawal ? TransactionType.expense : _type) ||
              (c.kind == CategoryKind.both),
        )
        .toList();

    final displayedFrom = _isEditing
        ? _accountFrom
        : (_accountFrom ?? _defaultAccountName(accounts));
    final displayedTo =
        _accountTo != null && _accountTo == displayedFrom ? null : _accountTo;
    final safeCategory =
        visibleCategories.any((c) => c.name == _category) ? _category : null;
    final safeLoan =
        activeLoans.any((l) => l.name == _linkedTo) ? _linkedTo : null;
    final safeGoal = goals.any((g) => g.name == _linkedTo) ? _linkedTo : null;

    final liveValidation = _validate(
      accounts: accounts,
      loanNames: loans.map((l) => l.name).toList(),
      goalNames: goals.map((g) => g.name).toList(),
      amount: AmountParser.tryParsePaisa(_amount.text) ?? 1,
      accountFrom: displayedFrom ?? '',
      accountTo:
          _effectiveType == TransactionType.transfer ? displayedTo : _accountTo,
      linkedTo: _linkedTo,
    );

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FormSheetHeader(
                title: _isEditing
                    ? (l10n?.quickAddEditTitle ?? 'Edit Transaction')
                    : (l10n?.quickAddTitle ?? 'Quick Add'),
                subtitle: l10n?.quickAddSubtitle ??
                    'Record a transaction and instantly update your account '
                        'balances.',
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final t in _types) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: Icon(
                            AppIcons.forTransactionType(t),
                            size: 16,
                            color: _type == t
                                ? theme.colorScheme.onSecondaryContainer
                                : AppIcons.colorForTransactionType(t),
                          ),
                          showCheckmark: false,
                          label: Text(_typeLabel(t, l10n)),
                          selected: _type == t,
                          onSelected: (_) => _selectType(t),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _typeHelp(l10n),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixText: '৳ ',
                  labelText: l10n?.quickAddAmount ?? 'Amount',
                  hintText: '0',
                  helperText: l10n?.quickAddAmountHelper ??
                      '+৳ chips add to the current amount; typing or tapping '
                          'updates the live preview.',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final add in [100, 500, 1000, 5000])
                    ActionChip(
                      label: Text('+${MoneyFormat.takaWhole(add * 100)}'),
                      onPressed: () {
                        final current =
                            AmountParser.tryParsePaisa(_amount.text) ?? 0;
                        final next = current + add * 100;
                        setState(() {
                          _amount.text = MoneyFormat.decimal(next);
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              AccountPickerField(
                key: ValueKey('accountFrom:$displayedFrom'),
                accounts: accounts,
                selectedName: displayedFrom,
                onChanged: (v) => setState(() {
                  _accountFrom = v;
                  _userPickedAccount = true;
                  if (v != null && v == _accountTo) {
                    _accountTo = null;
                  }
                }),
                label: _accountFromLabel(l10n),
                showArchivedWarning: true,
                helperText: _accountFromHelper(l10n),
              ),
              if (liveValidation.warnings.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer
                        .withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: theme.colorScheme.tertiary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          liveValidation.warnings.join('\n'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onTertiaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_type == TransactionType.transfer) ...[
                const SizedBox(height: 12),
                AccountPickerField(
                  key: ValueKey('accountTo:$displayedTo:$displayedFrom'),
                  accounts: accounts,
                  selectedName: displayedTo,
                  onChanged: (v) => setState(() => _accountTo = v),
                  label: l10n?.quickAddToAccount ?? 'To account',
                  excludeAccountName: displayedFrom,
                  showArchivedWarning: true,
                  helperText: l10n?.quickAddTransferToHelper ??
                      'The transfer arrives in this account.',
                ),
              ],
              if (_type == TransactionType.expense ||
                  _type == TransactionType.income) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('category:$safeCategory'),
                  initialValue: safeCategory,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n?.quickAddCategory ?? 'Category',
                    prefixIcon: const Icon(Icons.category_outlined),
                    helperText: l10n?.quickAddCategoryHelper ??
                        'Powers your monthly Budgets and Reports.',
                  ),
                  items: visibleCategories
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.name,
                          child: Row(
                            children: [
                              CategoryBadge(
                                iconKey: c.iconKey,
                                colorValue: c.colorValue,
                                size: 24,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  c.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _category = v),
                ),
              ],
              if (_type == TransactionType.debtPayment) ...[
                const SizedBox(height: 12),
                if (activeLoans.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n?.emptyLoans ?? 'No active loans or EMIs.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    key: ValueKey('loan:$safeLoan'),
                    initialValue: safeLoan,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n?.quickAddLoan ?? 'Loan',
                      prefixIcon: const Icon(Icons.event_repeat_rounded),
                      helperText: l10n?.quickAddLoanHelper ??
                          'Auto-fills the monthly EMI and counts as 1 paid '
                              'installment.',
                    ),
                    items: activeLoans
                        .map(
                          (l) => DropdownMenuItem(
                            value: l.name,
                            child: Text(
                              l.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        final match =
                            activeLoans.where((l) => l.name == v).firstOrNull;
                        final currentPaisa =
                            AmountParser.tryParsePaisa(_amount.text);
                        final shouldAutofill = _amount.text.trim().isEmpty ||
                            (_autoFilledLoanEmi != null &&
                                currentPaisa == _autoFilledLoanEmi);
                        setState(() {
                          _linkedTo = v;
                          if (match != null &&
                              match.monthlyEmi > 0 &&
                              shouldAutofill) {
                            _amount.text =
                                MoneyFormat.decimal(match.monthlyEmi);
                            _autoFilledLoanEmi = match.monthlyEmi;
                          }
                        });
                      } else {
                        setState(() => _linkedTo = v);
                      }
                    },
                  ),
              ],
              if (_type == TransactionType.savingsDeposit) ...[
                const SizedBox(height: 12),
                FormFieldCaption(
                  helper: l10n?.quickAddSavingsHelper ??
                      'Deposit earmarks savings from Safe-to-Spend; Withdraw '
                          'returns money to your account.',
                  child: SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(l10n?.actionDeposit ?? 'Deposit'),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(l10n?.actionWithdraw ?? 'Withdraw'),
                      ),
                    ],
                    selected: {_withdrawal},
                    onSelectionChanged: (s) =>
                        setState(() => _withdrawal = s.first),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('goal:$safeGoal'),
                  initialValue: safeGoal,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l10n?.quickAddSavingsGoal ?? 'Savings goal',
                    prefixIcon: const Icon(Icons.savings_outlined),
                    helperText: l10n?.quickAddSavingsGoalHelper ??
                        'Savings for this goal are earmarked out of '
                            'Safe-to-Spend.',
                  ),
                  items: goals
                      .map(
                        (g) => DropdownMenuItem(
                          value: g.name,
                          child: Text(
                            g.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _linkedTo = v),
                ),
              ],
              const SizedBox(height: 12),
              FormFieldCaption(
                label: l10n?.quickAddTransactionDate ?? 'Transaction Date',
                helper: l10n?.quickAddDateHelper ??
                    "Decides which month's budget and report this entry "
                        'belongs to; EMIs count on or after your Tracking '
                        'Start Date.',
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.event_rounded, size: 18),
                        label: Text(
                          '${_date.toLocal().year}-${_date.toLocal().month.toString().padLeft(2, '0')}-${_date.toLocal().day.toString().padLeft(2, '0')}',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: l10n?.quickAddDescriptionOptional ??
                      'Description (optional)',
                  hintText: l10n?.quickAddDescriptionHint ??
                      'Lunch, rickshaw, salary…',
                  prefixIcon: const Icon(Icons.notes_outlined),
                  helperText: l10n?.quickAddDescriptionHelper ??
                      'Leave blank to show the Category, or <Loan> EMI for '
                          'loan payments.',
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () =>
                    setState(() => _notesExpanded = !_notesExpanded),
                icon: Icon(
                  _notesExpanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                ),
                label: Text(l10n?.quickAddNotes ?? 'Notes'),
              ),
              if (_notesExpanded)
                TextField(
                  controller: _notes,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: l10n?.quickAddNotes ?? 'Notes',
                    prefixIcon: const Icon(Icons.sticky_note_2_outlined),
                    hintText: l10n?.quickAddNotesHint ??
                        'e.g. Receipt #, shop name, or memo',
                    helperText:
                        l10n?.quickAddNotesHelper ?? 'Searchable in Activity.',
                  ),
                ),
              const SizedBox(height: 16),
              FormImpactBanner(
                icon: AppIcons.forTransactionType(_effectiveType),
                accentColor: AppIcons.colorForTransactionType(_effectiveType),
                text: _impactText(
                  l10n,
                  account: displayedFrom,
                  toAccount: displayedTo,
                  category: safeCategory,
                  loan: safeLoan,
                  goal: safeGoal,
                  amountPaisa: AmountParser.tryParsePaisa(_amount.text) ?? 0,
                  grouping: numberGrouping,
                  banglaDigits: banglaDigits,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  _isEditing
                      ? (l10n?.quickAddUpdate ?? 'Update')
                      : (l10n?.quickAddSave ?? 'Save'),
                ),
                onPressed: _saving ? null : () => _save(keepOpen: false),
              ),
              if (!_isEditing) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  label: Text(
                    l10n?.quickAddSaveAndAnother ?? 'Save & add another',
                  ),
                  onPressed: _saving ? null : () => _save(keepOpen: true),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
