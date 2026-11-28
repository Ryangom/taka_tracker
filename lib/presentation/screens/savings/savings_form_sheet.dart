import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';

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
  }

  @override
  void dispose() {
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
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.editing == null ? 'Add Goal' : 'Edit Goal',
                style: theme.textTheme.titleLarge,),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name',
                prefixIcon: Icon(Icons.flag_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _target,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.track_changes_outlined),
                prefixText: '৳ ',
                labelText: 'Target',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _opening,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.savings_outlined),
                prefixText: '৳ ',
                labelText: 'Already saved (optional)',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_rounded, size: 18),
              label: Text(
                'Target date: ${_targetDate.toLocal().year}-${_targetDate.toLocal().month.toString().padLeft(2, '0')}-${_targetDate.toLocal().day.toString().padLeft(2, '0')}',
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
                      .savingsDao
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