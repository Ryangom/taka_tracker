import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_icons.dart';

/// Add / edit / archive an account, with credit-card specific fields, an
/// optional notes field, and a "Set as Main Bank Account" switch for banks.
class AccountFormSheet extends ConsumerStatefulWidget {
  const AccountFormSheet({super.key, this.editing, this.initialType});

  final AccountView? editing;

  /// Pre-selects the type for new accounts (e.g. bank from Settings).
  final AccountType? initialType;

  @override
  ConsumerState<AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends ConsumerState<AccountFormSheet> {
  late final TextEditingController _name;
  late final TextEditingController _balance;
  late final TextEditingController _creditLimit;
  late final TextEditingController _billingDay;
  late final TextEditingController _dueDay;
  late final TextEditingController _notes;
  late AccountType _type;
  late bool _isMainBank;
  late bool _includeInNetWorth;
  String? _balanceError;
  bool _saving = false;

  bool get _isCard => _type == AccountType.creditCard;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _name = TextEditingController(text: e?.name ?? '');
    _type = e?.type ?? widget.initialType ?? AccountType.cash;
    _isMainBank = e?.isPrimary ?? false;
    _includeInNetWorth = e?.includeInNetWorth ?? true;
    final bal = e?.openingBalance ?? 0;
    _balance = TextEditingController(
      text: bal == 0
          ? ''
          : MoneyFormat.decimal(_isCard ? bal.abs() : bal),
    );
    _creditLimit = TextEditingController(
      text: e?.creditLimit == null
          ? ''
          : MoneyFormat.decimal(e!.creditLimit!),
    );
    _billingDay =
        TextEditingController(text: e?.billingDay?.toString() ?? '');
    _dueDay = TextEditingController(text: e?.dueDay?.toString() ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    _creditLimit.dispose();
    _billingDay.dispose();
    _dueDay.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      _toast('Enter an account name.');
      return;
    }

    final rawBalance = _balance.text.trim();
    var signedBalance = 0;
    if (rawBalance.isNotEmpty) {
      final parsed = AmountParser.tryParseSignedOrZeroPaisa(rawBalance);
      if (parsed == null) {
        setState(() => _balanceError = 'Enter a valid amount.');
        return;
      }
      if (_isCard && parsed < 0) {
        setState(
          () => _balanceError = 'Enter 0 or a positive amount owed.',
        );
        return;
      }
      signedBalance = _isCard ? -parsed.abs() : parsed;
    }
    if (_balanceError != null) {
      setState(() => _balanceError = null);
    }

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

    final duplicate = await ref.read(databaseProvider).accountsDao.existsByName(
          name,
          excludeId: widget.editing?.id,
        );
    if (!mounted) return;
    if (duplicate) {
      _toast('An account with that name already exists.');
      return;
    }

    final notes = _notes.text.trim();

    setState(() => _saving = true);
    try {
      final db = ref.read(databaseProvider);
      final dao = db.accountsDao;
      final editing = widget.editing;
      final String savedId;
      if (editing != null) {
        await dao.updateAccountWithOptionalRename(
          id: editing.id,
          newName: name,
          oldName: editing.name,
          type: _type.name,
          openingBalance: signedBalance,
          creditLimit: creditLimit,
          billingDay: billingDay,
          dueDay: dueDay,
          isArchived: editing.isArchived,
          includeInNetWorth: _includeInNetWorth,
          notes: notes.isEmpty ? null : notes,
        );
        savedId = editing.id;
      } else {
        savedId = await dao.upsert(
          name: name,
          type: _type.name,
          openingBalance: signedBalance,
          creditLimit: creditLimit,
          billingDay: billingDay,
          dueDay: dueDay,
          includeInNetWorth: _includeInNetWorth,
          notes: notes.isEmpty ? null : notes,
        );
      }

      // Keep the Main Bank Account pointer in sync with the switch state.
      final settingsDao = db.settingsDao;
      final wasMain = await settingsDao.getMainBankAccountId();
      if (_isMainBank && _type == AccountType.bank) {
        await settingsDao.setMainBankAccountId(savedId);
      } else if (wasMain == widget.editing?.id &&
          (!_isMainBank || _type != AccountType.bank)) {
        // Editing the current Main Bank but it is no longer the main bank:
        // promote the sole remaining active bank if there is exactly one.
        final banks = (await dao.activeAccounts())
            .where((a) => a.type == 'bank' && a.id != savedId)
            .toList();
        await settingsDao.setMainBankAccountId(
          banks.length == 1 ? banks.first.id : null,
        );
      }

      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop(savedId);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _archive() async {
    if (_saving) return;
    final editing = widget.editing;
    if (editing == null) return;
    setState(() => _saving = true);
    try {
      final db = ref.read(databaseProvider);
      final dao = db.accountsDao;
      final settingsDao = db.settingsDao;

      // At least one active account must always remain.
      final active = await dao.activeAccounts();
      final remaining = active.where((a) => a.id != editing.id).length;
      if (active.length <= 1 || remaining == 0) {
        if (mounted) {
          _toast('At least one account is required. Add another first.');
        }
        return;
      }

      final txns = await ref.read(txnViewsProvider.future);
      final balance = const AccountCalculator().currentBalance(
        editing,
        txns,
      );
      final hasActiveRules = await db.recurringDao.anyActiveForAccount(
        editing.name,
      );

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Archive Account?'),
          content: Text(
            [
              if (hasActiveRules)
                'Recurring rules still reference this account and will stop '
                    'pointing at an active account.'
              else
                'This account will be moved to Archived Accounts and hidden '
                    'from transaction pickers.',
              if (balance != 0)
                'Its balance and historical net worth stay preserved, and you '
                    'can restore it anytime.'
              else
                'Its transaction history stays preserved, and you can restore '
                    'it anytime from Archived Accounts.',
            ].join('\n\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Archive'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      final mainBankId = await settingsDao.getMainBankAccountId();
      if (mainBankId == editing.id) {
        final remainingBanks = active
            .where((a) => a.type == 'bank' && a.id != editing.id)
            .toList();
        await settingsDao.setMainBankAccountId(
          remainingBanks.length == 1 ? remainingBanks.first.id : null,
        );
      }
      await dao.setArchived(editing.id, archived: true);

      // Stop filtering the Activity ledger by an account that no longer exists.
      final filter = ref.read(transactionFilterProvider);
      if (filter.accountName == editing.name) {
        ref.read(transactionFilterProvider.notifier).set(
              filter.copyWith(clearAccount: true),
            );
      }

      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (mounted) Navigator.of(context).pop(true);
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
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final mainBankLabel = l10n?.mainBankAccount ?? 'Main Bank Account';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.editing == null ? 'Add Account' : 'Edit Account',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 10),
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
              onChanged: (v) => setState(() {
                _type = v ?? _type;
                _balanceError = null;
              }),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _balance,
              keyboardType: TextInputType.numberWithOptions(
                decimal: true,
                signed: !_isCard,
              ),
              onChanged: (_) {
                if (_balanceError != null) {
                  setState(() => _balanceError = null);
                }
              },
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.payments_outlined),
                prefixText: '৳ ',
                labelText: _isCard ? 'Amount Currently Owed' : 'Opening Balance',
                helperText: _isCard
                    ? 'What you currently owe on this card'
                    : 'Signed — negative for an overdraft',
                errorText: _balanceError,
              ),
            ),
            if (_isCard) ...[
              const SizedBox(height: 10),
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
              const SizedBox(height: 10),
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
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              maxLines: 1,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                prefixIcon: Icon(Icons.sticky_note_2_outlined),
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: EdgeInsets.zero,
              title: const Text('Include in Net Worth'),
              subtitle: Text(
                _includeInNetWorth
                    ? 'Counts toward Net Position & Safe to Spend'
                    : 'Excluded from Net Position & Safe to Spend',
              ),
              value: _includeInNetWorth,
              onChanged: (v) => setState(() => _includeInNetWorth = v),
            ),
            if (_type == AccountType.bank) ...[
              const SizedBox(height: 4),
              SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                contentPadding: EdgeInsets.zero,
                title: Text('Set as $mainBankLabel'),
                subtitle: Text(
                  _isMainBank
                      ? 'Used as the default source for income, EMI and savings'
                      : 'The default source account for most new transactions',
                ),
                value: _isMainBank,
                onChanged: (v) => setState(() => _isMainBank = v),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Save'),
            ),
            if (widget.editing != null && !widget.editing!.isArchived) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: _saving ? null : _archive,
                icon: Icon(
                  Icons.archive_outlined,
                  color: theme.colorScheme.error,
                  size: 18,
                ),
                label: Text(
                  'Archive',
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
