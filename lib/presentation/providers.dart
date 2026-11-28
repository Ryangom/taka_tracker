import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/database/database.dart';
import '../data/onesync/sync_merger.dart';
import '../data/supabase/auth_service.dart';
import '../data/supabase/supabase_sync_service.dart';
import '../domain/calculators/account_calculator.dart';
import '../domain/calculators/budget_calculator.dart';
import '../domain/calculators/dashboard_calculator.dart';
import '../domain/calculators/loan_calculator.dart';
import '../domain/calculators/money_format.dart';
import '../domain/calculators/monthly_calculator.dart';
import '../domain/calculators/recurring_calculator.dart';
import '../domain/entities/entities.dart';

/// Supabase client singleton initialized in `main()`.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

/// Authentication service (sign up, sign in, sign out).
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(ref.watch(supabaseClientProvider));
});

/// Streams Supabase auth state transitions.
final authStateProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(authServiceProvider).onAuthStateChange;
});

/// Current authenticated Supabase user, or null when signed out.
final currentUserProvider = Provider<User?>((ref) {
  final authEvent = ref.watch(authStateProvider).asData?.value;
  return authEvent?.session?.user ??
      ref.watch(authServiceProvider).currentUser;
});

/// Local-first SQLite database (single source of truth at runtime).
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Mutable privacy-mode state. Toggling this masks every [MoneyText].
class PrivacyModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  void set(bool value) => state = value;
}

final privacyModeNotifierProvider =
    NotifierProvider<PrivacyModeNotifier, bool>(PrivacyModeNotifier.new);

/// Reactive privacy mode. When `true`, every [MoneyText] masks its value as
/// `৳ ••••••`. Rewired to the settings notifier in Phase 4; defaults to off.
final privacyModeProvider = Provider<bool>(
  (ref) => ref.watch(privacyModeNotifierProvider),
);

/// Active number grouping (`en_IN` South-Asian vs `en_US` western). Rewired to
/// the settings notifier in Phase 4; defaults to South-Asian grouping.
final numberGroupingProvider = Provider<String>((ref) => 'en_IN');

/// Bidirectional Drift <-> Supabase Postgres sync engine.
final supabaseSyncServiceProvider = Provider<SupabaseSyncService>((ref) {
  return SupabaseSyncService(
    ref.watch(databaseProvider),
    ref.watch(supabaseClientProvider),
  );
});

class SyncUiState {
  const SyncUiState({
    this.isSyncing = false,
    this.lastResult,
    this.lastSyncedAt,
  });

  final bool isSyncing;
  final SyncRoundResult? lastResult;
  final DateTime? lastSyncedAt;

  SyncUiState copyWith({
    bool? isSyncing,
    SyncRoundResult? lastResult,
    DateTime? lastSyncedAt,
  }) {
    return SyncUiState(
      isSyncing: isSyncing ?? this.isSyncing,
      lastResult: lastResult ?? this.lastResult,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

class SyncController extends Notifier<SyncUiState> {
  String? _lastAutoSyncedUserId;

  @override
  SyncUiState build() => const SyncUiState();

  /// Triggers a one-time automatic sync when a user signs in or launches the
  /// app with an active session.
  void ensureInitialSync(String userId) {
    if (_lastAutoSyncedUserId == userId) return;
    _lastAutoSyncedUserId = userId;
    unawaited(syncNow());
  }

  Future<SyncRoundResult> syncNow() async {
    if (state.isSyncing) {
      return state.lastResult ??
          const SyncRoundResult(
            rowsPushed: 0,
            rowsPulled: 0,
            conflicts: 0,
            ok: true,
            message: 'Sync already in progress.',
          );
    }
    state = state.copyWith(isSyncing: true);
    try {
      final result = await ref.read(supabaseSyncServiceProvider).syncNow();
      state = SyncUiState(
        isSyncing: false,
        lastResult: result,
        lastSyncedAt: result.ok ? DateTime.now() : state.lastSyncedAt,
      );
      return result;
    } catch (e) {
      final failed = SyncRoundResult(
        rowsPushed: 0,
        rowsPulled: 0,
        conflicts: 0,
        ok: false,
        message: 'Sync failed: $e',
      );
      state = SyncUiState(
        isSyncing: false,
        lastResult: failed,
        lastSyncedAt: state.lastSyncedAt,
      );
      return failed;
    }
  }

  /// Clears local user rows and signs out so another account on the same device
  /// starts cleanly with its own cloud data.
  Future<void> signOut() async {
    _lastAutoSyncedUserId = null;
    await ref.read(databaseProvider).clearAllUserData();
    await ref.read(authServiceProvider).signOut();
    state = const SyncUiState();
  }
}

final syncControllerProvider =
    NotifierProvider<SyncController, SyncUiState>(SyncController.new);

/// Streams the active transactions into a list of [TxnView].
final txnViewsProvider = StreamProvider<List<TxnView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.transactionsDao.watchActive()) {
    yield list
        .map(
          (t) => TxnView(
            id: t.id,
            date: t.date,
            type: TransactionType.fromName(t.type),
            category: t.category,
            accountFrom: t.accountFrom,
            amount: t.amount,
            description: t.description,
            accountTo: t.accountTo,
            linkedTo: t.linkedTo,
            notes: t.notes,
          ),
        )
        .toList();
  }
});

final accountViewsProvider = StreamProvider<List<AccountView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.accountsDao.watchActive()) {
    yield list
        .map(
          (a) => AccountView(
            id: a.id,
            name: a.name,
            type: AccountType.fromName(a.type),
            openingBalance: a.openingBalance,
            creditLimit: a.creditLimit,
            billingDay: a.billingDay,
            dueDay: a.dueDay,
          ),
        )
        .toList();
  }
});

final loanViewsProvider = StreamProvider<List<LoanView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.loansDao.watchActive()) {
    yield list
        .map(
          (l) => LoanView(
            id: l.id,
            name: l.name,
            monthlyEmi: l.monthlyEmi,
            firstDueDate: l.firstDueDate,
            installmentsRemainingAtStart: l.installmentsRemainingAtStart,
          ),
        )
        .toList();
  }
});

final savingsViewsProvider =
    StreamProvider<List<SavingsGoalView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.savingsDao.watchActive()) {
    yield list
        .map(
          (g) => SavingsGoalView(
            id: g.id,
            name: g.name,
            target: g.target,
            openingSaved: g.openingSaved,
            targetDate: g.targetDate,
          ),
        )
        .toList();
  }
});

final budgetViewsProvider = StreamProvider<List<BudgetLineView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.budgetDao.watchActive()) {
    yield list
        .map(
          (b) => BudgetLineView(
            id: b.id,
            category: b.category,
            monthlyBudget: b.monthlyBudget,
          ),
        )
        .toList();
  }
});

final categoryViewsProvider = StreamProvider<List<CategoryView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.categoriesDao.watchActive()) {
    yield list.map(_categoryView).toList();
  }
});

final recurringViewsProvider =
    StreamProvider<List<RecurringRuleView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.recurringDao.watchActive()) {
    yield list.map(_recurringView).toList();
  }
});

CategoryView _categoryView(Category c) => CategoryView(
      id: c.id,
      name: c.name,
      kind: CategoryKind.fromName(c.kind),
      iconKey: c.iconKey,
      colorValue: c.colorValue,
      sortOrder: c.sortOrder,
      isSystem: c.isSystem,
    );

RecurringRuleView _recurringView(RecurringRule r) => RecurringRuleView(
      id: r.id,
      title: r.title,
      type: TransactionType.fromName(r.type),
      category: r.category,
      accountFrom: r.accountFrom,
      amount: r.amount,
      frequency: RecurringFrequency.fromName(r.frequency),
      dayOfMonth: r.dayOfMonth,
      nextDueDate: r.nextDueDate,
      autoLog: r.autoLog,
      notes: r.notes,
    );

/// The currently selected month for Activity/Budget/Reports (first day).
class SelectedMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void set(DateTime month) => state = DateTime(month.year, month.month, 1);
}

final selectedMonthProvider =
    NotifierProvider<SelectedMonthNotifier, DateTime>(
  SelectedMonthNotifier.new,
);

/// App settings loaded from the local key-value store.
final appSettingsProvider = FutureProvider<AppSettings>((ref) async {
  final db = ref.watch(databaseProvider);
  final now = DateTime.now().toUtc();
  final tracking =
      await db.settingsDao.getDate('trackingStartDate') ?? DateTime.utc(now.year, now.month, now.day);
  final firstMonthStr = await db.settingsDao.get('firstMonthShown');
  final firstMonth = firstMonthStr != null
      ? (DateTime.tryParse(firstMonthStr)?.toUtc() ??
          DateTime.utc(now.year, now.month, 1))
      : DateTime.utc(now.year, now.month, 1);
  return AppSettings(
    trackingStartDate: tracking,
    firstMonthShown: firstMonth,
    currency: await db.settingsDao.get('currency') ?? 'BDT',
    numberGrouping: await db.settingsDao.get('numberGrouping') ?? 'en_IN',
    emiReminderLeadDays:
        await db.settingsDao.getInt('emiReminderLeadDays', defaultValue: 3),
  );
});

/// Per-account computed balances and credit-card metrics.
class AccountBalance {
  const AccountBalance({
    required this.account,
    required this.balance,
    required this.cardOwed,
    required this.utilization,
    required this.availableCredit,
  });

  final AccountView account;
  final int balance;
  final int cardOwed;
  final double? utilization;
  final int? availableCredit;
}

final accountBalancesProvider =
    FutureProvider.autoDispose<List<AccountBalance>>((ref) async {
  final accounts = await ref.watch(accountViewsProvider.future);
  final txns = await ref.watch(txnViewsProvider.future);
  const calc = AccountCalculator();
  return accounts.map((a) {
    final bal = calc.currentBalance(a, txns);
    return AccountBalance(
      account: a,
      balance: bal,
      cardOwed: calc.cardOwed(a, txns),
      utilization: calc.creditUtilization(a, txns),
      availableCredit: calc.availableCredit(a, txns),
    );
  }).toList();
});

/// A loan with its computed progress for the Plan/Loans tab and Home strip.
class LoanProgress {
  const LoanProgress({
    required this.loan,
    required this.paid,
    required this.left,
    required this.outstanding,
    required this.nextDue,
    required this.finalDue,
    required this.status,
  });

  final LoanView loan;
  final int paid;
  final int left;
  final int outstanding;
  final DateTime? nextDue;
  final DateTime finalDue;
  final LoanStatus status;
}

final upcomingLoansProvider =
    FutureProvider.autoDispose<List<LoanProgress>>((ref) async {
  final loans = await ref.watch(loanViewsProvider.future);
  final txns = await ref.watch(txnViewsProvider.future);
  final settings = await ref.watch(appSettingsProvider.future);
  const calc = LoanCalculator();
  final today = DateTime.now().toUtc();
  return loans.map((l) {
    final paid = calc.paid(l, txns, settings.trackingStartDate);
    final left = calc.left(paid, l);
    final next = calc.nextDue(l, paid);
    return LoanProgress(
      loan: l,
      paid: paid,
      left: left,
      outstanding: calc.outstanding(l, left),
      nextDue: next,
      finalDue: calc.finalDue(l),
      status: calc.status(next, today),
    );
  }).toList();
});

/// A budget line with its computed spend/status for the selected month.
class BudgetWatchItem {
  const BudgetWatchItem({
    required this.line,
    required this.spent,
    required this.status,
    required this.pctUsed,
  });

  final BudgetLineView line;
  final int spent;
  final BudgetStatus status;
  final double pctUsed;
}

final budgetWatchProvider =
    FutureProvider.autoDispose<List<BudgetWatchItem>>((ref) async {
  final lines = await ref.watch(budgetViewsProvider.future);
  final txns = await ref.watch(txnViewsProvider.future);
  final month = ref.watch(selectedMonthProvider);
  final monthTxns = _txnsInMonth(txns, month);
  const calc = BudgetCalculator();
  return lines.map((line) {
    final spent = calc.spentFor(line.category, monthTxns);
    return BudgetWatchItem(
      line: line,
      spent: spent,
      status: calc.status(line, spent),
      pctUsed: calc.pctUsed(line, spent),
    );
  }).toList();
});

/// Monthly cash-flow summary for the selected month.
class MonthlySummary {
  const MonthlySummary({
    required this.income,
    required this.expenses,
    required this.debtPaid,
    required this.savedNet,
    required this.netCashFlow,
    required this.savingsRatePerMille,
  });

  final int income;
  final int expenses;
  final int debtPaid;
  final int savedNet;
  final int netCashFlow;
  final int savingsRatePerMille;
}

final monthlySummaryProvider =
    FutureProvider.autoDispose<MonthlySummary>((ref) async {
  final txns = await ref.watch(txnViewsProvider.future);
  final month = ref.watch(selectedMonthProvider);
  final monthTxns = _txnsInMonth(txns, month);
  const calc = MonthlyCalculator();
  return MonthlySummary(
    income: calc.income(monthTxns),
    expenses: calc.expenses(monthTxns),
    debtPaid: calc.debtPaid(monthTxns),
    savedNet: calc.savedNet(monthTxns),
    netCashFlow: calc.netCashFlow(monthTxns),
    savingsRatePerMille: calc.savingsRatePerMille(monthTxns),
  );
});

/// Recurring rules that are due now or overdue.
final dueRecurringProvider =
    FutureProvider.autoDispose<List<RecurringRuleView>>((ref) async {
  final rules = await ref.watch(recurringViewsProvider.future);
  const calc = RecurringCalculator();
  return calc.dueRules(rules, DateTime.now().toUtc());
});

/// Safe-to-spend for today (cash − card owed − 30d EMIs − 30d recurring bills).
final safeToSpendProvider =
    FutureProvider.autoDispose<int>((ref) async {
  final accounts = await ref.watch(accountViewsProvider.future);
  final loans = await ref.watch(loanViewsProvider.future);
  final recurring = await ref.watch(recurringViewsProvider.future);
  final txns = await ref.watch(txnViewsProvider.future);
  final settings = await ref.watch(appSettingsProvider.future);
  const calc = DashboardCalculator();
  return calc.safeToSpend(
    accounts: accounts,
    loans: loans,
    recurringRules: recurring,
    txns: txns,
    trackingStart: settings.trackingStartDate,
    today: DateTime.now().toUtc(),
  );
});

/// Filters the transaction list. [month] null = all time.
class TransactionFilter {
  const TransactionFilter({
    this.month,
    this.query = '',
    this.types = const {},
    this.accountName,
    this.category,
  });

  final DateTime? month;
  final String query;
  final Set<TransactionType> types;
  final String? accountName;
  final String? category;

  TransactionFilter copyWith({
    DateTime? month,
    bool clearMonth = false,
    String? query,
    Set<TransactionType>? types,
    String? accountName,
    bool clearAccount = false,
    String? category,
    bool clearCategory = false,
  }) {
    return TransactionFilter(
      month: clearMonth ? null : (month ?? this.month),
      query: query ?? this.query,
      types: types ?? this.types,
      accountName: clearAccount ? null : (accountName ?? this.accountName),
      category: clearCategory ? null : (category ?? this.category),
    );
  }

  bool get isActive =>
      month != null ||
      query.isNotEmpty ||
      types.isNotEmpty ||
      accountName != null ||
      category != null;
}

class TransactionFilterNotifier extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() => const TransactionFilter();

  void set(TransactionFilter filter) => state = filter;
}

final transactionFilterProvider =
    NotifierProvider<TransactionFilterNotifier, TransactionFilter>(
  TransactionFilterNotifier.new,
);

/// Transactions after applying the active [TransactionFilter].
final filteredTxnsProvider =
    Provider<AsyncValue<List<TxnView>>>((ref) {
  final all = ref.watch(txnViewsProvider);
  final filter = ref.watch(transactionFilterProvider);
  return all.whenData((list) {
    final q = filter.query.trim().toLowerCase();
    return list.where((t) {
      if (filter.month != null) {
        final local = t.date.toLocal();
        if (local.year != filter.month!.year ||
            local.month != filter.month!.month) {
          return false;
        }
      }
      if (filter.types.isNotEmpty && !filter.types.contains(t.type)) {
        return false;
      }
      if (filter.accountName != null &&
          t.accountFrom != filter.accountName &&
          t.accountTo != filter.accountName) {
        return false;
      }
      if (filter.category != null && t.category != filter.category) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = '${t.description} ${t.category} ${t.notes ?? ''}'
            .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  });
});

/// Filters [txns] to the calendar month containing [month] (first-of-month).
List<TxnView> _txnsInMonth(Iterable<TxnView> txns, DateTime month) {
  final start = DateTime.utc(month.year, month.month, 1);
  final end = DateTime.utc(month.year, month.month + 1, 1);
  return txns
      .where((t) => !t.date.toUtc().isBefore(start) && t.date.toUtc().isBefore(end))
      .toList();
}

/// Convenience: combined snapshot for the dashboard. Re-computed when any
/// upstream stream emits.
final dashboardSnapshotProvider =
    FutureProvider.autoDispose<DashboardSnapshot>((ref) async {
  final txns = await ref.watch(txnViewsProvider.future);
  final accounts = await ref.watch(accountViewsProvider.future);
  final loans = await ref.watch(loanViewsProvider.future);
  final goals = await ref.watch(savingsViewsProvider.future);

  const calc = DashboardCalculator();
  final db = ref.watch(databaseProvider);
  final now = DateTime.now().toUtc();
  final tracking = await db.settingsDao.getDate('trackingStartDate') ??
      DateTime.utc(now.year, now.month, now.day);

  return DashboardSnapshot(
    cashAndBank: calc.cashAndBank(accounts, txns),
    cardOwed: calc.totalCardOwed(accounts, txns),
    emiOutstanding: calc.totalEmiOutstanding(loans, txns, tracking),
    totalSavings: calc.totalSavings(goals, txns),
    netPosition: calc.netPosition(
      accounts: accounts,
      goals: goals,
      loans: loans,
      txns: txns,
      trackingStart: tracking,
    ),
  );
});

class DashboardSnapshot {
  const DashboardSnapshot({
    required this.cashAndBank,
    required this.cardOwed,
    required this.emiOutstanding,
    required this.totalSavings,
    required this.netPosition,
  });

  final int cashAndBank;
  final int cardOwed;
  final int emiOutstanding;
  final int totalSavings;
  final int netPosition;

  String get cashAndBankDisplay => MoneyFormat.takaWhole(cashAndBank);
  String get cardOwedDisplay => MoneyFormat.takaWhole(cardOwed);
  String get emiOutstandingDisplay => MoneyFormat.takaWhole(emiOutstanding);
  String get totalSavingsDisplay => MoneyFormat.takaWhole(totalSavings);
  String get netPositionDisplay => MoneyFormat.takaWhole(netPosition);
}
