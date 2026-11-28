import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/app_icons.dart';

/// Add / edit / archive an account, with credit-card specific fields.
class AccountFormSheet extends ConsumerStatefulWidget {
  const AccountFormSheet({super.key, this.editing});

  final AccountView? editing;

  @override
  ConsumerState<AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends ConsumerState<AccountFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _balance;
  late final TextEditingController _creditLimit;
  late final TextEditingController _billingDay;
  late final TextEditingController _dueDay;
  late AccountType _type;
  bool _saving = false;

  bool get _isCard => _type == AccountType.creditCard;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _name = TextEditingController(text: e?.name ?? '');
    _type = e?.type ?? AccountType.cash;
    final bal = e?.openingBalance ?? 0;
    _balance = TextEditingController(
      text: bal == 0 ? '' : MoneyFormat.decimal(bal.abs()),
    );
    _creditLimit = TextEditingController(
      text: e?.creditLimit == null
          ? ''
          : MoneyFormat.decimal(e!.creditLimit!),
    );
    _billingDay =
        TextEditingController(text: e?.billingDay?.toString() ?? '');
    _dueDay = TextEditingController(text: e?.dueDay?.toString() ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    _creditLimit.dispose();
    _billingDay.dispose();
    _dueDay.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('Enter an account name.');
      return;
    }
    final duplicate = await ref.read(databaseProvider).accountsDao.existsByName(
          name,
          excludeId: widget.editing?.id,
        );
    if (duplicate) {
      _toast('An account with that name already exists.');
      return;
    }

    final balance = AmountParser.tryParsePaisa(_balance.text) ?? 0;
    final signedBalance = _isCard ? -balance.abs() : balance;

    int? creditLimit;
    if (_isCard && _creditLimit.text.trim().isNotEmpty) {
      creditLimit = AmountParser.tryParsePaisa(_creditLimit.text);
    }
    int? billingDay;
    if (_isCard && _billingDay.text.trim().isNotEmpty) {
      billingDay = int.tryParse(_billingDay.text.trim());
      if (billingDay != null && (billingDay < 1 || billingDay > 31)) {
        _toast('Billing day must be 1–31.');
        return;
      }
    }
    int? dueDay;
    if (_isCard && _dueDay.text.trim().isNotEmpty) {
      dueDay = int.tryParse(_dueDay.text.trim());
      if (dueDay != null && (dueDay < 1 || dueDay > 31)) {
        _toast('Due day must be 1–31.');
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final dao = ref.read(databaseProvider).accountsDao;
      if (widget.editing != null && widget.editing!.name != name) {
        await dao.renameWithCascade(widget.editing!.name, name);
      }
      await dao.upsert(
        id: widget.editing?.id,
        name: name,
        type: _type.name,
        openingBalance: signedBalance,
        creditLimit: creditLimit,
        billingDay: billingDay,
        dueDay: dueDay,
      );
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
            Text(widget.editing == null ? 'Add Account' : 'Edit Account',
                style: theme.textTheme.titleLarge,),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<AccountType>(
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Type',
                prefixIcon: Icon(Icons.account_balance_wallet_outlined),
              ),
              items: AccountType.values
                  .map(
                    (t) => DropdownMenuItem(
                      value: t,
                      child: Row(
                        children: [
                          Icon(
                            AppIcons.forAccountType(t),
                            size: 18,
                            color: AppIcons.colorForAccountType(t),
                          ),
                          const SizedBox(width: 8),
                          Text(AppIcons.labelForAccountType(t)),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _balance,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.payments_outlined),
                prefixText: '৳ ',
                labelText: _isCard ? 'Amount Currently Owed' : 'Opening Balance',
              ),
            ),
            if (_isCard) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _creditLimit,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.credit_score_outlined),
                  prefixText: '৳ ',
                  labelText: 'Credit Limit (optional)',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _billingDay,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Statement Day',
                        prefixIcon: Icon(Icons.calendar_today_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _dueDay,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Payment Due Day',
                        prefixIcon: Icon(Icons.calendar_today_outlined),
                      ),
                    ),
                  ),
                ],
              ),
            ],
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
                      .accountsDao
                      .softDelete(widget.editing!.id);
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: Icon(Icons.archive_outlined,
                    color: theme.colorScheme.error, size: 18,),
                label: Text('Archive',
                    style: TextStyle(color: theme.colorScheme.error),),
              ),
            ],
          ],
        ),
      ),
    );
  }
}