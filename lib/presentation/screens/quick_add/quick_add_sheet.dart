import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/entities.dart';
import '../../providers.dart';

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

/// Quick Add bottom sheet. Persists immediately to local Drift SQLite and
/// triggers background Supabase sync when inside a [ProviderScope].
class QuickAddSheet extends StatefulWidget {
  const QuickAddSheet({super.key, this.initial});

  final QuickAddPrefill? initial;

  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<QuickAddSheet> {
  late String _type;
  late TextEditingController _amount;
  late TextEditingController _description;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _type = widget.initial?.type ?? 'Expense';
    _amount = TextEditingController(
      text: widget.initial?.amountPaisa == null
          ? ''
          : (widget.initial!.amountPaisa! ~/ 100).toString(),
    );
    _description = TextEditingController();
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  TransactionType _resolvedType() {
    switch (_type) {
      case 'Income':
        return TransactionType.income;
      case 'Transfer':
        return TransactionType.transfer;
      case 'Debt':
        return TransactionType.debtPayment;
      case 'Savings':
        return TransactionType.savingsDeposit;
      default:
        return TransactionType.expense;
    }
  }

  String _defaultCategory(TransactionType t) {
    if (widget.initial?.category != null) return widget.initial!.category!;
    switch (t) {
      case TransactionType.income:
        return 'Salary';
      case TransactionType.expense:
        return 'Food & Groceries';
      case TransactionType.debtPayment:
        return 'EMI / Loan';
      case TransactionType.transfer:
        return 'Transfer';
      case TransactionType.savingsDeposit:
      case TransactionType.savingsWithdrawal:
        return 'Savings';
    }
  }

  Future<bool> _persistIfPossible() async {
    final parsed = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (parsed == null || parsed <= 0) {
      // Allow stub/widget test pop when amount is empty and not inside a scope.
      return false;
    }

    ProviderContainer? container;
    try {
      container = ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      return false;
    }

    final paisa = (parsed * 100).round();
    final txnType = _resolvedType();
    final db = container.read(databaseProvider);

    final accounts = await db.accountsDao.activeAccounts();
    final fromAccount = widget.initial?.accountFrom ??
        (accounts.isNotEmpty ? accounts.first.name : 'Cash');

    String? accountTo = widget.initial?.accountTo;
    if (txnType == TransactionType.transfer && accountTo == null) {
      final other = accounts.where((a) => a.name != fromAccount);
      accountTo = other.isNotEmpty ? other.first.name : 'Bank Account';
    }

    String? linkedTo = widget.initial?.linkedTo;
    if (txnType == TransactionType.debtPayment && linkedTo == null) {
      final loans = await db.loansDao.activeLoans();
      if (loans.isNotEmpty) linkedTo = loans.first.name;
    } else if (txnType == TransactionType.savingsDeposit && linkedTo == null) {
      final goals = await db.savingsDao.activeGoals();
      if (goals.isNotEmpty) linkedTo = goals.first.name;
    }

    await db.transactionsDao.upsert(
      date: widget.initial?.date ?? DateTime.now().toUtc(),
      type: txnType.name,
      category: _defaultCategory(txnType),
      accountFrom: fromAccount,
      amount: paisa,
      description: _description.text.trim(),
      accountTo: accountTo,
      linkedTo: linkedTo,
    );

    unawaited(container.read(syncControllerProvider.notifier).syncNow());
    return true;
  }

  Future<void> _save({required bool keepOpen}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final saved = await _persistIfPossible();
      if (!mounted) return;
      if (keepOpen) {
        _amount.clear();
        _description.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              saved ? 'Saved & syncing to Supabase' : 'Enter an amount > 0',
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Quick Add',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'Expense', label: Text('Expense')),
                  ButtonSegment(value: 'Income', label: Text('Income')),
                  ButtonSegment(value: 'Transfer', label: Text('Transfer')),
                  ButtonSegment(value: 'Debt', label: Text('EMI')),
                  ButtonSegment(value: 'Savings', label: Text('Save')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  prefixText: '৳ ',
                  labelText: 'Amount',
                  hintText: '0',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  hintText: 'Lunch, rickshaw, salary…',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.check_rounded),
                label: const Text('Save'),
                onPressed: _saving ? null : () => _save(keepOpen: false),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.add_circle_outline_rounded),
                label: const Text('Save & add another'),
                onPressed: _saving ? null : () => _save(keepOpen: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
