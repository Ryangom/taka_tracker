import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import 'account_form_sheet.dart';

/// Account detail: balance summary, reconciliation dialog and history.
class AccountLedgerScreen extends ConsumerWidget {
  const AccountLedgerScreen({super.key, required this.accountId});

  final String accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountViewsProvider).asData?.value ??
        const <AccountView>[];
    AccountView? account;
    for (final a in accounts) {
      if (a.id == accountId) account = a;
    }
    if (account == null) {
      return const Scaffold(
        body: EmptyStateView(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Account not found',
          message: 'It may have been archived.',
        ),
      );
    }
    final acc = account;
    final txns = (ref.watch(txnViewsProvider).asData?.value ?? const <TxnView>[])
        .where((t) => t.accountFrom == acc.name || t.accountTo == acc.name)
        .toList();
    const calc = AccountCalculator();
    final balance = calc.currentBalance(acc, txns);

    return Scaffold(
      appBar: AppBar(
        title: Text(acc.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Edit account',
            onPressed: () => showAppBottomSheet<void>(
              context: context,
              builder: (_) => AccountFormSheet(editing: acc),
            ),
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
                            color: AppIcons.colorForAccountType(acc.type),
                            size: 38,
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Current Balance',
                                  style: TextStyle(fontSize: 12),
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
                      OutlinedButton.icon(
                        onPressed: () => _reconcile(context, ref, acc, balance),
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('Reconcile'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SectionHeader(title: 'History (${txns.length})'),
            if (txns.isEmpty)
              const EmptyStateView(
                icon: Icons.receipt_long_outlined,
                title: 'No transactions',
                message: 'This account has no activity yet.',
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
                  subtitle: Text(t.category),
                  trailing: TxnAmountText(txn: t),
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _reconcile(
    BuildContext context,
    WidgetRef ref,
    AccountView account,
    int currentBalance,
  ) async {
    final controller = TextEditingController();
    final actual = await showDialog<int?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reconcile balance'),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            prefixText: '৳ ',
            labelText: 'Actual balance',
            hintText: 'Current: ${MoneyFormat.decimal(currentBalance)}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = AmountParser.tryParsePaisa(controller.text);
              Navigator.of(ctx).pop(v);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (actual == null || !context.mounted) return;
    final delta = actual - currentBalance;
    if (delta == 0) return;
    // Record an adjustment transaction so the ledger balances to actual.
    await ref.read(databaseProvider).transactionsDao.upsert(
          date: DateTime.now().toUtc(),
          type: delta > 0 ? 'income' : 'expense',
          category: 'Other',
          accountFrom: account.name,
          amount: delta.abs(),
          description: 'Balance adjustment',
        );
  }
}