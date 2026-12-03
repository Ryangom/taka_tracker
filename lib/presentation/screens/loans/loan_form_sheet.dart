import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/loan_calculator.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/form_help.dart';
import '../../widgets/money_text.dart';

/// Add / edit a loan (EMI) with its monthly installment, schedule, and notes.
class LoanFormSheet extends ConsumerStatefulWidget {
  const LoanFormSheet({super.key, this.editing});

  final LoanView? editing;

  @override
  ConsumerState<LoanFormSheet> createState() => _LoanFormSheetState();
}

class _LoanFormSheetState extends ConsumerState<LoanFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _emi;
  late final TextEditingController _remaining;
  late final TextEditingController _notes;
  late DateTime _firstDue;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    final now = DateTime.now();
    _name = TextEditingController(text: e?.name ?? '');
    _emi = TextEditingController(
      text: e == null ? '' : MoneyFormat.decimal(e.monthlyEmi),
    );
    _remaining = TextEditingController(
      text: e?.installmentsRemainingAtStart.toString() ?? '',
    );
    _notes = TextEditingController(text: e?.notes ?? '');
    _firstDue = e?.firstDueDate ?? DateTime.utc(now.year, now.month, now.day);
    _emi.addListener(_onPreviewChanged);
    _remaining.addListener(_onPreviewChanged);
  }

  void _onPreviewChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _emi.removeListener(_onPreviewChanged);
    _remaining.removeListener(_onPreviewChanged);
    _name.dispose();
    _emi.dispose();
    _remaining.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('Enter a loan name.');
      return;
    }
    final emi = AmountParser.tryParsePaisa(_emi.text);
    if (emi == null || emi <= 0) {
      _toast('Enter a valid monthly EMI amount.');
      return;
    }
    final remaining = int.tryParse(_remaining.text.trim());
    if (remaining == null) {
      _toast('Enter the number of installments.');
      return;
    }
    if (widget.editing == null && remaining < 1) {
      _toast('Installments must be at least 1.');
      return;
    }
    if (remaining < 0) {
      _toast('Installments cannot be negative.');
      return;
    }

    setState(() => _saving = true);
    try {
      final dao = ref.read(databaseProvider).loansDao;
      if (await dao.existsByName(name, excludeId: widget.editing?.id)) {
        if (mounted) _toast('A loan named "$name" already exists.');
        return;
      }
      if (widget.editing != null && widget.editing!.name != name) {
        await dao.renameWithCascade(widget.editing!.name, name);
      }
      final trimmedNotes = _notes.text.trim();
      await dao.upsert(
        id: widget.editing?.id,
        name: name,
        type: widget.editing?.type ?? 'EMI',
        monthlyEmi: emi,
        firstDueDate: _firstDue,
        installmentsRemainingAtStart: remaining,
        notes: trimmedNotes.isEmpty ? null : trimmedNotes,
      );
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final loan = widget.editing;
    if (loan == null) return;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${l10n?.actionDelete ?? 'Delete'} ${loan.name}?'),
        content: const Text(
          'This removes the loan from active EMIs. Past payment transactions '
          'will remain in your Activity Ledger.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n?.actionCancel ?? 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n?.actionDelete ?? 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(databaseProvider).loansDao.softDelete(loan.id);
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (mounted) Navigator.of(context).pop();
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _firstDue.toLocal(),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => _firstDue = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final previewEmi = AmountParser.tryParsePaisa(_emi.text) ?? 0;
    final previewInstallments = int.tryParse(_remaining.text.trim()) ?? 0;
    final totalCommitment = previewEmi > 0 && previewInstallments > 0
        ? previewEmi * previewInstallments
        : 0;
    final dateLabel = DateFormat('d MMM yyyy').format(_firstDue.toLocal());
    final finalDue = previewInstallments > 0
        ? const LoanCalculator().addMonths(_firstDue, previewInstallments - 1)
        : null;
    final finalDueLabel = finalDue == null
        ? null
        : DateFormat('d MMM yyyy').format(finalDue.toLocal());

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormSheetHeader(
              title: widget.editing == null
                  ? (l10n?.planAddLoan ?? 'Add Loan')
                  : '${l10n?.actionEdit ?? 'Edit'} ${l10n?.quickAddLoan ?? 'Loan'}',
              subtitle: l10n?.loanFormSubtitle ??
                  'Track monthly EMIs, and let Taka Tracker count down '
                      'installments automatically as you log payments.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Name',
                prefixIcon: const Icon(Icons.credit_card_outlined),
                hintText: l10n?.loanFormNameHint ??
                    'e.g. Car Loan, iPhone EMI, bKash Loan',
                helperText: l10n?.loanFormNameHelper ??
                    'Used to link EMI transactions; renaming updates linked '
                        'payments.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emi,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.payments_outlined),
                prefixText: '৳ ',
                labelText: 'Monthly EMI',
                hintText: l10n?.loanFormEmiHint ?? 'e.g. 8000',
                helperText: l10n?.loanFormEmiHelper ??
                    "This is a single month's installment (not the total "
                        'principal) and prefills the Quick Add EMI amount.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _remaining,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: widget.editing == null
                    ? 'Installments remaining'
                    : 'Total installments (at tracking start)',
                prefixIcon: const Icon(Icons.format_list_numbered_rounded),
                helperText: l10n?.loanFormInstallmentsHelper ??
                    'Anchored to your Tracking Start Date and automatically '
                        'decreases by 1 whenever you log a linked EMI '
                        'transaction.',
                suffixIcon: FieldInfoButton(
                  title: l10n?.loanFormInstallmentsInfoTitle ??
                      'Installments Remaining',
                  body: l10n?.loanFormInstallmentsInfoBody ??
                      'This countdown starts from your Tracking Start Date. '
                          'Each linked EMI payment logged in Quick Add reduces '
                          "it by 1 automatically, so don't manually decrement "
                          'after paying.',
                  example: l10n?.loanFormInstallmentsInfoExample ??
                      '12 installments left, 1 deducted per EMI payment → '
                          'after 3 '
                          'payments it shows 9.',
                ),
              ),
            ),
            if (totalCommitment > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total ($previewInstallments × EMI)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        MoneyText(
                          paisa: totalCommitment,
                          respectPrivacy: false,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    if (finalDueLabel != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            l10n?.loanFormFinalDueLabel ?? 'Final due',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            finalDueLabel,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            FormFieldCaption(
              label: l10n?.loanFormFirstDueLabel ?? 'First due date',
              helper: l10n?.loanFormFirstDueCaption ??
                  'Subsequent due dates advance monthly (clamped to month-end) '
                      'and drive due-soon and overdue reminders.',
              child: OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text('First due: $dateLabel'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: l10n?.quickAddNotes ?? 'Notes',
                prefixIcon: const Icon(Icons.sticky_note_2_outlined),
                hintText: l10n?.loanFormNotesHint ??
                    'e.g. Bank/lender name, loan account #, or terms',
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(l10n?.quickAddSave ?? 'Save'),
            ),
            if (widget.editing != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _saving ? null : _confirmDelete,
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
}
