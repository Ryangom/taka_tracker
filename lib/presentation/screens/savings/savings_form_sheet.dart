import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/loan_calculator.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/form_help.dart';

/// Add / edit a savings goal.
class SavingsFormSheet extends ConsumerStatefulWidget {
  const SavingsFormSheet({super.key, this.editing});

  final SavingsGoalView? editing;

  @override
  ConsumerState<SavingsFormSheet> createState() => _SavingsFormSheetState();
}

class _SavingsFormSheetState extends ConsumerState<SavingsFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _target;
  late final TextEditingController _opening;
  late DateTime _targetDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _name = TextEditingController(text: e?.name ?? '');
    _target = TextEditingController(
      text: e == null ? '' : MoneyFormat.decimal(e.target),
    );
    _opening = TextEditingController(
      text: (e == null || e.openingSaved == 0)
          ? ''
          : MoneyFormat.decimal(e.openingSaved),
    );
    _targetDate = e?.targetDate ?? DateTime.now().toUtc();
    _target.addListener(_onPreviewChanged);
    _opening.addListener(_onPreviewChanged);
  }

  void _onPreviewChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _target.removeListener(_onPreviewChanged);
    _opening.removeListener(_onPreviewChanged);
    _name.dispose();
    _target.dispose();
    _opening.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('Enter a goal name.');
      return;
    }
    final target = AmountParser.tryParsePaisa(_target.text);
    if (target == null) {
      _toast('Enter a valid target amount.');
      return;
    }
    final opening = AmountParser.tryParsePaisa(_opening.text) ?? 0;

    setState(() => _saving = true);
    try {
      final dao = ref.read(databaseProvider).savingsDao;
      if (await dao.existsByName(name, excludeId: widget.editing?.id)) {
        if (mounted) _toast('A goal named "$name" already exists.');
        return;
      }
      if (widget.editing != null && widget.editing!.name != name) {
        await dao.renameWithCascade(widget.editing!.name, name);
      }
      await dao.upsert(
        id: widget.editing?.id,
        name: name,
        target: target,
        openingSaved: opening,
        targetDate: _targetDate,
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
      initialDate: _targetDate.toLocal(),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(
        () => _targetDate = DateTime.utc(picked.year, picked.month, picked.day),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final numberGrouping = ref.watch(numberGroupingProvider);
    final banglaDigits = ref.watch(banglaDigitsProvider);
    final targetPaisa = AmountParser.tryParsePaisa(_target.text) ?? 0;
    final openingPaisa = AmountParser.tryParsePaisa(_opening.text) ?? 0;
    final targetDateLabel =
        DateFormat('d MMM yyyy').format(_targetDate.toLocal());
    final goalReached = targetPaisa > 0 && openingPaisa >= targetPaisa;
    final remaining = targetPaisa - openingPaisa;
    final today = DateTime.now().toUtc();
    final months = const LoanCalculator().monthsBetween(today, _targetDate);
    final divisor = months < 1 ? 1 : months;
    final monthlyPace =
        goalReached || remaining <= 0 ? 0 : (remaining / divisor).ceil();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormSheetHeader(
              title: widget.editing == null
                  ? (l10n?.planAddGoal ?? 'Add Goal')
                  : (l10n?.savingsFormEditTitle ?? 'Edit Goal'),
              subtitle: l10n?.savingsFormSubtitle ??
                  'Set a savings goal. Earmarked savings are excluded from '
                      'Safe-to-Spend so your goal stays protected.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: InputDecoration(
                labelText: 'Name',
                prefixIcon: const Icon(Icons.flag_outlined),
                hintText: l10n?.savingsFormNameHint ??
                    'e.g. Emergency Fund, Laptop, Hajj Fund',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _target,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.track_changes_outlined),
                prefixText: '৳ ',
                labelText: 'Target',
                hintText: l10n?.savingsFormTargetHint ?? 'e.g. 100000',
                helperText: l10n?.savingsFormTargetHelper ??
                    'The total amount you want to reach.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _opening,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.savings_outlined),
                prefixText: '৳ ',
                labelText: 'Already saved (optional)',
                hintText: l10n?.savingsFormOpeningHint ?? '0',
                helperText: l10n?.savingsFormOpeningHelper ??
                    'Starting balance already set aside before tracking.',
                suffixIcon: FieldInfoButton(
                  title: l10n?.savingsFormOpeningInfoTitle ??
                      'Already Saved (Opening Balance)',
                  body: l10n?.savingsFormOpeningInfoBody ??
                      'This is money set aside for the goal before you started '
                          'tracking. Future Save Deposits add on top, and '
                          'Withdrawals subtract from it.',
                  example: l10n?.savingsFormOpeningInfoExample ??
                      'Already saved ৳20,000 → enter 20000; later deposits add '
                          'to it.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FormFieldCaption(
              label: l10n?.savingsFormTargetDateLabel ?? 'Target date',
              helper: l10n?.savingsFormTargetDateHelper ??
                  'Used to calculate your required monthly savings pace.',
              child: OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text('Target date: $targetDateLabel'),
              ),
            ),
            const SizedBox(height: 12),
            FormImpactBanner(
              icon: goalReached
                  ? Icons.emoji_events_rounded
                  : Icons.savings_rounded,
              text: goalReached
                  ? (l10n?.savingsFormImpactReached ?? 'Goal already reached!')
                  : targetPaisa <= 0
                      ? (l10n?.savingsFormImpactEnterTarget ??
                          'Enter a target amount to see your monthly savings '
                              'pace.')
                      : (l10n?.savingsFormImpactMonthly ??
                              'Save about <amount>/month for <months> months to '
                                  'reach <goal>.')
                          .replaceAll(
                            '<months> months',
                            divisor == 1 ? '<months> month' : '<months> months',
                          )
                          .replaceAll(
                            '<amount>',
                            MoneyFormat.takaWhole(
                              monthlyPace,
                              grouping: numberGrouping,
                              banglaDigits: banglaDigits,
                            ),
                          )
                          .replaceAll('<months>', '$divisor')
                          .replaceAll(
                            '<goal>',
                            MoneyFormat.takaWhole(
                              targetPaisa,
                              grouping: numberGrouping,
                              banglaDigits: banglaDigits,
                            ),
                          ),
            ),
            const SizedBox(height: 16),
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
                      .savingsDao
                      .softDelete(widget.editing!.id);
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
}
