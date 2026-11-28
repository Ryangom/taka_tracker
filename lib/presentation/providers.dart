import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/database/database.dart';
import '../data/onesync/sync_merger.dart';
import '../data/supabase/auth_service.dart';
import '../data/supabase/supabase_sync_service.dart';
import '../domain/calculators/dashboard_calculator.dart';
import '../domain/calculators/money_format.dart';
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
