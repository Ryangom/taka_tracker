import 'dart:async';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/database/database.dart';
import '../data/notifications/reminder_notification_service.dart';
import '../data/onesync/sync_merger.dart';
import '../data/security/app_lock_service.dart';
import '../data/supabase/auth_service.dart';
import '../data/supabase/supabase_sync_service.dart';
import '../data/supabase/sync_scheduler.dart';
import '../data/update/app_update_service.dart';
import '../domain/calculators/account_calculator.dart';
import '../domain/calculators/budget_calculator.dart';
import '../domain/calculators/dashboard_calculator.dart';
import '../domain/calculators/iou_calculator.dart';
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

/// Reactive key-value map of all local app settings.
final settingsMapProvider = StreamProvider<Map<String, String>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final map in db.settingsDao.watchAll()) {
    yield map;
  }
});

/// Reactive [ThemeMode] backed by the `'themeMode'` setting.
final themeModeProvider = Provider<ThemeMode>((ref) {
  final value = ref.watch(settingsMapProvider).asData?.value['themeMode'];
  switch (value) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
});

/// Active UI locale language code (`'en'` or `'bn'`), defaulting to `'en'`.
final localeCodeProvider = Provider<String>((ref) {
  return ref.watch(settingsMapProvider).asData?.value['localeCode'] ?? 'en';
});

/// Whether currency values render Bengali digits (`০–৯`).
final banglaDigitsProvider = Provider<bool>((ref) {
  final raw = ref.watch(settingsMapProvider).asData?.value['banglaDigits'];
  return raw == '1' || raw == 'true';
});

/// Whether the user opted into offline/local-only mode (no Supabase login).
final localOnlyModeProvider = Provider<bool>((ref) {
  final raw = ref.watch(settingsMapProvider).asData?.value['localOnlyMode'];
  return raw == '1' || raw == 'true';
});

/// Whether the first-run onboarding wizard has been completed on this device.
final onboardingCompletedProvider = Provider<bool>((ref) {
  final raw =
      ref.watch(settingsMapProvider).asData?.value['onboardingCompleted'];
  return raw == '1' || raw == 'true';
});

/// Whether background auto-sync is enabled (defaults to `true`).
final autoSyncEnabledProvider = Provider<bool>((ref) {
  final value =
      ref.watch(settingsMapProvider).asData?.value['autoSyncEnabled'];
  if (value == null) return true;
  return value == '1' || value == 'true';
});

/// Device-local PIN & biometric lock service.
final appLockServiceProvider = Provider<AppLockService>((ref) {
  return AppLockService();
});

/// Local notification service for upcoming EMI and credit card bill reminders.
final reminderNotificationServiceProvider =
    Provider<ReminderNotificationService>((ref) {
  return ReminderNotificationService();
});

/// Upcoming EMI, credit card, recurring bill, IOU due-date, budget, and to-do alerts.
final scheduledRemindersProvider =
    FutureProvider.autoDispose<List<ScheduledReminder>>((ref) async {
  final loans = await ref.watch(loanViewsProvider.future);
  final accounts = await ref.watch(accountViewsProvider.future);
  final txns = await ref.watch(txnViewsProvider.future);
  final recurring = await ref.watch(recurringViewsProvider.future);
  final ious = await ref.watch(iouViewsProvider.future);
  final budgets = await ref.watch(budgetWatchProvider.future);
  final todos = await ref.watch(todoViewsProvider.future);
  final settings = await ref.watch(appSettingsProvider.future);
  final grouping = ref.watch(numberGroupingProvider);
  final localeCode = ref.watch(localeCodeProvider);
  final banglaDigits = ref.watch(banglaDigitsProvider);
  return ReminderPlan.compute(
    loans: loans,
    accounts: accounts,
    txns: txns,
    recurringRules: recurring,
    ious: ious,
    budgetWatch: budgets,
    todos: todos,
    trackingStart: settings.trackingStartDate,
    leadDays: settings.emiReminderLeadDays,
    now: DateTime.now(),
    grouping: grouping,
    localeCode: localeCode,
    banglaDigits: banglaDigits,
  );
});

/// Whether App Lock is currently enabled on this device.
final appLockEnabledProvider = Provider<bool>((ref) {
  return ref.watch(settingsMapProvider).asData?.value['appLockEnabled'] == '1';
});

/// Mutable privacy-mode state. Toggling this masks every [MoneyText] and
/// persists the preference to [SettingsDao].
class PrivacyModeNotifier extends Notifier<bool> {
  @override
  bool build() {
    final raw = ref.watch(settingsMapProvider).asData?.value['privacyMode'];
    return raw == '1' || raw == 'true';
  }

  void toggle() => set(!state);

  void set(bool value) {
    state = value;
    unawaited(_persist(value));
  }

  Future<void> _persist(bool value) async {
    try {
      await ref
          .read(databaseProvider)
          .settingsDao
          .put('privacyMode', value ? '1' : '0');
    } catch (_) {
      // Ignore persistence failures when DB isn't mounted in standalone tests.
    }
  }
}

final privacyModeNotifierProvider =
    NotifierProvider<PrivacyModeNotifier, bool>(PrivacyModeNotifier.new);

/// Reactive privacy mode. When `true`, every [MoneyText] masks its value as
/// `৳ ••••••`.
final privacyModeProvider = Provider<bool>(
  (ref) => ref.watch(privacyModeNotifierProvider),
);

/// Active number grouping (`en_IN` South-Asian vs `en_US` western).
final numberGroupingProvider = Provider<String>((ref) {
  return ref.watch(settingsMapProvider).asData?.value['numberGrouping'] ??
      'en_IN';
});

/// Streams the count of local mutations waiting in the sync outbox.
final pendingOutboxCountProvider = StreamProvider<int>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final count in db.syncDao.watchPendingCount()) {
    yield count;
  }
});

/// Streams recent sync log entries (newest first).
final syncLogsProvider = StreamProvider<List<SyncLog>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final logs in db.syncDao.watchRecentLogs()) {
    yield logs;
  }
});

/// Bidirectional Drift <-> Supabase Postgres sync engine.
final supabaseSyncServiceProvider = Provider<SupabaseSyncService>((ref) {
  return SupabaseSyncService(
    ref.watch(databaseProvider),
    ref.watch(supabaseClientProvider),
  );
});

/// Connectivity-aware debounced background sync scheduler.
final syncSchedulerProvider = Provider<SyncScheduler>((ref) {
  final db = ref.watch(databaseProvider);
  final scheduler = SyncScheduler(
    onSync: () => ref.read(syncControllerProvider.notifier).syncNow(),
    getPendingCount: () => db.syncDao.pendingCount(),
    isAutoSyncEnabled: () => db.settingsDao.getBool(
      'autoSyncEnabled',
      defaultValue: true,
    ),
  );
  scheduler.start();
  ref.onDispose(scheduler.dispose);
  return scheduler;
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

  /// Schedules a debounced background sync via [SyncScheduler].
  void scheduleSync() {
    try {
      ref.read(syncSchedulerProvider).scheduleDebouncedSync();
    } catch (_) {
      // Safe no-op when scheduler dependencies are unavailable in tests.
    }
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
            accountFromId: t.accountFromId,
            accountToId: t.accountToId,
            linkedTo: t.linkedTo,
            notes: t.notes,
          ),
        )
        .toList();
  }
});

AccountView _mapAccountView(Account a, String? mainBankId) => AccountView(
      id: a.id,
      name: a.name,
      type: AccountType.fromName(a.type),
      openingBalance: a.openingBalance,
      creditLimit: a.creditLimit,
      billingDay: a.billingDay,
      dueDay: a.dueDay,
      isPrimary: !a.isArchived &&
          a.id == mainBankId &&
          AccountType.fromName(a.type) == AccountType.bank,
      isArchived: a.isArchived,
      includeInNetWorth: a.includeInNetWorth,
      notes: a.notes,
    );

/// Active (non-archived, non-deleted) accounts for pickers & daily screens.
final accountViewsProvider = StreamProvider<List<AccountView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  final mainBankId = ref.watch(mainBankAccountIdProvider);
  await for (final list in db.accountsDao.watchActive()) {
    final views = list.map((a) => _mapAccountView(a, mainBankId)).toList();
    yield const AccountCalculator().sortCanonical(views);
  }
});

/// All non-deleted accounts (including archived) for historical net worth and
/// archive management.
final allAccountViewsProvider =
    StreamProvider<List<AccountView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  final mainBankId = ref.watch(mainBankAccountIdProvider);
  await for (final list in db.accountsDao.watchNonDeleted()) {
    final views = list.map((a) => _mapAccountView(a, mainBankId)).toList();
    yield const AccountCalculator().sortCanonical(views);
  }
});

/// The id of the user's Main Bank Account (synced setting), or null.
final mainBankAccountIdProvider = Provider<String?>((ref) {
  final raw = ref.watch(settingsMapProvider).asData?.value;
  final id = raw?['mainBankAccountId']?.trim();
  return (id == null || id.isEmpty) ? null : id;
});

/// The Main Bank Account (active bank marked primary), or null when unset.
final mainBankAccountProvider = Provider<AccountView?>((ref) {
  final accounts = ref.watch(accountViewsProvider).asData?.value;
  if (accounts == null) return null;
  return const AccountCalculator().mainBankAccount(accounts);
});

final loanViewsProvider = StreamProvider<List<LoanView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.loansDao.watchActive()) {
    yield list
        .map(
          (l) => LoanView(
            id: l.id,
            name: l.name,
            type: l.type,
            monthlyEmi: l.monthlyEmi,
            firstDueDate: l.firstDueDate,
            installmentsRemainingAtStart: l.installmentsRemainingAtStart,
            notes: l.notes,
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

/// Streams all active (non-deleted) To-Do tasks.
final todoViewsProvider =
    StreamProvider<List<TodoTaskView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.todosDao.watchActive()) {
    yield list.map(_todoView).toList();
  }
});

TodoTaskView _todoView(TodoTask t) => TodoTaskView(
      id: t.id,
      title: t.title,
      notes: t.notes,
      dueDate: t.dueDate,
      dueTimeMinutes: t.dueTimeMinutes,
      priority: TodoPriority.fromName(t.priority),
      isDone: t.isDone,
      completedAt: t.completedAt,
      sortOrder: t.sortOrder,
    );

/// Streams all active (non-deleted) Pabo / Dibo (IOU) entries with payments.
final iouViewsProvider = StreamProvider<List<IouView>>((ref) async* {
  final db = ref.watch(databaseProvider);
  await for (final list in db.iousDao.watchActiveWithPayments()) {
    yield list
        .map(
          (entry) => IouView(
            id: entry.iou.id,
            direction: IouDirection.fromName(entry.iou.direction),
            personName: entry.iou.personName,
            amount: entry.iou.amount,
            givenDate: entry.iou.givenDate,
            dueDate: entry.iou.dueDate,
            isPaid: entry.iou.isPaid,
            paidDate: entry.iou.paidDate,
            notes: entry.iou.notes,
            payments: [
              for (final p in entry.payments)
                IouPaymentView(
                  id: p.id,
                  iouId: p.iouId,
                  amount: p.amount,
                  paidDate: p.paidDate,
                  notes: p.notes,
                ),
            ],
          ),
        )
        .toList();
  }
});

/// Aggregated totals for the Pabo / Dibo ledger.
class IouSummary {
  const IouSummary({
    required this.totalPabo,
    required this.totalDibo,
    required this.net,
    required this.openCount,
    required this.paidCount,
    this.partialCount = 0,
  });

  final int totalPabo;
  final int totalDibo;
  final int net;
  final int openCount;
  final int paidCount;
  final int partialCount;
}

final iouSummaryProvider = Provider<AsyncValue<IouSummary>>((ref) {
  final iousAsync = ref.watch(iouViewsProvider);
  const calc = IouCalculator();
  return iousAsync.whenData(
    (list) => IouSummary(
      totalPabo: calc.totalPabo(list),
      totalDibo: calc.totalDibo(list),
      net: calc.netPaboDibo(list),
      openCount: calc.openCount(list),
      paidCount: calc.paidCount(list),
      partialCount: calc.partialCount(list),
    ),
  );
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
      accountFromId: r.accountFromId,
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

/// App settings loaded reactively from the local key-value store.
final appSettingsProvider = FutureProvider<AppSettings>((ref) async {
  final map = await ref.watch(settingsMapProvider.future);
  final now = DateTime.now().toUtc();
  final trackingStr = map['trackingStartDate'];
  final tracking = trackingStr != null
      ? (DateTime.tryParse(trackingStr)?.toUtc() ??
          DateTime.utc(now.year, now.month, now.day))
      : DateTime.utc(now.year, now.month, now.day);
  final firstMonthStr = map['firstMonthShown'];
  final firstMonth = firstMonthStr != null
      ? (DateTime.tryParse(firstMonthStr)?.toUtc() ??
          DateTime.utc(now.year, now.month, 1))
      : DateTime.utc(now.year, now.month, 1);
  return AppSettings(
    trackingStartDate: tracking,
    firstMonthShown: firstMonth,
    currency: map['currency'] ?? 'BDT',
    numberGrouping: map['numberGrouping'] ?? 'en_IN',
    emiReminderLeadDays: int.tryParse(map['emiReminderLeadDays'] ?? '') ?? 3,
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
  final computed = const AccountCalculator().computeAll(accounts, txns);
  return [
    for (final a in accounts)
      AccountBalance(
        account: a,
        balance: computed[a.id]!.balance,
        cardOwed: computed[a.id]!.cardOwed,
        utilization: computed[a.id]!.utilization,
        availableCredit: computed[a.id]!.availableCredit,
      ),
  ];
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
  final list = loans.map((l) {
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

  int statusRank(LoanStatus s) {
    switch (s) {
      case LoanStatus.overdue:
        return 0;
      case LoanStatus.dueSoon:
        return 1;
      case LoanStatus.onTrack:
        return 2;
      case LoanStatus.cleared:
        return 3;
    }
  }

  list.sort((a, b) {
    final rankDiff = statusRank(a.status).compareTo(statusRank(b.status));
    if (rankDiff != 0) return rankDiff;
    if (a.nextDue != null && b.nextDue != null) {
      final dueDiff = a.nextDue!.compareTo(b.nextDue!);
      if (dueDiff != 0) return dueDiff;
    }
    return a.loan.name.toLowerCase().compareTo(b.loan.name.toLowerCase());
  });
  return list;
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
  final accounts = await ref.watch(allAccountViewsProvider.future);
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

/// Detailed Net Position & Safe-to-Spend breakdown for the dashboard explainer
/// sheet.
final dashboardBreakdownProvider =
    FutureProvider.autoDispose<DashboardBreakdown>((ref) async {
  final accounts = await ref.watch(allAccountViewsProvider.future);
  final goals = await ref.watch(savingsViewsProvider.future);
  final loans = await ref.watch(loanViewsProvider.future);
  final recurring = await ref.watch(recurringViewsProvider.future);
  final txns = await ref.watch(txnViewsProvider.future);
  final settings = await ref.watch(appSettingsProvider.future);
  const calc = DashboardCalculator();
  return calc.breakdown(
    accounts: accounts,
    goals: goals,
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
  final accounts = await ref.watch(allAccountViewsProvider.future);
  final loans = await ref.watch(loanViewsProvider.future);
  final goals = await ref.watch(savingsViewsProvider.future);

  const calc = DashboardCalculator();
  final settings = await ref.watch(appSettingsProvider.future);
  final tracking = settings.trackingStartDate;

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

/// Checks GitHub Releases for newer APK builds and launches Android's installer.
final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService();
});

/// Installed app version read from Android's PackageManager (null off Android).
final installedAppVersionProvider = FutureProvider<AppVersion?>((ref) {
  return ref.watch(appUpdateServiceProvider).getInstalledVersion();
});

class AppUpdateState {
  const AppUpdateState({
    this.isChecking = false,
    this.lastResult,
    this.hasAutoCheckedThisSession = false,
  });

  final bool isChecking;
  final UpdateCheckResult? lastResult;
  final bool hasAutoCheckedThisSession;

  AppUpdateState copyWith({
    bool? isChecking,
    UpdateCheckResult? lastResult,
    bool? hasAutoCheckedThisSession,
  }) {
    return AppUpdateState(
      isChecking: isChecking ?? this.isChecking,
      lastResult: lastResult ?? this.lastResult,
      hasAutoCheckedThisSession:
          hasAutoCheckedThisSession ?? this.hasAutoCheckedThisSession,
    );
  }
}

class AppUpdateController extends Notifier<AppUpdateState> {
  static const _lastCheckKey = 'lastUpdateCheckAt';
  static const _dismissedTagKey = 'dismissedUpdateTag';

  @override
  AppUpdateState build() => const AppUpdateState();

  /// Checks for updates. When [manual] is `false`, applies session deduplication,
  /// cooldown throttling, and dismissed-version suppression.
  Future<UpdateCheckResult> checkForUpdate({bool manual = false}) async {
    final service = ref.read(appUpdateServiceProvider);
    final settingsDao = ref.read(databaseProvider).settingsDao;

    if (!manual) {
      if (state.hasAutoCheckedThisSession) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          installedVersion: state.lastResult?.installedVersion,
        );
      }
      if (!service.isSupported) {
        state = state.copyWith(hasAutoCheckedThisSession: true);
        return const UpdateCheckResult(status: UpdateCheckStatus.unsupported);
      }
      try {
        final lastCheck = await settingsDao.getDate(_lastCheckKey);
        if (lastCheck != null) {
          final elapsed = service.now().toUtc().difference(lastCheck);
          if (!elapsed.isNegative && elapsed < service.autoCheckCooldown) {
            state = state.copyWith(hasAutoCheckedThisSession: true);
            return UpdateCheckResult(
              status: UpdateCheckStatus.upToDate,
              installedVersion: state.lastResult?.installedVersion,
            );
          }
        }
      } catch (_) {
        // Proceed if local settings lookup fails.
      }
      state = state.copyWith(hasAutoCheckedThisSession: true);
    }

    if (state.isChecking) {
      return state.lastResult ??
          const UpdateCheckResult(status: UpdateCheckStatus.upToDate);
    }

    state = state.copyWith(isChecking: true);
    final result = await service.checkForUpdate();

    if (result.status == UpdateCheckStatus.upToDate ||
        result.status == UpdateCheckStatus.updateAvailable) {
      try {
        await settingsDao.putDate(
          _lastCheckKey,
          service.now(),
          queueOutbox: false,
        );
      } catch (_) {
        // Best-effort timestamp persistence.
      }
    }

    state = state.copyWith(
      isChecking: false,
      lastResult: result,
    );

    if (!manual &&
        result.status == UpdateCheckStatus.updateAvailable &&
        result.release != null) {
      try {
        final dismissedTag = await settingsDao.get(_dismissedTagKey);
        if (dismissedTag == result.release!.tagName) {
          final upToDate = UpdateCheckResult(
            status: UpdateCheckStatus.upToDate,
            installedVersion: result.installedVersion,
          );
          state = state.copyWith(lastResult: upToDate);
          return upToDate;
        }
      } catch (_) {
        // Ignore preference read errors.
      }
    }

    return result;
  }

  /// Remembers that the user skipped auto-prompts for [tagName] and clears
  /// any active `updateAvailable` state so UI surfaces update immediately.
  Future<void> dismissVersion(String tagName) async {
    try {
      await ref
          .read(databaseProvider)
          .settingsDao
          .put(_dismissedTagKey, tagName, queueOutbox: false);
    } catch (_) {
      // Ignore persistence errors.
    }
    state = state.copyWith(
      lastResult: UpdateCheckResult(
        status: UpdateCheckStatus.upToDate,
        installedVersion: state.lastResult?.installedVersion,
      ),
    );
  }

  /// Marks [tagName] as already installed so auto-prompts are suppressed and
  /// any active `updateAvailable` UI clears immediately.
  Future<void> markReleaseAlreadyInstalled(String tagName) =>
      dismissVersion(tagName);
}

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateState>(
  AppUpdateController.new,
);
