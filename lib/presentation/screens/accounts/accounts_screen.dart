import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/money_text.dart';
import '../../widgets/state_views.dart';
import '../../widgets/status_badge.dart';
import '../quick_add/quick_add_sheet.dart';
import 'account_form_sheet.dart';

/// Accounts & Cards: total assets vs card owed, grouped by type, with credit
/// utilization, available credit, due-day pill and one-tap Pay Bill.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balances = ref.watch(accountBalancesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Accounts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => const AccountFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add'),
      ),
      body: balances.when(
        data: (items) => _build(context, items),
        loading: () => ListView(
          children: const [SkeletonCard(), SkeletonCard(), SkeletonCard()],
        ),
        error: (e, _) => ErrorStateView(message: 'Error: $e'),
      ),
    );
  }

  Widget _build(BuildContext context, List<AccountBalance> items) {
    final assets = items
        .where((i) => !i.account.type.isCreditCard)
        .fold<int>(0, (s, i) => s + i.balance);
    final owed = items.fold<int>(0, (s, i) => s + i.cardOwed);

    final grouped = <AccountType, List<AccountBalance>>{};
    for (final it in items) {
      grouped.putIfAbsent(it.account.type, () => []).add(it);
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _HeaderStat(label: 'Total Assets', paisa: assets, color: AppColors.green),
                _HeaderStat(label: 'Card Owed', paisa: owed, color: AppColors.red),
              ],
            ),
          ),
        ),
        for (final entry in grouped.entries) ...[
          SectionHeader(title: _typeLabel(entry.key)),
          for (final it in entry.value) _AccountCard(item: it),
        ],
      ],
    );
  }

  String _typeLabel(AccountType t) {
    switch (t) {
      case AccountType.cash:
        return 'Cash';
      case AccountType.bank:
        return 'Bank';
      case AccountType.mobileWallet:
        return 'Mobile Wallet';
      case AccountType.creditCard:
        return 'Credit Cards';
    }
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({
    required this.label,
    required this.paisa,
    required this.color,
  });
  final String label;
  final int paisa;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),),
        const SizedBox(height: 4),
        MoneyText(paisa: paisa, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.item});
  final AccountBalance item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCard = item.account.type.isCreditCard;
    final due = const AccountCalculator().nextCardDueDate(
      item.account,
      DateTime.now(),
    );
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: InkWell(
        onTap: () => context.push('/accounts/${item.account.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(item.account.name,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),),
                  ),
                  MoneyText(
                    paisa: item.balance,
                    colorizeBySign: true,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ],
              ),
              if (isCard) ...[
                const SizedBox(height: 10),
                if (item.utilization != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: item.utilization!.clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: AppColors.red.withValues(alpha: 0.15),
                            color: item.utilization! > 0.8
                                ? AppColors.red
                                : (item.utilization! >= 0.5
                                    ? AppColors.amber
                                    : AppColors.green),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusBadge.utilization(item.utilization!),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Row(
                  children: [
                    if (item.availableCredit != null)
                      Expanded(
                        child: Text('Available: ',
                            style: theme.textTheme.labelMedium,),
                      ),
                    if (item.availableCredit != null)
                      MoneyText(
                        paisa: item.availableCredit!,
                        style: theme.textTheme.labelMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    const Spacer(),
                    if (due != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.amber.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Due ${DateFormat('d MMM').format(due)}',
                          style: const TextStyle(
                            color: AppColors.amber,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () => showQuickAdd(
                      context,
                      prefill: QuickAddPrefill(
                        type: 'transfer',
                        accountTo: item.account.name,
                        amountPaisa: item.cardOwed > 0 ? item.cardOwed : null,
                      ),
                    ),
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('Pay Bill'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}