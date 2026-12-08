import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/form_help.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import '../transactions/transaction_detail_sheet.dart';
import 'account_form_sheet.dart';

/// Account detail: balance summary, reconciliation dialog and history.
class AccountLedgerScreen extends ConsumerWidget {
  const AccountLedgerScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final accountsAsync = ref.watch(allAccountViewsProvider);
    final accounts = accountsAsync.asData?.value ?? const <AccountView>[];
    AccountView? account;
    for (final a in accounts) {
      if (a.id == accountId) account = a;
    }

    // Loading: show a proper scaffold instead of flashing "not found".
    if (account == null && !accountsAsync.hasValue && accountsAsync.isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n?.txnAccountFilter ?? 'Account')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final acc = account;
    if (acc == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n?.txnAccountFilter ?? 'Account')),
        body: EmptyStateView(
          icon: Icons.account_balance_wallet_outlined,
          title: l10n?.accountNotFound ?? 'Account not found',
          message: l10n?.accountNotFoundMessage ?? 'It may have been deleted.',
        ),
      );
    }

    final theme = Theme.of(context);
    final txnsAsync = ref.watch(txnViewsProvider);
    final txns = (txnsAsync.asData?.value ?? const <TxnView>[])
        .where((t) => _matchesFrom(acc, t) || _matchesTo(acc, t))
        .toList();
    const calc = AccountCalculator();
    final balance = calc.currentBalance(acc, txns);
    final cardOwed = calc.cardOwed(acc, txns);
    final txnsLoading = txnsAsync.isLoading;

    return Scaffold(
      appBar: AppBar(
        title: Text(acc.name),
        actions: [
          if (acc.isArchived)
            TextButton.icon(
              onPressed: () => _restore(context, ref, acc),
              icon: const Icon(Icons.unarchive_outlined, size: 18),
              label: Text(l10n?.accountsRestore ?? 'Restore'),
            ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: l10n?.accountEditTooltip ?? 'Edit account',
            onPressed: () async {
              final result = await showAppBottomSheet<Object?>(
                context: context,
                builder: (_) => AccountFormSheet(editing: acc),
              );
              if (result == true && context.mounted) {
                context.pop();
              }
            },
          ),
        ],
      ),
      body: ResponsiveCenter(
        maxWidth: 960,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TintedIconBadge(
                            icon: AppIcons.forAccountType(acc.type),
                            color: acc.isArchived
                                ? theme.colorScheme.onSurfaceVariant
                                : AppIcons.colorForAccountType(acc.type),
                            size: 38,
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      l10n?.accountCurrentBalance ??
                                          'Current Balance',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    if (acc.isArchived)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme
                                              .surfaceContainerHighest,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          l10n?.accountArchived ?? 'Archived',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: MoneyText(
                                    paisa: balance,
                                    colorizeBySign: true,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (acc.isArchived)
                        FilledButton.tonalIcon(
                          onPressed: () => _restore(context, ref, acc),
                          icon: const Icon(Icons.unarchive_outlined, size: 18),
                          label: Text(l10n?.accountsRestore ?? 'Restore'),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: txnsLoading
                              ? null
                              : () => _reconcile(
                                    context,
                                    ref,
                                    acc,
                                    balance,
                                    cardOwed,
                                  ),
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: Text(l10n?.accountReconcile ?? 'Reconcile'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            SectionHeader(
              title: l10n?.accountHistoryTitle(txns.length) ??
                  'History (${txns.length})',
            ),
            if (txns.isEmpty)
              EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: l10n?.txnNoTransactions ?? 'No transactions',
                message: l10n?.accountNoActivity ??
                    'This account has no activity yet.',
              )
            else
              for (final t in txns)
                ListTile(
                  leading: CategoryBadge(
                    iconKey: CategoryIconCatalog.keyForName(t.category),
                    colorValue:
                        CategoryIconCatalog.colorForName(t.category).toARGB32(),
                  ),
                  title:
                      Text(t.description.isEmpty ? t.category : t.description),
                  subtitle: Text(
                    '${t.category} • ${DateFormat('d MMM yyyy').format(t.date.toLocal())}'
                    '${t.type == TransactionType.transfer ? '  ${_matchesFrom(acc, t) ? '→ ${t.accountTo ?? ''}' : '← ${t.accountFrom}'}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: TxnAmountText(txn: t),
                  onTap: () => showAppBottomSheet<void>(
                    context: context,
                    builder: (_) => TransactionDetailSheet(txn: t),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  static bool _matchesFrom(AccountView acc, TxnView t) {
    return t.accountFromId != null
        ? t.accountFromId == acc.id
        : t.accountFrom == acc.name;
  }

  static bool _matchesTo(AccountView acc, TxnView t) {
    return t.accountToId != null
        ? t.accountToId == acc.id
        : t.accountTo == acc.name;
  }

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    AccountView account,
  ) async {
    await ref
        .read(databaseProvider)
        .accountsDao
        .setArchived(account.id, archived: false);
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (!context.mounted) return;
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          l10n?.accountRestored(account.name) ?? 'Restored ${account.name}.',
        ),
      ),
    );
  }

  Future<void> _reconcile(
    BuildContext context,
    WidgetRef ref,
    AccountView account,
    int currentBalance,
    int cardOwed,
  ) async {
    if (ref.read(txnViewsProvider).isLoading) return;
    final parsed = await showDialog<int>(
      context: context,
      builder: (_) => _ReconcileDialog(
        isCard: account.type.isCreditCard,
        currentBalance: currentBalance,
        cardOwed: cardOwed,
      ),
    );
    if (parsed == null || !context.mounted) return;
    final delta = parsed - currentBalance;
    if (delta == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            Localizations.of<AppLocalizations>(context, AppLocalizations)
                    ?.accountBalanceMatches ??
                'Balance already matches — no change.',
          ),
        ),
      );
      return;
    }
    // Record a dated balance-adjustment transaction rather than mutating the
    // opening balance: historical ReportCalculator.netWorthTrend snapshots
    // before today stay untouched, and no fake income/expense is introduced.
    await ref.read(databaseProvider).transactionsDao.upsert(
          date: DateTime.now().toUtc(),
          type: delta > 0
              ? TransactionType.balanceAdjustmentIn.name
              : TransactionType.balanceAdjustmentOut.name,
          category: 'Balance Adjustment',
          description: 'Balance reconciliation',
          accountFrom: account.name,
          accountFromId: account.id,
          amount: delta.abs(),
        );
    unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          Localizations.of<AppLocalizations>(context, AppLocalizations)
                  ?.accountReconciledSyncing ??
              'Balance reconciled & syncing',
        ),
      ),
    );
  }
}

class _ReconcileDialog extends StatefulWidget {
  const _ReconcileDialog({
    required this.isCard,
    required this.currentBalance,
    required this.cardOwed,
  });

  final bool isCard;
  final int currentBalance;
  final int cardOwed;

  @override
  State<_ReconcileDialog> createState() => _ReconcileDialogState();
}

class _ReconcileDialogState extends State<_ReconcileDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final parsed = AmountParser.tryParseSignedOrZeroPaisa(_controller.text);
    if (parsed == null) {
      setState(
        () => _error =
            l10n?.accountReconcileInvalidAmount ?? 'Enter a valid amount.',
      );
      return;
    }
    if (widget.isCard && parsed < 0) {
      setState(
        () => _error = l10n?.accountReconcileNegativeOwed ??
            'Enter 0 or a positive amount owed.',
      );
      return;
    }
    Navigator.of(context).pop(widget.isCard ? -parsed.abs() : parsed);
  }

  int? get _delta {
    final parsed = AmountParser.tryParseSignedOrZeroPaisa(_controller.text);
    if (parsed == null) return null;
    if (widget.isCard && parsed < 0) return null;
    final target = widget.isCard ? -parsed.abs() : parsed;
    return target - widget.currentBalance;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final theme = Theme.of(context);
    final isCard = widget.isCard;
    final hintAmount = isCard ? widget.cardOwed : widget.currentBalance;
    final delta = _delta;
    final deltaAbsLabel = delta == null
        ? ''
        : (delta.abs() % 100 == 0
            ? MoneyFormat.takaWhole(delta.abs())
            : MoneyFormat.taka(delta.abs()));
    return AlertDialog(
      title: Text(l10n?.accountReconcileTitle ?? 'Reconcile balance'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n?.accountReconcileIntro ??
                'Reconciliation logs a neutral Balance Adjustment transaction '
                    'today, so historical Net Worth and monthly Income/Expense '
                    'stay untouched.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.numberWithOptions(
              decimal: true,
              signed: !isCard,
            ),
            autofocus: true,
            onChanged: (_) {
              setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              prefixText: '৳ ',
              labelText: isCard
                  ? (l10n?.accountReconcileAmountOwed ??
                      'Current amount owed (৳)')
                  : (l10n?.accountReconcileActualBalance ?? 'Actual balance'),
              hintText: l10n?.accountReconcileCurrent(
                    MoneyFormat.decimal(hintAmount),
                  ) ??
                  'Current: ${MoneyFormat.decimal(hintAmount)}',
              helperText: isCard
                  ? (l10n?.accountReconcileOwedHelper ??
                      'Enter what the statement says you owe (0 or more)')
                  : (l10n?.accountReconcileZeroHelper ??
                      'You can also enter 0'),
              errorText: _error,
            ),
          ),
          if (delta != null) ...[
            const SizedBox(height: 12),
            FormImpactBanner(
              icon: delta == 0
                  ? Icons.check_circle_outline_rounded
                  : Icons.tune_rounded,
              accentColor: delta == 0
                  ? theme.colorScheme.primary
                  : theme.colorScheme.tertiary,
              text: delta == 0
                  ? (l10n?.accountReconcileImpactNone ??
                      'Matches current balance — no adjustment needed')
                  : (l10n?.accountReconcileImpactAdjust(
                        '${delta > 0 ? '+' : '−'}$deltaAbsLabel',
                      ) ??
                      'Will log Balance Adjustment: '
                          '${delta > 0 ? '+' : '−'}$deltaAbsLabel'),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n?.actionCancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(l10n?.quickAddSave ?? 'Save'),
        ),
      ],
    );
  }
}
