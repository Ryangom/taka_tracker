import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/daos/settings_dao.dart';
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
      await _db.settingsDao.put('syncUserId', userId, queueOutbox: false);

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
        _fetchTable('categories'),
        _fetchTable('recurring_rules'),
        _fetchTable('ious'),
        _fetchTable('user_settings'),
      ]);

      final remoteAccounts = remoteFutures[0].map(_AccountRow.fromJson).toList();
      final remoteTxns = remoteFutures[1].map(_TxnRow.fromJson).toList();
      final remoteLoans = remoteFutures[2].map(_LoanRow.fromJson).toList();
      final remoteGoals = remoteFutures[3].map(_GoalRow.fromJson).toList();
      final remoteBudgets = remoteFutures[4].map(_BudgetRow.fromJson).toList();
      final remoteCategories =
          remoteFutures[5].map(_CategoryRow.fromJson).toList();
      final remoteRecurring =
          remoteFutures[6].map(_RecurringRow.fromJson).toList();
      final remoteIous = remoteFutures[7].map(_IouRow.fromJson).toList();
      final remoteSettings = remoteFutures[8]
          .map(_RemoteSetting.tryFromJson)
          .whereType<_RemoteSetting>()
          .where((s) => SettingsDao.syncedSettingKeys.contains(s.key))
          .toList();

      // If this is a brand-new user with no accounts in cloud or locally,
      // seed the default starter snapshot locally first so it gets pushed up.
      final existingLocalAccounts = await _db.accountsDao.allRows();
      if (existingLocalAccounts.isEmpty && remoteAccounts.isEmpty) {
        await seedIfEmpty(_db);
        await _db.settingsDao.put('syncUserId', userId, queueOutbox: false);
      }

      // Ensure new or upgraded users always have categories locally and synced.
      final existingLocalCategories = await _db.categoriesDao.allRows();
      if (existingLocalCategories.isEmpty && remoteCategories.isEmpty) {
        await _db.categoriesDao.seedDefaultsIfEmpty();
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
      final localCategories = (await _db.categoriesDao.allRows())
          .map(_CategoryRow.fromDrift)
          .toList();
      final localRecurring = (await _db.recurringDao.allRows())
          .map(_RecurringRow.fromDrift)
          .toList();
      final localIous = (await _db.select(_db.ious).get())
          .map(_IouRow.fromDrift)
          .toList();
      final localSettingRows = await _db.settingsDao.getAllRows();

      // Compute conflicts & merged sets.
      final conflicts = _merger.conflictCount(localAccounts, remoteAccounts) +
          _merger.conflictCount(localTxns, remoteTxns) +
          _merger.conflictCount(localLoans, remoteLoans) +
          _merger.conflictCount(localGoals, remoteGoals) +
          _merger.conflictCount(localBudgets, remoteBudgets) +
          _merger.conflictCount(localCategories, remoteCategories) +
          _merger.conflictCount(localRecurring, remoteRecurring) +
          _merger.conflictCount(localIous, remoteIous);

      final mergedAccounts = _merger.merge(localAccounts, remoteAccounts);
      final mergedTxns = _merger.merge(localTxns, remoteTxns);
      final mergedLoans = _merger.merge(localLoans, remoteLoans);
      final mergedGoals = _merger.merge(localGoals, remoteGoals);
      final mergedBudgets = _merger.merge(localBudgets, remoteBudgets);
      final mergedCategories = _merger.merge(localCategories, remoteCategories);
      final mergedRecurring = _merger.merge(localRecurring, remoteRecurring);
      final mergedIous = _merger.merge(localIous, remoteIous);

      // Determine rows that need to be pulled into local Drift vs pushed up.
      final accountsToPull = _diffToApply(localAccounts, mergedAccounts);
      final txnsToPull = _diffToApply(localTxns, mergedTxns);
      final loansToPull = _diffToApply(localLoans, mergedLoans);
      final goalsToPull = _diffToApply(localGoals, mergedGoals);
      final budgetsToPull = _diffToApply(localBudgets, mergedBudgets);
      final categoriesToPull = _diffToApply(localCategories, mergedCategories);
      final recurringToPull = _diffToApply(localRecurring, mergedRecurring);
      final iousToPull = _diffToApply(localIous, mergedIous);

      final accountsToPush = _diffToApply(remoteAccounts, mergedAccounts);
      final txnsToPush = _diffToApply(remoteTxns, mergedTxns);
      final loansToPush = _diffToApply(remoteLoans, mergedLoans);
      final goalsToPush = _diffToApply(remoteGoals, mergedGoals);
      final budgetsToPush = _diffToApply(remoteBudgets, mergedBudgets);
      final categoriesToPush = _diffToApply(remoteCategories, mergedCategories);
      final recurringToPush = _diffToApply(remoteRecurring, mergedRecurring);
      final iousToPush = _diffToApply(remoteIous, mergedIous);

      // Bidirectional per-key LWW merge for synced user_settings keys.
      final localSettingsByKey = <String, Setting>{
        for (final row in localSettingRows)
          if (SettingsDao.syncedSettingKeys.contains(row.key)) row.key: row,
      };
      final remoteSettingsByKey = <String, _RemoteSetting>{
        for (final s in remoteSettings) s.key: s,
      };
      final settingsToPull = <_RemoteSetting>[];
      final settingsToPush = <Map<String, dynamic>>[];

      for (final key in SettingsDao.syncedSettingKeys) {
        final localRow = localSettingsByKey[key];
        final remoteRow = remoteSettingsByKey[key];
        if (localRow == null && remoteRow == null) continue;

        if (localRow == null && remoteRow != null) {
          settingsToPull.add(remoteRow);
          continue;
        }

        if (localRow != null && remoteRow == null) {
          final ts = (localRow.updatedAt ?? DateTime.now()).toUtc();
          settingsToPush.add(<String, dynamic>{
            'user_id': userId,
            'key': key,
            'value': localRow.value,
            'updated_at': ts.toIso8601String(),
          });
          continue;
        }

        // Both local and remote exist: compare per-key updatedAt timestamps.
        final localTs = localRow!.updatedAt?.toUtc();
        final remoteTs = remoteRow!.updatedAt?.toUtc();
        final remoteWins = remoteTs != null &&
            (localTs == null || remoteTs.isAfter(localTs));

        if (remoteWins) {
          if (localRow.value != remoteRow.value) {
            settingsToPull.add(remoteRow);
          }
        } else if (remoteRow.value != localRow.value) {
          final ts = (localTs ?? DateTime.now().toUtc()).toUtc();
          settingsToPush.add(<String, dynamic>{
            'user_id': userId,
            'key': key,
            'value': localRow.value,
            'updated_at': ts.toIso8601String(),
          });
        }
      }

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
                  creditLimit: Value(a.creditLimit),
                  billingDay: Value(a.billingDay),
                  dueDay: Value(a.dueDay),
                  isArchived: Value(a.isArchived),
                  includeInNetWorth: Value(a.includeInNetWorth),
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
                  accountFromId: Value(t.accountFromId),
                  accountToId: Value(t.accountToId),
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
        for (final c in categoriesToPull) {
          await _db.into(_db.categories).insertOnConflictUpdate(
                CategoriesCompanion.insert(
                  id: c.id,
                  updatedAt: c.updatedAt,
                  deleted: Value(c.deleted),
                  name: c.name,
                  kind: c.kind,
                  iconKey: c.iconKey,
                  colorValue: c.colorValue,
                  sortOrder: Value(c.sortOrder),
                  isSystem: Value(c.isSystem),
                ),
              );
        }
        for (final r in recurringToPull) {
          await _db.into(_db.recurringRules).insertOnConflictUpdate(
                RecurringRulesCompanion.insert(
                  id: r.id,
                  updatedAt: r.updatedAt,
                  deleted: Value(r.deleted),
                  title: r.title,
                  type: r.type,
                  category: r.category,
                  accountFrom: r.accountFrom,
                  accountFromId: Value(r.accountFromId),
                  amount: r.amount,
                  frequency: r.frequency,
                  dayOfMonth: Value(r.dayOfMonth),
                  nextDueDate: r.nextDueDate,
                  autoLog: Value(r.autoLog),
                  notes: Value(r.notes),
                ),
              );
        }
        for (final i in iousToPull) {
          await _db.into(_db.ious).insertOnConflictUpdate(
                IousCompanion.insert(
                  id: i.id,
                  updatedAt: i.updatedAt,
                  deleted: Value(i.deleted),
                  direction: i.direction,
                  personName: i.personName,
                  amount: i.amount,
                  givenDate: i.givenDate,
                  dueDate: Value(i.dueDate),
                  isPaid: Value(i.isPaid),
                  paidDate: Value(i.paidDate),
                  notes: Value(i.notes),
                ),
              );
        }
        for (final remote in settingsToPull) {
          await _db.settingsDao.put(
            remote.key,
            remote.value,
            queueOutbox: false,
            updatedAt: remote.updatedAt,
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
      await _upsertTable(
        'categories',
        categoriesToPush.map((c) => c.toJson(userId)).toList(),
      );
      await _upsertTable(
        'recurring_rules',
        recurringToPush.map((r) => r.toJson(userId)).toList(),
      );
      await _upsertTable(
        'ious',
        iousToPush.map((i) => i.toJson(userId)).toList(),
      );
      if (settingsToPush.isNotEmpty) {
        await _client.from('user_settings').upsert(
              settingsToPush,
              onConflict: 'user_id,key',
            );
      }

      await _db.syncDao.clearOutbox();

      final rowsPulled = accountsToPull.length +
          txnsToPull.length +
          loansToPull.length +
          goalsToPull.length +
          budgetsToPull.length +
          categoriesToPull.length +
          recurringToPull.length +
          iousToPull.length +
          settingsToPull.length;
      final rowsPushed = accountsToPush.length +
          txnsToPush.length +
          loansToPush.length +
          goalsToPush.length +
          budgetsToPush.length +
          categoriesToPush.length +
          recurringToPush.length +
          iousToPush.length +
          settingsToPush.length;

      final now = DateTime.now().toUtc();
      await _db.settingsDao.putDate('lastSyncAt', now, queueOutbox: false);
      await _db.recordSyncLog(
        result: conflicts > 0 ? 'conflict' : 'ok',
        rowsPushed: rowsPushed,
        rowsPulled: rowsPulled,
        conflicts: conflicts,
        message: 'Synced with Supabase',
      );
      await _db.syncDao.pruneOldLogs(keep: 100);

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
    const pageSize = 1000;
    final allRows = <Map<String, dynamic>>[];
    var from = 0;
    while (true) {
      final page = await _client
          .from(table)
          .select()
          .range(from, from + pageSize - 1);
      final batch = List<Map<String, dynamic>>.from(page);
      allRows.addAll(batch);
      if (batch.length < pageSize) {
        break;
      }
      from += pageSize;
    }
    return allRows;
  }

  Future<void> _upsertTable(
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    const batchSize = 500;
    for (var i = 0; i < rows.length; i += batchSize) {
      final end = i + batchSize < rows.length ? i + batchSize : rows.length;
      await _client
          .from(table)
          .upsert(rows.sublist(i, end), onConflict: 'user_id,id');
    }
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
    required this.creditLimit,
    required this.billingDay,
    required this.dueDay,
    required this.isArchived,
    required this.includeInNetWorth,
  }) : super(id, updatedAt, deleted);

  factory _AccountRow.fromDrift(Account a) => _AccountRow(
        id: a.id,
        updatedAt: a.updatedAt.toUtc(),
        deleted: a.deleted,
        name: a.name,
        type: a.type,
        openingBalance: a.openingBalance,
        notes: a.notes,
        creditLimit: a.creditLimit,
        billingDay: a.billingDay,
        dueDay: a.dueDay,
        isArchived: a.isArchived,
        includeInNetWorth: a.includeInNetWorth,
      );

  factory _AccountRow.fromJson(Map<String, dynamic> j) => _AccountRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        name: j['name'] as String,
        type: j['type'] as String,
        openingBalance: (j['opening_balance'] as num).toInt(),
        notes: j['notes'] as String?,
        creditLimit: (j['credit_limit'] as num?)?.toInt(),
        billingDay: (j['billing_day'] as num?)?.toInt(),
        dueDay: (j['due_day'] as num?)?.toInt(),
        isArchived: j['is_archived'] as bool? ?? false,
        includeInNetWorth: j['include_in_net_worth'] as bool? ?? true,
      );

  final String name;
  final String type;
  final int openingBalance;
  final String? notes;
  final int? creditLimit;
  final int? billingDay;
  final int? dueDay;
  final bool isArchived;
  final bool includeInNetWorth;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'name': name,
        'type': type,
        'opening_balance': openingBalance,
        'notes': notes,
        'credit_limit': creditLimit,
        'billing_day': billingDay,
        'due_day': dueDay,
        'is_archived': isArchived,
        'include_in_net_worth': includeInNetWorth,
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
    required this.accountFromId,
    required this.accountToId,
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
        accountFromId: t.accountFromId,
        accountToId: t.accountToId,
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
        accountFromId: j['account_from_id'] as String?,
        accountToId: j['account_to_id'] as String?,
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
  final String? accountFromId;
  final String? accountToId;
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
        'account_from_id': accountFromId,
        'account_to_id': accountToId,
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

class _CategoryRow extends VersionedRow {
  const _CategoryRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorValue,
    required this.sortOrder,
    required this.isSystem,
  }) : super(id, updatedAt, deleted);

  factory _CategoryRow.fromDrift(Category c) => _CategoryRow(
        id: c.id,
        updatedAt: c.updatedAt.toUtc(),
        deleted: c.deleted,
        name: c.name,
        kind: c.kind,
        iconKey: c.iconKey,
        colorValue: c.colorValue,
        sortOrder: c.sortOrder,
        isSystem: c.isSystem,
      );

  factory _CategoryRow.fromJson(Map<String, dynamic> j) => _CategoryRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        name: j['name'] as String,
        kind: j['kind'] as String,
        iconKey: j['icon_key'] as String? ?? 'other',
        colorValue: (j['color_value'] as num?)?.toInt() ?? 0,
        sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
        isSystem: j['is_system'] as bool? ?? false,
      );

  final String name;
  final String kind;
  final String iconKey;
  final int colorValue;
  final int sortOrder;
  final bool isSystem;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'name': name,
        'kind': kind,
        'icon_key': iconKey,
        'color_value': colorValue,
        'sort_order': sortOrder,
        'is_system': isSystem,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };
}

class _RecurringRow extends VersionedRow {
  const _RecurringRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.title,
    required this.type,
    required this.category,
    required this.accountFrom,
    required this.accountFromId,
    required this.amount,
    required this.frequency,
    required this.dayOfMonth,
    required this.nextDueDate,
    required this.autoLog,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _RecurringRow.fromDrift(RecurringRule r) => _RecurringRow(
        id: r.id,
        updatedAt: r.updatedAt.toUtc(),
        deleted: r.deleted,
        title: r.title,
        type: r.type,
        category: r.category,
        accountFrom: r.accountFrom,
        accountFromId: r.accountFromId,
        amount: r.amount,
        frequency: r.frequency,
        dayOfMonth: r.dayOfMonth,
        nextDueDate: r.nextDueDate.toUtc(),
        autoLog: r.autoLog,
        notes: r.notes,
      );

  factory _RecurringRow.fromJson(Map<String, dynamic> j) => _RecurringRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        title: j['title'] as String,
        type: j['type'] as String,
        category: j['category'] as String,
        accountFrom: j['account_from'] as String,
        accountFromId: j['account_from_id'] as String?,
        amount: (j['amount'] as num).toInt(),
        frequency: j['frequency'] as String,
        dayOfMonth: (j['day_of_month'] as num?)?.toInt(),
        nextDueDate: DateTime.parse(j['next_due_date'] as String).toUtc(),
        autoLog: j['auto_log'] as bool? ?? false,
        notes: j['notes'] as String?,
      );

  final String title;
  final String type;
  final String category;
  final String accountFrom;
  final String? accountFromId;
  final int amount;
  final String frequency;
  final int? dayOfMonth;
  final DateTime nextDueDate;
  final bool autoLog;
  final String? notes;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'title': title,
        'type': type,
        'category': category,
        'account_from': accountFrom,
        'account_from_id': accountFromId,
        'amount': amount,
        'frequency': frequency,
        'day_of_month': dayOfMonth,
        'next_due_date': nextDueDate.toUtc().toIso8601String(),
        'auto_log': autoLog,
        'notes': notes,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };
}

class _IouRow extends VersionedRow {
  const _IouRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.direction,
    required this.personName,
    required this.amount,
    required this.givenDate,
    required this.dueDate,
    required this.isPaid,
    required this.paidDate,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _IouRow.fromDrift(IousData i) => _IouRow(
        id: i.id,
        updatedAt: i.updatedAt.toUtc(),
        deleted: i.deleted,
        direction: i.direction,
        personName: i.personName,
        amount: i.amount,
        givenDate: i.givenDate.toUtc(),
        dueDate: i.dueDate?.toUtc(),
        isPaid: i.isPaid,
        paidDate: i.paidDate?.toUtc(),
        notes: i.notes,
      );

  factory _IouRow.fromJson(Map<String, dynamic> j) {
    final dueDateRaw = j['due_date'] as String?;
    final paidDateRaw = j['paid_date'] as String?;
    return _IouRow(
      id: j['id'] as String,
      updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
      deleted: j['deleted'] as bool? ?? false,
      direction: j['direction'] as String,
      personName: j['person_name'] as String,
      amount: (j['amount'] as num).toInt(),
      givenDate: DateTime.parse(j['given_date'] as String).toUtc(),
      dueDate: dueDateRaw == null ? null : DateTime.parse(dueDateRaw).toUtc(),
      isPaid: j['is_paid'] as bool? ?? false,
      paidDate:
          paidDateRaw == null ? null : DateTime.parse(paidDateRaw).toUtc(),
      notes: j['notes'] as String?,
    );
  }

  final String direction;
  final String personName;
  final int amount;
  final DateTime givenDate;
  final DateTime? dueDate;
  final bool isPaid;
  final DateTime? paidDate;
  final String? notes;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'direction': direction,
        'person_name': personName,
        'amount': amount,
        'given_date': givenDate.toUtc().toIso8601String(),
        'due_date': dueDate?.toUtc().toIso8601String(),
        'is_paid': isPaid,
        'paid_date': paidDate?.toUtc().toIso8601String(),
        'notes': notes,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };
}

class _RemoteSetting {
  const _RemoteSetting({
    required this.key,
    required this.value,
    required this.updatedAt,
  });

  static _RemoteSetting? tryFromJson(Map<String, dynamic> j) {
    final key = j['key'] as String?;
    if (key == null || key.isEmpty) return null;
    final updatedAtStr = j['updated_at'] as String?;
    return _RemoteSetting(
      key: key,
      value: j['value'] as String? ?? '',
      updatedAt: updatedAtStr == null
          ? null
          : DateTime.tryParse(updatedAtStr)?.toUtc(),
    );
  }

  final String key;
  final String value;
  final DateTime? updatedAt;
}
