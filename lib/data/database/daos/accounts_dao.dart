import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'accounts_dao.g.dart';

@DriftAccessor(tables: [Accounts])
class AccountsDao extends DatabaseAccessor<AppDatabase>
    with _$AccountsDaoMixin {
  AccountsDao(super.db);

  Future<String> upsert({
    required String name,
    required String type,
    required int openingBalance,
    String? notes,
    int? creditLimit,
    int? billingDay,
    int? dueDay,
    bool isArchived = false,
    bool includeInNetWorth = true,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    await into(accounts).insertOnConflictUpdate(
      AccountsCompanion.insert(
        id: rowId,
        updatedAt: now,
        deleted: const Value(false),
        name: name,
        type: type,
        openingBalance: openingBalance,
        notes: Value(notes),
        creditLimit: Value(creditLimit),
        billingDay: Value(billingDay),
        dueDay: Value(dueDay),
        isArchived: Value(isArchived),
        includeInNetWorth: Value(includeInNetWorth),
      ),
    );
    await db.syncDao.enqueue(entity: 'account', entityId: rowId);
    return rowId;
  }

  /// Non-destructive archive: hides account from pickers while preserving
  /// historical transactions and net worth.
  Future<void> setArchived(String id, {required bool archived}) async {
    await (update(accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        isArchived: Value(archived),
      ),
    );
    await db.syncDao.enqueue(entity: 'account', entityId: id);
  }

  /// Case-insensitive duplicate name check among active accounts.
  ///
  /// When [includeDeletedWithTxns] is true, also blocks names colliding with a
  /// soft-deleted account that still owns non-deleted transactions — reusing
  /// such a name would silently resurrect its old history.
  Future<bool> existsByName(
    String name, {
    String? excludeId,
    bool includeDeletedWithTxns = true,
  }) async {
    final target = name.trim().toLowerCase();
    final active = await nonDeletedAccounts();
    if (active.any(
      (a) => a.id != excludeId && a.name.trim().toLowerCase() == target,
    )) {
      return true;
    }
    if (!includeDeletedWithTxns) return false;
    final all = await allRows();
    final deletedMatches = all.where(
      (a) =>
          a.deleted &&
          a.id != excludeId &&
          a.name.trim().toLowerCase() == target,
    );
    for (final account in deletedMatches) {
      final txns = await (select(db.transactions)
            ..where(
              (t) =>
                  t.deleted.equals(false) &
                  (t.accountFrom.equals(account.name) |
                      t.accountTo.equals(account.name)),
            )
            ..limit(1))
          .get();
      if (txns.isNotEmpty) return true;
    }
    return false;
  }

  Future<void> _cascadeRenameReferences(
    String oldName,
    String newName,
    DateTime now,
  ) async {
    final affectedTxns = await (select(db.transactions)
          ..where(
            (t) =>
                t.deleted.equals(false) &
                (t.accountFrom.equals(oldName) | t.accountTo.equals(oldName)),
          ))
        .get();
    final txnIds = affectedTxns.map((t) => t.id).toList();

    final affectedRules = await (select(db.recurringRules)
          ..where(
            (r) => r.deleted.equals(false) & r.accountFrom.equals(oldName),
          ))
        .get();
    final ruleIds = affectedRules.map((r) => r.id).toList();

    final fromRows = db.update(db.transactions)
      ..where(
        (t) => t.deleted.equals(false) & t.accountFrom.equals(oldName),
      );
    await fromRows.write(
      TransactionsCompanion(
        accountFrom: Value(newName),
        updatedAt: Value(now),
      ),
    );

    final toRows = db.update(db.transactions)
      ..where(
        (t) => t.deleted.equals(false) & t.accountTo.equals(oldName),
      );
    await toRows.write(
      TransactionsCompanion(
        accountTo: Value(newName),
        updatedAt: Value(now),
      ),
    );

    final ruleRows = db.update(db.recurringRules)
      ..where(
        (r) => r.deleted.equals(false) & r.accountFrom.equals(oldName),
      );
    await ruleRows.write(
      RecurringRulesCompanion(
        accountFrom: Value(newName),
        updatedAt: Value(now),
      ),
    );

    for (final txnId in txnIds) {
      await db.syncDao.enqueue(entity: 'transaction', entityId: txnId);
    }
    for (final ruleId in ruleIds) {
      await db.syncDao.enqueue(entity: 'recurringRule', entityId: ruleId);
    }
  }

  /// Atomically renames an active account and updates every active referencing
  /// row (Transactions.accountFrom/accountTo, RecurringRules.accountFrom) plus
  /// bumps `updatedAt`.
  Future<void> renameWithCascade(String oldName, String newName) async {
    if (oldName == newName) return;
    final now = DateTime.now().toUtc();
    await transaction(() async {
      final matchingAccounts = await (select(accounts)
            ..where((a) => a.deleted.equals(false) & a.name.equals(oldName)))
          .get();
      final accountIds = matchingAccounts.map((a) => a.id).toList();

      final accountRows = update(accounts)
        ..where((a) => a.deleted.equals(false) & a.name.equals(oldName));
      await accountRows.write(
        AccountsCompanion(
          name: Value(newName),
          updatedAt: Value(now),
        ),
      );

      for (final accountId in accountIds) {
        await db.syncDao.enqueue(entity: 'account', entityId: accountId);
      }
      await _cascadeRenameReferences(oldName, newName, now);
    });
  }

  /// Atomically renames (when the name changed) and updates account fields in
  /// one transaction, enqueuing every modified active `accounts`,
  /// `transactions` and `recurringRules` row into the sync outbox.
  Future<void> updateAccountWithOptionalRename({
    required String id,
    required String newName,
    String? oldName,
    required String type,
    required int openingBalance,
    int? creditLimit,
    int? billingDay,
    int? dueDay,
    bool isArchived = false,
    bool includeInNetWorth = true,
    String? notes,
  }) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      await upsert(
        id: id,
        name: newName,
        type: type,
        openingBalance: openingBalance,
        creditLimit: creditLimit,
        billingDay: billingDay,
        dueDay: dueDay,
        isArchived: isArchived,
        includeInNetWorth: includeInNetWorth,
        notes: notes,
        updatedAt: now,
      );
      if (oldName != null && oldName != newName) {
        await _cascadeRenameReferences(oldName, newName, now);
      }
    });
  }

  Future<void> softDelete(String id) async {
    await (update(accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
    await db.syncDao.enqueue(entity: 'account', entityId: id);
  }

  /// Active (non-deleted, non-archived) accounts for pickers & daily use.
  Future<List<Account>> activeAccounts() {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false) & a.isArchived.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.name)]))
        .get();
  }

  Stream<List<Account>> watchActive() {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false) & a.isArchived.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.name)]))
        .watch();
  }

  /// All non-deleted accounts (including archived) for historical net worth
  /// and archive management.
  Future<List<Account>> nonDeletedAccounts() {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.name)]))
        .get();
  }

  Stream<List<Account>> watchNonDeleted() {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.name)]))
        .watch();
  }

  Future<List<Account>> allRows() => select(accounts).get();

  Future<Account?> byName(String name) {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false) & a.name.equals(name)))
        .getSingleOrNull();
  }
}
