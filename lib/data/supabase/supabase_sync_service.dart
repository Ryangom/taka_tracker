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

  Future<SyncRoundResult> syncNow({bool forceFullSync = false}) async {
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

      // Decide incremental vs full. Recorded after the user-switch clear so a
      // freshly cleared local DB (lastSyncAt null) always does a full sync.
      final lastSyncAt = await _db.settingsDao.getDate('lastSyncAt');
      final isIncremental = !forceFullSync && lastSyncAt != null;
      final pullSince = isIncremental
          ? lastSyncAt.subtract(const Duration(seconds: 5))
          : null;
      final syncStartedAt = DateTime.now().toUtc();

      // Ensure the user's profile row exists in Supabase (in case it was
      // cleared manually or created before the profile trigger existed).
      final fullName =
          (user.userMetadata?['full_name'] as String?)?.trim() ?? '';
      await _client.from('profiles').upsert(
        <String, dynamic>{
          'id': userId,
          'full_name': fullName,
          'email': user.email ?? '',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'id',
      );

      // Pull remote tables in parallel. Entity tables use an `updated_at`
      // lower bound on incremental rounds; user_settings stays a full fetch
      // (a handful of keys, and avoids null-timestamp edge cases).
      var todoRemoteAvailable = true;
      Future<List<Map<String, dynamic>>> fetchTodosSafely() async {
        try {
          return await _fetchTable('todo_tasks', since: pullSince);
        } on PostgrestException catch (e) {
          if (e.code == '42P01' || e.code == 'PGRST205') {
            todoRemoteAvailable = false;
            return const <Map<String, dynamic>>[];
          }
          rethrow;
        }
      }

      var iouPaymentsRemoteAvailable = true;
      Future<List<Map<String, dynamic>>> fetchIouPaymentsSafely() async {
        try {
          return await _fetchTable('iou_payments', since: pullSince);
        } on PostgrestException catch (e) {
          if (e.code == '42P01' || e.code == 'PGRST205') {
            iouPaymentsRemoteAvailable = false;
            return const <Map<String, dynamic>>[];
          }
          rethrow;
        }
      }

      final remoteFutures = await Future.wait<List<Map<String, dynamic>>>([
        _fetchTable('accounts', since: pullSince),
        _fetchTable('transactions', since: pullSince),
        _fetchTable('loans', since: pullSince),
        _fetchTable('savings_goals', since: pullSince),
        _fetchTable('budget_lines', since: pullSince),
        _fetchTable('categories', since: pullSince),
        _fetchTable('recurring_rules', since: pullSince),
        _fetchTable('ious', since: pullSince),
        _fetchTable('user_settings'),
        fetchTodosSafely(),
        fetchIouPaymentsSafely(),
      ]);

      final remoteAccounts =
          remoteFutures[0].map(_AccountRow.fromJson).toList();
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
      final remoteTodos = todoRemoteAvailable
          ? remoteFutures[9].map(_TodoRow.fromJson).toList()
          : const <_TodoRow>[];
      final remoteIouPayments = iouPaymentsRemoteAvailable
          ? remoteFutures[10].map(_IouPaymentRow.fromJson).toList()
          : const <_IouPaymentRow>[];

      // Only seed on full syncs: an incremental round that returns no remote
      // changes must never re-seed (e.g. after the user intentionally emptied
      // their data).
      if (!isIncremental) {
        // If this is a brand-new user with no accounts in cloud or locally,
        // seed the default starter snapshot locally first so it gets pushed up.
        final existingLocalAccounts = await _db.accountsDao.allRows();
        if (existingLocalAccounts.isEmpty && remoteAccounts.isEmpty) {
          await seedIfEmpty(_db);
          await _db.settingsDao.put('syncUserId', userId, queueOutbox: false);
        }

        // Ensure new or upgraded users always have categories locally/synced.
        final existingLocalCategories = await _db.categoriesDao.allRows();
        if (existingLocalCategories.isEmpty && remoteCategories.isEmpty) {
          await _db.categoriesDao.seedDefaultsIfEmpty();
        }
      }

      // Capture the outbox high-water mark right before reading local tables.
      // Any local write queued while we await network I/O keeps a larger id
      // and stays queued for the next sync instead of being acknowledged here.
      final outboxWatermark = await _db.syncDao.latestOutboxId();
      final dirtyIdsByEntity = <String, Set<String>>{};
      if (isIncremental && outboxWatermark != null) {
        final entries = await _db.syncDao.entriesUpTo(outboxWatermark);
        for (final entry in entries) {
          dirtyIdsByEntity.putIfAbsent(entry.entity, () => <String>{}).add(
                entry.entityId,
              );
        }
      }

      // Read local rows (including tombstones).
      final allLocalAccounts =
          (await _db.accountsDao.allRows()).map(_AccountRow.fromDrift).toList();
      final allLocalTxns =
          (await _db.transactionsDao.allRows()).map(_TxnRow.fromDrift).toList();
      final allLocalLoans =
          (await _db.loansDao.allRows()).map(_LoanRow.fromDrift).toList();
      final allLocalGoals =
          (await _db.savingsDao.allRows()).map(_GoalRow.fromDrift).toList();
      final allLocalBudgets =
          (await _db.budgetDao.allRows()).map(_BudgetRow.fromDrift).toList();
      final allLocalCategories = (await _db.categoriesDao.allRows())
          .map(_CategoryRow.fromDrift)
          .toList();
      final allLocalRecurring = (await _db.recurringDao.allRows())
          .map(_RecurringRow.fromDrift)
          .toList();
      final allLocalIous =
          (await _db.select(_db.ious).get()).map(_IouRow.fromDrift).toList();
      final allLocalIouPayments = iouPaymentsRemoteAvailable
          ? (await _db.iousDao.allPaymentRows())
              .map(_IouPaymentRow.fromDrift)
              .toList()
          : const <_IouPaymentRow>[];
      final allLocalTodos = todoRemoteAvailable
          ? (await _db.todosDao.allRows()).map(_TodoRow.fromDrift).toList()
          : const <_TodoRow>[];
      final localSettingRows = await _db.settingsDao.getAllRows();

      // Incremental rounds only consider local rows that are remote-backed,
      // dirty in the outbox, or touched at/after `pullSince`. Unchanged
      // local-only rows are excluded so they are not re-pushed every round.
      final localAccounts = isIncremental
          ? _merger.selectIncrementalLocalCandidates<_AccountRow>(
              local: allLocalAccounts,
              remote: remoteAccounts,
              dirtyLocalIds: dirtyIdsByEntity['account'] ?? const <String>{},
              since: pullSince!,
            )
          : allLocalAccounts;
      final localTxns = isIncremental
          ? _merger.selectIncrementalLocalCandidates<_TxnRow>(
              local: allLocalTxns,
              remote: remoteTxns,
              dirtyLocalIds:
                  dirtyIdsByEntity['transaction'] ?? const <String>{},
              since: pullSince!,
            )
          : allLocalTxns;
      final localLoans = isIncremental
          ? _merger.selectIncrementalLocalCandidates<_LoanRow>(
              local: allLocalLoans,
              remote: remoteLoans,
              dirtyLocalIds: dirtyIdsByEntity['loan'] ?? const <String>{},
              since: pullSince!,
            )
          : allLocalLoans;
      final localGoals = isIncremental
          ? _merger.selectIncrementalLocalCandidates<_GoalRow>(
              local: allLocalGoals,
              remote: remoteGoals,
              dirtyLocalIds:
                  dirtyIdsByEntity['savingsGoal'] ?? const <String>{},
              since: pullSince!,
            )
          : allLocalGoals;
      final localBudgets = isIncremental
          ? _merger.selectIncrementalLocalCandidates<_BudgetRow>(
              local: allLocalBudgets,
              remote: remoteBudgets,
              dirtyLocalIds: dirtyIdsByEntity['budgetLine'] ?? const <String>{},
              since: pullSince!,
            )
          : allLocalBudgets;
      final localCategories = isIncremental
          ? _merger.selectIncrementalLocalCandidates<_CategoryRow>(
              local: allLocalCategories,
              remote: remoteCategories,
              dirtyLocalIds: dirtyIdsByEntity['category'] ?? const <String>{},
              since: pullSince!,
            )
          : allLocalCategories;
      final localRecurring = isIncremental
          ? _merger.selectIncrementalLocalCandidates<_RecurringRow>(
              local: allLocalRecurring,
              remote: remoteRecurring,
              dirtyLocalIds:
                  dirtyIdsByEntity['recurringRule'] ?? const <String>{},
              since: pullSince!,
            )
          : allLocalRecurring;
      final localIous = isIncremental
          ? _merger.selectIncrementalLocalCandidates<_IouRow>(
              local: allLocalIous,
              remote: remoteIous,
              dirtyLocalIds: dirtyIdsByEntity['iou'] ?? const <String>{},
              since: pullSince!,
            )
          : allLocalIous;
      final localIouPayments = !iouPaymentsRemoteAvailable
          ? const <_IouPaymentRow>[]
          : (isIncremental
              ? _merger.selectIncrementalLocalCandidates<_IouPaymentRow>(
                  local: allLocalIouPayments,
                  remote: remoteIouPayments,
                  dirtyLocalIds:
                      dirtyIdsByEntity['iouPayment'] ?? const <String>{},
                  since: pullSince!,
                )
              : allLocalIouPayments);
      final localTodos = !todoRemoteAvailable
          ? const <_TodoRow>[]
          : (isIncremental
              ? _merger.selectIncrementalLocalCandidates<_TodoRow>(
                  local: allLocalTodos,
                  remote: remoteTodos,
                  dirtyLocalIds: dirtyIdsByEntity['todo'] ?? const <String>{},
                  since: pullSince!,
                )
              : allLocalTodos);

      // Compute conflicts & merged sets.
      final conflicts = _merger.conflictCount(localAccounts, remoteAccounts) +
          _merger.conflictCount(localTxns, remoteTxns) +
          _merger.conflictCount(localLoans, remoteLoans) +
          _merger.conflictCount(localGoals, remoteGoals) +
          _merger.conflictCount(localBudgets, remoteBudgets) +
          _merger.conflictCount(localCategories, remoteCategories) +
          _merger.conflictCount(localRecurring, remoteRecurring) +
          _merger.conflictCount(localIous, remoteIous) +
          (iouPaymentsRemoteAvailable
              ? _merger.conflictCount(localIouPayments, remoteIouPayments)
              : 0) +
          (todoRemoteAvailable
              ? _merger.conflictCount(localTodos, remoteTodos)
              : 0);

      final mergedAccounts = _merger.merge(localAccounts, remoteAccounts);
      final mergedTxns = _merger.merge(localTxns, remoteTxns);
      final mergedLoans = _merger.merge(localLoans, remoteLoans);
      final mergedGoals = _merger.merge(localGoals, remoteGoals);
      final mergedBudgets = _merger.merge(localBudgets, remoteBudgets);
      final mergedCategories = _merger.merge(localCategories, remoteCategories);
      final mergedRecurring = _merger.merge(localRecurring, remoteRecurring);
      final mergedIous = _merger.merge(localIous, remoteIous);
      final mergedIouPayments = iouPaymentsRemoteAvailable
          ? _merger.merge(localIouPayments, remoteIouPayments)
          : const <_IouPaymentRow>[];
      final mergedTodos = todoRemoteAvailable
          ? _merger.merge(localTodos, remoteTodos)
          : const <_TodoRow>[];

      // Determine rows that need to be pulled into local Drift vs pushed up.
      // `diffToApply` also applies the equal-`updatedAt` content tie-breaker so
      // same-millisecond writes converge instead of staying diverged.
      final accountsToPull = _merger.diffToApply(
        localAccounts,
        mergedAccounts,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final txnsToPull = _merger.diffToApply(
        localTxns,
        mergedTxns,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final loansToPull = _merger.diffToApply(
        localLoans,
        mergedLoans,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final goalsToPull = _merger.diffToApply(
        localGoals,
        mergedGoals,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final budgetsToPull = _merger.diffToApply(
        localBudgets,
        mergedBudgets,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final categoriesToPull = _merger.diffToApply(
        localCategories,
        mergedCategories,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final recurringToPull = _merger.diffToApply(
        localRecurring,
        mergedRecurring,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final iousToPull = _merger.diffToApply(
        localIous,
        mergedIous,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final iouPaymentsToPull = iouPaymentsRemoteAvailable
          ? _merger.diffToApply(
              localIouPayments,
              mergedIouPayments,
              sameContent: (a, b) => a.contentEquals(b),
            )
          : const <_IouPaymentRow>[];
      final todosToPull = todoRemoteAvailable
          ? _merger.diffToApply(
              localTodos,
              mergedTodos,
              sameContent: (a, b) => a.contentEquals(b),
            )
          : const <_TodoRow>[];

      final accountsToPush = _merger.diffToApply(
        remoteAccounts,
        mergedAccounts,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final txnsToPush = _merger.diffToApply(
        remoteTxns,
        mergedTxns,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final loansToPush = _merger.diffToApply(
        remoteLoans,
        mergedLoans,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final goalsToPush = _merger.diffToApply(
        remoteGoals,
        mergedGoals,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final budgetsToPush = _merger.diffToApply(
        remoteBudgets,
        mergedBudgets,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final categoriesToPush = _merger.diffToApply(
        remoteCategories,
        mergedCategories,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final recurringToPush = _merger.diffToApply(
        remoteRecurring,
        mergedRecurring,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final iousToPush = _merger.diffToApply(
        remoteIous,
        mergedIous,
        sameContent: (a, b) => a.contentEquals(b),
      );
      final iouPaymentsToPush = iouPaymentsRemoteAvailable
          ? _merger.diffToApply(
              remoteIouPayments,
              mergedIouPayments,
              sameContent: (a, b) => a.contentEquals(b),
            )
          : const <_IouPaymentRow>[];
      final todosToPush = todoRemoteAvailable
          ? _merger.diffToApply(
              remoteTodos,
              mergedTodos,
              sameContent: (a, b) => a.contentEquals(b),
            )
          : const <_TodoRow>[];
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
        final remoteWins =
            remoteTs != null && (localTs == null || remoteTs.isAfter(localTs));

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

      // Apply pulled updates atomically to local Drift DB. Before each upsert,
      // re-read the current local `updatedAt`; if a local edit landed after the
      // pulled row (e.g. while we awaited network I/O), skip it so the edit is
      // never clobbered. Only actually applied rows count toward `rowsPulled`.
      var rowsPulled = 0;
      await _db.transaction(() async {
        for (final a in accountsToPull) {
          final current = await (_db.select(_db.accounts)
                ..where((r) => r.id.equals(a.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(a.updatedAt.toUtc())) {
            continue;
          }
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
          rowsPulled++;
        }
        for (final t in txnsToPull) {
          final current = await (_db.select(_db.transactions)
                ..where((r) => r.id.equals(t.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(t.updatedAt.toUtc())) {
            continue;
          }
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
          rowsPulled++;
        }
        for (final l in loansToPull) {
          final current = await (_db.select(_db.loans)
                ..where((r) => r.id.equals(l.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(l.updatedAt.toUtc())) {
            continue;
          }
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
          rowsPulled++;
        }
        for (final g in goalsToPull) {
          final current = await (_db.select(_db.savingsGoals)
                ..where((r) => r.id.equals(g.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(g.updatedAt.toUtc())) {
            continue;
          }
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
          rowsPulled++;
        }
        for (final b in budgetsToPull) {
          final current = await (_db.select(_db.budgetLines)
                ..where((r) => r.id.equals(b.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(b.updatedAt.toUtc())) {
            continue;
          }
          await _db.into(_db.budgetLines).insertOnConflictUpdate(
                BudgetLinesCompanion.insert(
                  id: b.id,
                  updatedAt: b.updatedAt,
                  deleted: Value(b.deleted),
                  category: b.category,
                  monthlyBudget: b.monthlyBudget,
                ),
              );
          rowsPulled++;
        }
        for (final c in categoriesToPull) {
          final current = await (_db.select(_db.categories)
                ..where((r) => r.id.equals(c.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(c.updatedAt.toUtc())) {
            continue;
          }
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
          rowsPulled++;
        }
        for (final r in recurringToPull) {
          final current = await (_db.select(_db.recurringRules)
                ..where((row) => row.id.equals(r.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(r.updatedAt.toUtc())) {
            continue;
          }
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
          rowsPulled++;
        }
        for (final i in iousToPull) {
          final current = await (_db.select(_db.ious)
                ..where((r) => r.id.equals(i.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(i.updatedAt.toUtc())) {
            continue;
          }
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
          rowsPulled++;
        }
        for (final p in iouPaymentsToPull) {
          final current = await (_db.select(_db.iouPayments)
                ..where((r) => r.id.equals(p.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(p.updatedAt.toUtc())) {
            continue;
          }
          await _db.into(_db.iouPayments).insertOnConflictUpdate(
                IouPaymentsCompanion.insert(
                  id: p.id,
                  updatedAt: p.updatedAt,
                  deleted: Value(p.deleted),
                  iouId: p.iouId,
                  amount: p.amount,
                  paidDate: p.paidDate,
                  notes: Value(p.notes),
                ),
              );
          rowsPulled++;
        }
        for (final t in todosToPull) {
          final current = await (_db.select(_db.todoTasks)
                ..where((r) => r.id.equals(t.id)))
              .getSingleOrNull();
          if (current != null &&
              current.updatedAt.toUtc().isAfter(t.updatedAt.toUtc())) {
            continue;
          }
          await _db.into(_db.todoTasks).insertOnConflictUpdate(
                TodoTasksCompanion.insert(
                  id: t.id,
                  updatedAt: t.updatedAt,
                  deleted: Value(t.deleted),
                  title: t.title,
                  notes: Value(t.notes),
                  dueDate: Value(t.dueDate),
                  dueTimeMinutes: Value(t.dueTimeMinutes),
                  priority: Value(t.priority),
                  isDone: Value(t.isDone),
                  completedAt: Value(t.completedAt),
                  sortOrder: Value(t.sortOrder),
                ),
              );
          rowsPulled++;
        }
        for (final remote in settingsToPull) {
          final current = await (_db.select(_db.settings)
                ..where((row) => row.key.equals(remote.key)))
              .getSingleOrNull();
          final remoteTs = remote.updatedAt?.toUtc();
          if (current != null &&
              remoteTs != null &&
              current.updatedAt != null &&
              current.updatedAt!.toUtc().isAfter(remoteTs)) {
            continue;
          }
          await _db.settingsDao.put(
            remote.key,
            remote.value,
            queueOutbox: false,
            updatedAt: remote.updatedAt,
          );
          rowsPulled++;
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
      var iouPaymentsPushed = 0;
      if (iouPaymentsRemoteAvailable && iouPaymentsToPush.isNotEmpty) {
        try {
          await _upsertTable(
            'iou_payments',
            iouPaymentsToPush.map((p) => p.toJson(userId)).toList(),
          );
          iouPaymentsPushed = iouPaymentsToPush.length;
        } on PostgrestException catch (e) {
          if (e.code == '42P01' || e.code == 'PGRST205') {
            iouPaymentsRemoteAvailable = false;
          } else {
            rethrow;
          }
        }
      }
      var todosPushed = 0;
      if (todoRemoteAvailable && todosToPush.isNotEmpty) {
        try {
          await _upsertTable(
            'todo_tasks',
            todosToPush.map((t) => t.toJson(userId)).toList(),
          );
          todosPushed = todosToPush.length;
        } on PostgrestException catch (e) {
          if (e.code == '42P01' || e.code == 'PGRST205') {
            todoRemoteAvailable = false;
          } else {
            rethrow;
          }
        }
      }
      if (settingsToPush.isNotEmpty) {
        await _client.from('user_settings').upsert(
              settingsToPush,
              onConflict: 'user_id,key',
            );
      }

      if (outboxWatermark != null) {
        await _db.syncDao.clearOutboxUpTo(outboxWatermark);
      }

      final rowsPushed = accountsToPush.length +
          txnsToPush.length +
          loansToPush.length +
          goalsToPush.length +
          budgetsToPush.length +
          categoriesToPush.length +
          recurringToPush.length +
          iousToPush.length +
          iouPaymentsPushed +
          todosPushed +
          settingsToPush.length;

      final now = syncStartedAt;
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

  Future<List<Map<String, dynamic>>> _fetchTable(
    String table, {
    DateTime? since,
  }) async {
    const pageSize = 1000;
    final allRows = <Map<String, dynamic>>[];
    var from = 0;
    while (true) {
      var query = _client.from(table).select();
      if (since != null) {
        query = query.gte('updated_at', since.toUtc().toIso8601String());
      }
      final page = await query.range(from, from + pageSize - 1);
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

  bool contentEquals(_AccountRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      name == o.name &&
      type == o.type &&
      openingBalance == o.openingBalance &&
      notes == o.notes &&
      creditLimit == o.creditLimit &&
      billingDay == o.billingDay &&
      dueDay == o.dueDay &&
      isArchived == o.isArchived &&
      includeInNetWorth == o.includeInNetWorth;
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

  bool contentEquals(_TxnRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      date == o.date &&
      type == o.type &&
      category == o.category &&
      description == o.description &&
      accountFrom == o.accountFrom &&
      amount == o.amount &&
      accountTo == o.accountTo &&
      accountFromId == o.accountFromId &&
      accountToId == o.accountToId &&
      linkedTo == o.linkedTo &&
      notes == o.notes;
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

  bool contentEquals(_LoanRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      name == o.name &&
      type == o.type &&
      monthlyEmi == o.monthlyEmi &&
      firstDueDate == o.firstDueDate &&
      installmentsRemainingAtStart == o.installmentsRemainingAtStart &&
      notes == o.notes;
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

  bool contentEquals(_GoalRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      name == o.name &&
      target == o.target &&
      openingSaved == o.openingSaved &&
      targetDate == o.targetDate &&
      notes == o.notes;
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

  bool contentEquals(_BudgetRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      category == o.category &&
      monthlyBudget == o.monthlyBudget;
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

  bool contentEquals(_CategoryRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      name == o.name &&
      kind == o.kind &&
      iconKey == o.iconKey &&
      colorValue == o.colorValue &&
      sortOrder == o.sortOrder &&
      isSystem == o.isSystem;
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

  bool contentEquals(_RecurringRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      title == o.title &&
      type == o.type &&
      category == o.category &&
      accountFrom == o.accountFrom &&
      accountFromId == o.accountFromId &&
      amount == o.amount &&
      frequency == o.frequency &&
      dayOfMonth == o.dayOfMonth &&
      nextDueDate == o.nextDueDate &&
      autoLog == o.autoLog &&
      notes == o.notes;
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

  bool contentEquals(_IouRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      direction == o.direction &&
      personName == o.personName &&
      amount == o.amount &&
      givenDate == o.givenDate &&
      dueDate == o.dueDate &&
      isPaid == o.isPaid &&
      paidDate == o.paidDate &&
      notes == o.notes;
}

class _IouPaymentRow extends VersionedRow {
  const _IouPaymentRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.iouId,
    required this.amount,
    required this.paidDate,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _IouPaymentRow.fromDrift(IouPayment p) => _IouPaymentRow(
        id: p.id,
        updatedAt: p.updatedAt.toUtc(),
        deleted: p.deleted,
        iouId: p.iouId,
        amount: p.amount,
        paidDate: p.paidDate.toUtc(),
        notes: p.notes,
      );

  factory _IouPaymentRow.fromJson(Map<String, dynamic> j) => _IouPaymentRow(
        id: j['id'] as String,
        updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
        deleted: j['deleted'] as bool? ?? false,
        iouId: j['iou_id'] as String,
        amount: (j['amount'] as num).toInt(),
        paidDate: DateTime.parse(j['paid_date'] as String).toUtc(),
        notes: j['notes'] as String?,
      );

  final String iouId;
  final int amount;
  final DateTime paidDate;
  final String? notes;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'iou_id': iouId,
        'amount': amount,
        'paid_date': paidDate.toUtc().toIso8601String(),
        'notes': notes,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };

  bool contentEquals(_IouPaymentRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      iouId == o.iouId &&
      amount == o.amount &&
      paidDate == o.paidDate &&
      notes == o.notes;
}

class _TodoRow extends VersionedRow {
  const _TodoRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.title,
    required this.notes,
    required this.dueDate,
    required this.dueTimeMinutes,
    required this.priority,
    required this.isDone,
    required this.completedAt,
    required this.sortOrder,
  }) : super(id, updatedAt, deleted);

  factory _TodoRow.fromDrift(TodoTask t) => _TodoRow(
        id: t.id,
        updatedAt: t.updatedAt.toUtc(),
        deleted: t.deleted,
        title: t.title,
        notes: t.notes,
        dueDate: t.dueDate?.toUtc(),
        dueTimeMinutes: t.dueTimeMinutes,
        priority: t.priority,
        isDone: t.isDone,
        completedAt: t.completedAt?.toUtc(),
        sortOrder: t.sortOrder,
      );

  factory _TodoRow.fromJson(Map<String, dynamic> j) {
    final dueDateRaw = j['due_date'] as String?;
    final completedAtRaw = j['completed_at'] as String?;
    return _TodoRow(
      id: j['id'] as String,
      updatedAt: DateTime.parse(j['updated_at'] as String).toUtc(),
      deleted: j['deleted'] as bool? ?? false,
      title: j['title'] as String,
      notes: j['notes'] as String?,
      dueDate: dueDateRaw == null ? null : DateTime.parse(dueDateRaw).toUtc(),
      dueTimeMinutes: (j['due_time_minutes'] as num?)?.toInt(),
      priority: j['priority'] as String? ?? 'medium',
      isDone: j['is_done'] as bool? ?? false,
      completedAt: completedAtRaw == null
          ? null
          : DateTime.parse(completedAtRaw).toUtc(),
      sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  final String title;
  final String? notes;
  final DateTime? dueDate;
  final int? dueTimeMinutes;
  final String priority;
  final bool isDone;
  final DateTime? completedAt;
  final int sortOrder;

  Map<String, dynamic> toJson(String userId) => <String, dynamic>{
        'user_id': userId,
        'id': id,
        'title': title,
        'notes': notes,
        'due_date': dueDate?.toUtc().toIso8601String(),
        'due_time_minutes': dueTimeMinutes,
        'priority': priority,
        'is_done': isDone,
        'completed_at': completedAt?.toUtc().toIso8601String(),
        'sort_order': sortOrder,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };

  bool contentEquals(_TodoRow o) =>
      id == o.id &&
      deleted == o.deleted &&
      title == o.title &&
      notes == o.notes &&
      dueDate == o.dueDate &&
      dueTimeMinutes == o.dueTimeMinutes &&
      priority == o.priority &&
      isDone == o.isDone &&
      completedAt == o.completedAt &&
      sortOrder == o.sortOrder;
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
