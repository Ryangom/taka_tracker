import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/database.dart';
import '../onesync/sync_merger.dart';
import '../seed/seed_data.dart';

/// Bidirectional local-first sync engine between local Drift SQLite and
/// Supabase Postgres.
///
/// Uses [SyncMerger] (newest `updatedAt` wins, `deleted` tombstones persist)
/// across all synced tables. All remote reads/writes are scoped to the
/// authenticated user via `user_id` and enforced by Postgres RLS.
class SupabaseSyncService {
  SupabaseSyncService(this._db, this._client);

  final AppDatabase _db;
  final SupabaseClient _client;
  final SyncMerger _merger = const SyncMerger();

  bool _syncing = false;

  Future<SyncRoundResult> syncNow() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return const SyncRoundResult(
        rowsPushed: 0,
        rowsPulled: 0,
        conflicts: 0,
        ok: false,
        message: 'Not signed in.',
      );
    }
    if (_syncing) {
      return const SyncRoundResult(
        rowsPushed: 0,
        rowsPulled: 0,
        conflicts: 0,
        ok: true,
        message: 'Sync already in progress.',
      );
    }

    _syncing = true;
    try {
      final userId = user.id;

      // Ensure local DB belongs to this user; if a different user signed in,
      // clear stale local rows before syncing so accounts stay isolated.
      final localOwner = await _db.settingsDao.get('syncUserId');
      if (localOwner != null && localOwner.isNotEmpty && localOwner != userId) {
        await _db.clearAllUserData();
      }
      await _db.settingsDao.put('syncUserId', userId);

      // Ensure the user's profile row exists in Supabase (in case it was
      // cleared manually or created before the profile trigger existed).
      final fullName = (user.userMetadata?['full_name'] as String?)?.trim() ?? '';
      await _client.from('profiles').upsert(
        <String, dynamic>{
          'id': userId,
          'full_name': fullName,
          'email': user.email ?? '',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'id',
      );

      // Pull remote tables in parallel.
      final remoteFutures = await Future.wait<List<Map<String, dynamic>>>([
        _fetchTable('accounts'),
        _fetchTable('transactions'),
        _fetchTable('loans'),
        _fetchTable('savings_goals'),
        _fetchTable('budget_lines'),
      ]);

      final remoteAccounts = remoteFutures[0].map(_AccountRow.fromJson).toList();
      final remoteTxns = remoteFutures[1].map(_TxnRow.fromJson).toList();
      final remoteLoans = remoteFutures[2].map(_LoanRow.fromJson).toList();
      final remoteGoals = remoteFutures[3].map(_GoalRow.fromJson).toList();
      final remoteBudgets = remoteFutures[4].map(_BudgetRow.fromJson).toList();

      // If this is a brand-new user with no accounts in cloud or locally,
      // seed the default starter snapshot locally first so it gets pushed up.
      final existingLocalAccounts = await _db.accountsDao.allRows();
      if (existingLocalAccounts.isEmpty && remoteAccounts.isEmpty) {
        await seedIfEmpty(_db);
        await _db.settingsDao.put('syncUserId', userId);
      }

      // Read local rows (including tombstones).
      final localAccounts =
          (await _db.accountsDao.allRows()).map(_AccountRow.fromDrift).toList();
      final localTxns =
          (await _db.transactionsDao.allRows()).map(_TxnRow.fromDrift).toList();
      final localLoans =
          (await _db.loansDao.allRows()).map(_LoanRow.fromDrift).toList();
      final localGoals =
          (await _db.savingsDao.allRows()).map(_GoalRow.fromDrift).toList();
      final localBudgets =
          (await _db.budgetDao.allRows()).map(_BudgetRow.fromDrift).toList();

      // Compute conflicts & merged sets.
      final conflicts = _merger.conflictCount(localAccounts, remoteAccounts) +
          _merger.conflictCount(localTxns, remoteTxns) +
          _merger.conflictCount(localLoans, remoteLoans) +
          _merger.conflictCount(localGoals, remoteGoals) +
          _merger.conflictCount(localBudgets, remoteBudgets);

      final mergedAccounts = _merger.merge(localAccounts, remoteAccounts);
      final mergedTxns = _merger.merge(localTxns, remoteTxns);
      final mergedLoans = _merger.merge(localLoans, remoteLoans);
      final mergedGoals = _merger.merge(localGoals, remoteGoals);
      final mergedBudgets = _merger.merge(localBudgets, remoteBudgets);

      // Determine rows that need to be pulled into local Drift vs pushed up.
      final accountsToPull = _diffToApply(localAccounts, mergedAccounts);
      final txnsToPull = _diffToApply(localTxns, mergedTxns);
      final loansToPull = _diffToApply(localLoans, mergedLoans);
      final goalsToPull = _diffToApply(localGoals, mergedGoals);
      final budgetsToPull = _diffToApply(localBudgets, mergedBudgets);

      final accountsToPush = _diffToApply(remoteAccounts, mergedAccounts);
      final txnsToPush = _diffToApply(remoteTxns, mergedTxns);
      final loansToPush = _diffToApply(remoteLoans, mergedLoans);
      final goalsToPush = _diffToApply(remoteGoals, mergedGoals);
      final budgetsToPush = _diffToApply(remoteBudgets, mergedBudgets);

      // Apply pulled updates atomically to local Drift DB.
      await _db.transaction(() async {
        for (final a in accountsToPull) {
          await _db.into(_db.accounts).insertOnConflictUpdate(
                AccountsCompanion.insert(
                  id: a.id,
                  updatedAt: a.updatedAt,
                  deleted: Value(a.deleted),
                  name: a.name,
                  type: a.type,
                  openingBalance: a.openingBalance,
                  notes: Value(a.notes),
                ),
              );
        }
        for (final t in txnsToPull) {
          await _db.into(_db.transactions).insertOnConflictUpdate(
                TransactionsCompanion.insert(
                  id: t.id,
                  updatedAt: t.updatedAt,
                  deleted: Value(t.deleted),
                  date: t.date,
                  type: t.type,
                  category: t.category,
                  description: Value(t.description),
                  accountFrom: t.accountFrom,
                  amount: t.amount,
                  accountTo: Value(t.accountTo),
                  linkedTo: Value(t.linkedTo),
                  notes: Value(t.notes),
                ),
              );
        }
        for (final l in loansToPull) {
          await _db.into(_db.loans).insertOnConflictUpdate(
                LoansCompanion.insert(
                  id: l.id,
                  updatedAt: l.updatedAt,
                  deleted: Value(l.deleted),
                  name: l.name,
                  type: l.type,
                  monthlyEmi: l.monthlyEmi,
                  firstDueDate: l.firstDueDate,
                  installmentsRemainingAtStart: l.installmentsRemainingAtStart,
                  notes: Value(l.notes),
                ),
              );
        }
        for (final g in goalsToPull) {
          await _db.into(_db.savingsGoals).insertOnConflictUpdate(
                SavingsGoalsCompanion.insert(
                  id: g.id,
                  updatedAt: g.updatedAt,
                  deleted: Value(g.deleted),
                  name: g.name,
                  target: g.target,
                  openingSaved: Value(g.openingSaved),
                  targetDate: g.targetDate,
                  notes: Value(g.notes),
                ),
              );
        }
        for (final b in budgetsToPull) {
          await _db.into(_db.budgetLines).insertOnConflictUpdate(
                BudgetLinesCompanion.insert(
                  id: b.id,
                  updatedAt: b.updatedAt,
                  deleted: Value(b.deleted),
                  category: b.category,
                  monthlyBudget: b.monthlyBudget,
                ),
              );
        }
      });

      // Push local newer/missing rows up to Supabase Postgres.
      await _upsertTable(
        'accounts',
        accountsToPush.map((a) => a.toJson(userId)).toList(),
      );
      await _upsertTable(
        'transactions',
        txnsToPush.map((t) => t.toJson(userId)).toList(),
      );
      await _upsertTable(
        'loans',
        loansToPush.map((l) => l.toJson(userId)).toList(),
      );
      await _upsertTable(
        'savings_goals',
        goalsToPush.map((g) => g.toJson(userId)).toList(),
      );
      await _upsertTable(
        'budget_lines',
        budgetsToPush.map((b) => b.toJson(userId)).toList(),
      );

      final rowsPulled = accountsToPull.length +
          txnsToPull.length +
          loansToPull.length +
          goalsToPull.length +
          budgetsToPull.length;
      final rowsPushed = accountsToPush.length +
          txnsToPush.length +
          loansToPush.length +
          goalsToPush.length +
          budgetsToPush.length;

      final now = DateTime.now().toUtc();
      await _db.settingsDao.putDate('lastSyncAt', now);
      await _db.recordSyncLog(
        result: conflicts > 0 ? 'conflict' : 'ok',
        rowsPushed: rowsPushed,
        rowsPulled: rowsPulled,
        conflicts: conflicts,
        message: 'Synced with Supabase',
      );

      return SyncRoundResult(
        rowsPushed: rowsPushed,
        rowsPulled: rowsPulled,
        conflicts: conflicts,
        ok: true,
        message: 'Synced (↑$rowsPushed, ↓$rowsPulled)',
      );
    } catch (e) {
      try {
        await _db.recordSyncLog(
          result: 'error',
          rowsPushed: 0,
          rowsPulled: 0,
          conflicts: 0,
          message: e.toString(),
        );
      } catch (_) {
        // Ignore secondary local DB logging errors so sync always completes.
      }
      return SyncRoundResult(
        rowsPushed: 0,
        rowsPulled: 0,
        conflicts: 0,
        ok: false,
        message: 'Sync failed: $e',
      );
    } finally {
      _syncing = false;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchTable(String table) async {
    final rows = await _client.from(table).select();
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> _upsertTable(
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    await _client.from(table).upsert(rows, onConflict: 'user_id,id');
  }

  /// Returns items from [merged] that are missing in [baseline] or have a
  /// strictly newer `updatedAt` than the matching item in [baseline].
  List<T> _diffToApply<T extends VersionedRow>(
    List<T> baseline,
    List<T> merged,
  ) {
    final baseById = {for (final b in baseline) b.id: b};
    return merged.where((m) {
      final existing = baseById[m.id];
      if (existing == null) return true;
      return m.updatedAt.isAfter(existing.updatedAt);
    }).toList();
  }
}

class _AccountRow extends VersionedRow {
  const _AccountRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.name,
    required this.type,
    required this.openingBalance,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _AccountRow.fromDrift(Account a) => _AccountRow(
        id: a.id,
        updatedAt: a.updatedAt.toUtc(),
        deleted: a.deleted,
        name: a.name,
        type: a.type,
        openingBalance: a.openingBalance,
        notes: a.notes,
      );

  factory _AccountRow.fromJson(Map<String, dynamic> j) => _AccountRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        name: j['name'] as String,
        type: j['type'] as String,
        openingBalance: (j['opening_balance'] as num).toInt(),
        notes: j['notes'] as String?,
      );

  final String name;
  final String type;
  final int openingBalance;
  final String? notes;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'name': name,
        'type': type,
        'opening_balance': openingBalance,
        'notes': notes,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };
}

class _TxnRow extends VersionedRow {
  const _TxnRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.date,
    required this.type,
    required this.category,
    required this.description,
    required this.accountFrom,
    required this.amount,
    required this.accountTo,
    required this.linkedTo,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _TxnRow.fromDrift(Transaction t) => _TxnRow(
        id: t.id,
        updatedAt: t.updatedAt.toUtc(),
        deleted: t.deleted,
        date: t.date.toUtc(),
        type: t.type,
        category: t.category,
        description: t.description,
        accountFrom: t.accountFrom,
        amount: t.amount,
        accountTo: t.accountTo,
        linkedTo: t.linkedTo,
        notes: t.notes,
      );

  factory _TxnRow.fromJson(Map<String, dynamic> j) => _TxnRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        date: DateTime.parse(j['date'] as String).toUtc(),
        type: j['type'] as String,
        category: j['category'] as String,
        description: j['description'] as String? ?? '',
        accountFrom: j['account_from'] as String,
        amount: (j['amount'] as num).toInt(),
        accountTo: j['account_to'] as String?,
        linkedTo: j['linked_to'] as String?,
        notes: j['notes'] as String?,
      );

  final DateTime date;
  final String type;
  final String category;
  final String description;
  final String accountFrom;
  final int amount;
  final String? accountTo;
  final String? linkedTo;
  final String? notes;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'date': date.toUtc().toIso8601String(),
        'type': type,
        'category': category,
        'description': description,
        'account_from': accountFrom,
        'amount': amount,
        'account_to': accountTo,
        'linked_to': linkedTo,
        'notes': notes,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };
}

class _LoanRow extends VersionedRow {
  const _LoanRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.name,
    required this.type,
    required this.monthlyEmi,
    required this.firstDueDate,
    required this.installmentsRemainingAtStart,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _LoanRow.fromDrift(Loan l) => _LoanRow(
        id: l.id,
        updatedAt: l.updatedAt.toUtc(),
        deleted: l.deleted,
        name: l.name,
        type: l.type,
        monthlyEmi: l.monthlyEmi,
        firstDueDate: l.firstDueDate.toUtc(),
        installmentsRemainingAtStart: l.installmentsRemainingAtStart,
        notes: l.notes,
      );

  factory _LoanRow.fromJson(Map<String, dynamic> j) => _LoanRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        name: j['name'] as String,
        type: j['type'] as String,
        monthlyEmi: (j['monthly_emi'] as num).toInt(),
        firstDueDate: DateTime.parse(j['first_due_date'] as String).toUtc(),
        installmentsRemainingAtStart:
            (j['installments_remaining_at_start'] as num).toInt(),
        notes: j['notes'] as String?,
      );

  final String name;
  final String type;
  final int monthlyEmi;
  final DateTime firstDueDate;
  final int installmentsRemainingAtStart;
  final String? notes;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'name': name,
        'type': type,
        'monthly_emi': monthlyEmi,
        'first_due_date': firstDueDate.toUtc().toIso8601String(),
        'installments_remaining_at_start': installmentsRemainingAtStart,
        'notes': notes,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };
}

class _GoalRow extends VersionedRow {
  const _GoalRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.name,
    required this.target,
    required this.openingSaved,
    required this.targetDate,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _GoalRow.fromDrift(SavingsGoal g) => _GoalRow(
        id: g.id,
        updatedAt: g.updatedAt.toUtc(),
        deleted: g.deleted,
        name: g.name,
        target: g.target,
        openingSaved: g.openingSaved,
        targetDate: g.targetDate.toUtc(),
        notes: g.notes,
      );

  factory _GoalRow.fromJson(Map<String, dynamic> j) => _GoalRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        name: j['name'] as String,
        target: (j['target'] as num).toInt(),
        openingSaved: (j['opening_saved'] as num).toInt(),
        targetDate: DateTime.parse(j['target_date'] as String).toUtc(),
        notes: j['notes'] as String?,
      );

  final String name;
  final int target;
  final int openingSaved;
  final DateTime targetDate;
  final String? notes;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'name': name,
        'target': target,
        'opening_saved': openingSaved,
        'target_date': targetDate.toUtc().toIso8601String(),
        'notes': notes,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };
}

class _BudgetRow extends VersionedRow {
  const _BudgetRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.category,
    required this.monthlyBudget,
  }) : super(id, updatedAt, deleted);

  factory _BudgetRow.fromDrift(BudgetLine b) => _BudgetRow(
        id: b.id,
        updatedAt: b.updatedAt.toUtc(),
        deleted: b.deleted,
        category: b.category,
        monthlyBudget: b.monthlyBudget,
      );

  factory _BudgetRow.fromJson(Map<String, dynamic> j) => _BudgetRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        category: j['category'] as String,
        monthlyBudget: (j['monthly_budget'] as num).toInt(),
      );

  final String category;
  final int monthlyBudget;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'category': category,
        'monthly_budget': monthlyBudget,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };
}
