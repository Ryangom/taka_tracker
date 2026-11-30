import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/money_text.dart';
import '../../widgets/responsive_layout.dart';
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
    final allAccounts =
        ref.watch(allAccountViewsProvider).asData?.value ??
            const <AccountView>[];
    final txns =
        ref.watch(txnViewsProvider).asData?.value ?? const <TxnView>[];
    final archivedAccounts = allAccounts.where((a) => a.isArchived).toList();
    final archivedBalances = <AccountBalance>[];
    if (archivedAccounts.isNotEmpty) {
      final computed = const AccountCalculator().computeAll(allAccounts, txns);
      for (final a in archivedAccounts) {
        final stats = computed[a.id];
        if (stats != null) {
          archivedBalances.add(
            AccountBalance(
              account: a,
              balance: stats.balance,
              cardOwed: stats.cardOwed,
              utilization: stats.utilization,
              availableCredit: stats.availableCredit,
            ),
          );
        }
      }
    }

    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      appBar: AppBar(title: Text(l10n?.moreAccounts ?? 'Accounts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAppBottomSheet<void>(
          context: context,
          builder: (_) => const AccountFormSheet(),
        ),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n?.actionAdd ?? 'Add'),
      ),
      body: balances.when(
        data: (items) => _build(context, ref, items, archivedBalances),
        loading: () => ResponsiveCenter(
          maxWidth: 960,
          child: ListView(
            children: const [SkeletonCard(), SkeletonCard(), SkeletonCard()],
          ),
        ),
        error: (e, _) => ErrorStateView(message: 'Error: $e'),
      ),
    );
  }

  Widget _build(
    BuildContext context,
    WidgetRef ref,
    List<AccountBalance> items,
    List<AccountBalance> archivedBalances,
  ) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final assets = items
        .where((i) => !i.account.type.isCreditCard)
        .fold<int>(0, (s, i) => s + i.balance);
    final owed = items.fold<int>(0, (s, i) => s + i.cardOwed);

    final grouped = <AccountType, List<AccountBalance>>{};
    for (final it in items) {
      grouped.putIfAbsent(it.account.type, () => []).add(it);
    }
    // Fixed canonical section order regardless of DB ordering.
    final orderedGroups = [
      for (final t in const [
        AccountType.bank,
        AccountType.cash,
        AccountType.mobileWallet,
        AccountType.creditCard,
      ])
        if (grouped[t] != null) MapEntry(t, grouped[t]!),
    ];
    final defaultFrom = const AccountCalculator().defaultAccountFor(
      TransactionType.transfer,
      [for (final i in items) i.account],
    );

    return ResponsiveCenter(
      maxWidth: 960,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: _HeaderStat(
                      label: l10n?.accountsTotalAssets ?? 'Total Assets',
                      paisa: assets,
                      color: AppColors.green,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _HeaderStat(
                      label: l10n?.accountsCardOwed ?? 'Card Owed',
                      paisa: owed,
                      color: AppColors.red,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
              child: EmptyStateView(
                icon: Icons.account_balance_wallet_outlined,
                title: l10n?.accountsEmptyTitle ?? 'No accounts yet',
                message: l10n?.accountsEmptyMessage ??
                    'Add an account to start tracking money.',
                action: FilledButton.icon(
                  onPressed: () => showAppBottomSheet<void>(
                    context: context,
                    builder: (_) => const AccountFormSheet(),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(l10n?.accountsAddAccount ?? 'Add Account'),
                ),
              ),
            ),
          for (final entry in orderedGroups) ...[
            SectionHeader(title: AppIcons.labelForAccountType(entry.key)),
            ResponsiveGrid(
              phoneColumns: 1,
              tabletColumns: 2,
              desktopColumns: 2,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final it in entry.value)
                  _AccountCard(item: it, defaultFrom: defaultFrom?.name),
              ],
            ),
          ],
          if (archivedBalances.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ArchivedAccountsSection(items: archivedBalances),
          ],
        ],
      ),
    );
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
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: MoneyText(
            paisa: paisa,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
        ),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.item, this.defaultFrom});
  final AccountBalance item;
  final String? defaultFrom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final isCard = item.account.type.isCreditCard;
    final due = const AccountCalculator().nextCardDueDate(
      item.account,
      DateTime.now(),
    );
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => context.push('/accounts/${item.account.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TintedIconBadge(
                    icon: AppIcons.forAccountType(item.account.type),
                    color: AppIcons.colorForAccountType(item.account.type),
                    size: 38,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                item.account.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (item.account.isPrimary) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  l10n?.mainBadge ?? 'Main',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color:
                                        theme.colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (!item.account.includeInNetWorth) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.visibility_off_outlined,
                                  size: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  l10n?.accountsExcludedNetWorth ??
                                      'Excluded from Net Worth',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 0,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: MoneyText(
                        paisa: item.balance,
                        colorizeBySign: true,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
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
                            backgroundColor:
                                AppColors.red.withValues(alpha: 0.15),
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
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (item.availableCredit != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Available: ',
                              style: theme.textTheme.labelMedium,
                            ),
                            MoneyText(
                              paisa: item.availableCredit!,
                              style: theme.textTheme.labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      if (due != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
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
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () => showQuickAdd(
                      context,
                      prefill: QuickAddPrefill(
                        type: 'transfer',
                        accountFrom: defaultFrom,
                        accountTo: item.account.name,
                        amountPaisa: item.cardOwed > 0 ? item.cardOwed : null,
                      ),
                    ),
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: Text(l10n?.accountsPayBill ?? 'Pay Bill'),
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

class _ArchivedAccountsSection extends ConsumerWidget {
  const _ArchivedAccountsSection({required this.items});

  final List<AccountBalance> items;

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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Restored ${account.name}.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(
          Icons.archive_outlined,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        title: Text(
          '${l10n?.accountsArchivedSection ?? 'Archived Accounts'} (${items.length})',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          'Hidden from pickers; history preserved',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        children: [
          for (final item in items) ...[
            Divider(
              height: 1,
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
            ListTile(
              onTap: () => context.push('/accounts/${item.account.id}'),
              leading: TintedIconBadge(
                icon: AppIcons.forAccountType(item.account.type),
                color: theme.colorScheme.onSurfaceVariant,
                size: 36,
              ),
              title: Text(
                item.account.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Row(
                children: [
                  Flexible(
                    child: Text(
                      AppIcons.labelForAccountType(item.account.type),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const Text(' • '),
                  MoneyText(
                    paisa: item.balance,
                    colorizeBySign: true,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              trailing: OutlinedButton(
                onPressed: () => _restore(context, ref, item.account),
                child: Text(l10n?.accountsRestore ?? 'Restore'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}