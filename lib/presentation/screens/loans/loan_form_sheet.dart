import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';

/// Add / edit a loan (EMI) with its monthly installment and schedule.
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
  late DateTime _firstDue;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _name = TextEditingController(text: e?.name ?? '');
    _emi = TextEditingController(
      text: e == null ? '' : MoneyFormat.decimal(e.monthlyEmi),
    );
    _remaining =
        TextEditingController(text: e?.installmentsRemainingAtStart.toString() ?? '');
    _firstDue = e?.firstDueDate ?? DateTime.now().toUtc();
  }

  @override
  void dispose() {
    _name.dispose();
    _emi.dispose();
    _remaining.dispose();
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
    if (emi == null) {
      _toast('Enter a valid EMI amount.');
      return;
    }
    final remaining = int.tryParse(_remaining.text.trim()) ?? 0;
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
      await dao.upsert(
        id: widget.editing?.id,
        name: name,
        type: 'EMI',
        monthlyEmi: emi,
        firstDueDate: _firstDue,
        installmentsRemainingAtStart: remaining,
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
      initialDate: _firstDue.toLocal(),
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _firstDue = DateTime.utc(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.editing == null ? 'Add Loan' : 'Edit Loan',
                style: theme.textTheme.titleLarge,),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name',
                prefixIcon: Icon(Icons.credit_card_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emi,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.payments_outlined),
                prefixText: '৳ ',
                labelText: 'Monthly EMI',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _remaining,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Installments remaining',
                prefixIcon: Icon(Icons.format_list_numbered_rounded),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_rounded, size: 18),
              label: Text(
                'First due: ${_firstDue.toLocal().year}-${_firstDue.toLocal().month.toString().padLeft(2, '0')}-${_firstDue.toLocal().day.toString().padLeft(2, '0')}',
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
                      .loansDao
                      .softDelete(widget.editing!.id);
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