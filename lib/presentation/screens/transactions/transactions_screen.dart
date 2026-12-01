import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/router.dart';
import '../../../app/theme.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/category_badge.dart';
import '../../widgets/money_text.dart';
import '../../widgets/month_selector_bar.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import '../quick_add/quick_add_sheet.dart';
import 'transaction_detail_sheet.dart';

/// Activity screen: month switcher, search, multi-facet filters, day-grouped
/// list with daily net totals, swipe-to-delete with undo and tap-to-edit.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _search = TextEditingController();
  bool _searchOpen = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(transactionFilterProvider);
    final filtered = ref.watch(filteredTxnsProvider);

    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.navActivity ?? 'Activity'),
        actions: [
          IconButton(
            icon:
                Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () {
              setState(() => _searchOpen = !_searchOpen);
              if (!_searchOpen) _search.clear();
              ref.read(transactionFilterProvider.notifier).set(
                    filter.copyWith(query: _searchOpen ? '' : _search.text),
                  );
            },
          ),
        ],
      ),
      body: ResponsiveCenter(
        maxWidth: 880,
        child: Column(
          children: [
            MonthSelectorBar(
              month: filter.month ?? ref.watch(selectedMonthProvider),
              allowAllTime: true,
              onChanged: (m) =>
                  ref.read(transactionFilterProvider.notifier).set(
                        filter.copyWith(month: m),
                      ),
              onAllTime: () => ref.read(transactionFilterProvider.notifier).set(
                    filter.copyWith(clearMonth: true),
                  ),
            ),
            if (_searchOpen)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: l10n?.txnSearchHint ??
                        'Search description, category, notes…',
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                  onChanged: (v) =>
                      ref.read(transactionFilterProvider.notifier).set(
                            filter.copyWith(query: v),
                          ),
                ),
              ),
            _FilterChips(filter: filter),
            Expanded(
              child: filtered.when(
                data: (list) => _buildList(context, list),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ErrorStateView(message: 'Error: $e'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<TxnView> list) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    if (list.isEmpty) {
      return EmptyStateView(
        icon: Icons.receipt_long_outlined,
        title: l10n?.txnNoTransactions ?? 'No transactions',
        message: l10n?.txnNoTransactionsHint ??
            'Tap + to add one, or adjust your filters.',
      );
    }
    final grouped = _groupByDay(list);
    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        _SummaryStrip(txns: list),
        for (final entry in grouped.entries) ...[
          _DayHeader(date: entry.key, txns: entry.value),
          for (final t in entry.value) _TxnRow(txn: t),
        ],
      ],
    );
  }

  Map<DateTime, List<TxnView>> _groupByDay(List<TxnView> list) {
    final map = <DateTime, List<TxnView>>{};
    for (final t in list) {
      final d = t.date.toLocal();
      final key = DateTime(d.year, d.month, d.day);
      map.putIfAbsent(key, () => []).add(t);
    }
    final keys = map.keys.toList()..sort((a, b) => b.compareTo(a));
    return {for (final k in keys) k: map[k]!};
  }
}

class _FilterChips extends ConsumerWidget {
  const _FilterChips({required this.filter});
  final TransactionFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final notifier = ref.read(transactionFilterProvider.notifier);
    final accountsAsync = ref.watch(accountViewsProvider);
    final categoriesAsync = ref.watch(categoryViewsProvider);
    final accounts = accountsAsync.asData?.value ?? const <AccountView>[];
    final categories = categoriesAsync.asData?.value ?? const <CategoryView>[];
    final accountLabel = l10n?.txnAccountFilter ?? 'Account';
    final categoryLabel = l10n?.txnCategoryFilter ?? 'Category';
    final children = <Widget>[
      for (final t in TransactionType.values)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            avatar: Icon(
              AppIcons.forTransactionType(t),
              size: 16,
              color: filter.types.contains(t)
                  ? theme.colorScheme.onSecondaryContainer
                  : AppIcons.colorForTransactionType(t),
            ),
            showCheckmark: false,
            label: Text(_typeLabel(t, l10n)),
            selected: filter.types.contains(t),
            onSelected: (sel) {
              final next = Set<TransactionType>.from(filter.types);
              sel ? next.add(t) : next.remove(t);
              notifier.set(filter.copyWith(types: next));
            },
          ),
        ),
      if (accounts.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            avatar: const Icon(Icons.account_balance_wallet_outlined, size: 16),
            showCheckmark: false,
            label: Text(
              filter.accountName != null
                  ? '$accountLabel: ${filter.accountName!}'
                  : accountLabel,
            ),
            selected: filter.accountName != null,
            onSelected: (_) => _showAccountPicker(
              context,
              accounts,
              notifier,
              filter,
            ),
          ),
        ),
      if (categories.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            avatar: const Icon(Icons.category_outlined, size: 16),
            showCheckmark: false,
            label: Text(
              filter.category != null
                  ? '$categoryLabel: ${filter.category!}'
                  : categoryLabel,
            ),
            selected: filter.category != null,
            onSelected: (_) => _showCategoryPicker(
              context,
              categories,
              notifier,
              filter,
            ),
          ),
        ),
      if (filter.isActive)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ActionChip(
            avatar: const Icon(Icons.clear_all_rounded, size: 16),
            label: Text(l10n?.actionClear ?? 'Clear'),
            onPressed: () => notifier.set(const TransactionFilter()),
          ),
        ),
    ];
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: children,
      ),
    );
  }

  static String _typeLabel(TransactionType t, AppLocalizations? l10n) {
    switch (t) {
      case TransactionType.income:
        return l10n?.typeIncome ?? 'Income';
      case TransactionType.expense:
        return l10n?.typeExpense ?? 'Expense';
      case TransactionType.transfer:
        return l10n?.typeTransfer ?? 'Transfer';
      case TransactionType.debtPayment:
        return l10n?.typeEmi ?? 'EMI';
      case TransactionType.savingsDeposit:
        return l10n?.txnSavingsPlus ?? 'Savings +';
      case TransactionType.savingsWithdrawal:
        return l10n?.txnSavingsMinus ?? 'Savings -';
      case TransactionType.balanceAdjustmentIn:
        return 'Adjustment (+)';
      case TransactionType.balanceAdjustmentOut:
        return 'Adjustment (−)';
    }
  }

  static void _showAccountPicker(
    BuildContext context,
    List<AccountView> accounts,
    TransactionFilterNotifier notifier,
    TransactionFilter filter,
  ) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        builder: (ctx) {
          final l10n =
              Localizations.of<AppLocalizations>(ctx, AppLocalizations);
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 20,
                    ),
                    title: Text(l10n?.txnAllAccounts ?? 'All accounts'),
                    selected: filter.accountName == null,
                    onTap: () {
                      notifier.set(filter.copyWith(clearAccount: true));
                      Navigator.pop(ctx);
                    },
                  ),
                  const Divider(height: 1),
                  for (final a in accounts)
                    ListTile(
                      leading: Icon(
                        AppIcons.forAccountType(a.type),
                        color: AppIcons.colorForAccountType(a.type),
                        size: 20,
                      ),
                      title: Text(a.name),
                      selected: filter.accountName == a.name,
                      onTap: () {
                        notifier.set(filter.copyWith(accountName: a.name));
                        Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static void _showCategoryPicker(
    BuildContext context,
    List<CategoryView> categories,
    TransactionFilterNotifier notifier,
    TransactionFilter filter,
  ) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        builder: (ctx) {
          final l10n =
              Localizations.of<AppLocalizations>(ctx, AppLocalizations);
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.category_outlined, size: 20),
                    title: Text(l10n?.txnAllCategories ?? 'All categories'),
                    selected: filter.category == null,
                    onTap: () {
                      notifier.set(filter.copyWith(clearCategory: true));
                      Navigator.pop(ctx);
                    },
                  ),
                  const Divider(height: 1),
                  for (final c in categories)
                    ListTile(
                      leading: CategoryBadge(
                        iconKey: c.iconKey,
                        colorValue: c.colorValue,
                        size: 28,
                      ),
                      title: Text(c.name),
                      selected: filter.category == c.name,
                      onTap: () {
                        notifier.set(filter.copyWith(category: c.name));
                        Navigator.pop(ctx);
                      },
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.txns});
  final List<TxnView> txns;

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final income = txns
        .where((t) => t.type == TransactionType.income)
        .fold<int>(0, (s, t) => s + t.amount);
    final expense = txns
        .where((t) => t.type == TransactionType.expense)
        .fold<int>(0, (s, t) => s + t.amount);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _Item(
                  label: l10n?.labelIn ?? 'In',
                  paisa: income,
                  color: AppColors.income,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _Item(
                  label: l10n?.labelOut ?? 'Out',
                  paisa: expense,
                  color: AppColors.expense,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _Item(
                  label: l10n?.iouNet ?? 'Net',
                  paisa: income - expense,
                  color: AppColors.teal,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.label, required this.paisa, required this.color});
  final String label;
  final int paisa;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        MoneyText(
          paisa: paisa,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date, required this.txns});
  final DateTime date;
  final List<TxnView> txns;

  String _label(BuildContext context, AppLocalizations? l10n) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    if (date == today) return l10n?.labelToday ?? 'Today';
    if (date == yesterday) return l10n?.labelYesterday ?? 'Yesterday';
    final localeCode = Localizations.maybeLocaleOf(context)?.languageCode;
    if (localeCode != null) {
      try {
        return DateFormat('d MMM yyyy', localeCode).format(date);
      } catch (_) {
        // Fall through to default English format if locale data is not loaded.
      }
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final net = txns.fold<int>(0, (s, t) {
      switch (t.type) {
        case TransactionType.income:
        case TransactionType.savingsWithdrawal:
          return s + t.amount;
        case TransactionType.expense:
        case TransactionType.debtPayment:
        case TransactionType.savingsDeposit:
          return s - t.amount;
        case TransactionType.transfer:
        case TransactionType.balanceAdjustmentIn:
        case TransactionType.balanceAdjustmentOut:
          return s;
      }
    });
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Text(
            _label(context, l10n),
            style: theme.textTheme.labelLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          MoneyText(
            paisa: net,
            showSign: true,
            colorizeBySign: true,
            style: theme.textTheme.labelMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _TxnRow extends ConsumerWidget {
  const _TxnRow({required this.txn});
  final TxnView txn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Dismissible(
      key: ValueKey(txn.id),
      direction: DismissDirection.horizontal,
      background: Container(
        color: theme.colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child:
            Icon(Icons.delete_outline_rounded, color: theme.colorScheme.error),
      ),
      secondaryBackground: Container(
        color: theme.colorScheme.tertiaryContainer,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Icon(Icons.copy_rounded),
      ),
      confirmDismiss: (direction) async {
        final db = ref.read(databaseProvider);
        if (direction == DismissDirection.endToStart) {
          await db.transactionsDao.softDelete(txn.id);
          if (context.mounted) {
            final l10n =
                Localizations.of<AppLocalizations>(context, AppLocalizations);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n?.txnDeleted ?? 'Transaction deleted'),
                action: SnackBarAction(
                  label: l10n?.actionUndo ?? 'Undo',
                  onPressed: () => unawaited(
                    db.transactionsDao.upsert(
                      id: txn.id,
                      date: txn.date,
                      type: txn.type.name,
                      category: txn.category,
                      accountFrom: txn.accountFrom,
                      amount: txn.amount,
                      description: txn.description,
                      accountTo: txn.accountTo,
                      linkedTo: txn.linkedTo,
                      notes: txn.notes,
                    ),
                  ),
                ),
              ),
            );
          }
          return true;
        }
        // Swipe right → duplicate via prefill.
        unawaited(
          showQuickAdd(
            context,
            prefill: QuickAddPrefill(
              type: txn.type.name,
              amountPaisa: txn.amount,
              accountFrom: txn.accountFrom,
              accountTo: txn.accountTo,
              linkedTo: txn.linkedTo,
              category: txn.category,
              date: txn.date,
            ),
          ),
        );
        return false;
      },
      child: ListTile(
        leading: CategoryBadge(
          iconKey: CategoryIconCatalog.keyForName(txn.category),
          colorValue: CategoryIconCatalog.colorForName(txn.category).toARGB32(),
        ),
        title: Text(
          txn.description.isEmpty ? txn.category : txn.description,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${txn.category} • ${txn.accountFrom}'
          '${txn.accountTo != null ? ' → ${txn.accountTo}' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: TxnAmountText(
          txn: txn,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        onTap: () => unawaited(
          showAppBottomSheet<void>(
            context: context,
            builder: (_) => TransactionDetailSheet(txn: txn),
          ),
        ),
      ),
    );
  }
}
