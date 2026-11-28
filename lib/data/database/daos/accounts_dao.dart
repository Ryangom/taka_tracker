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
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    await into(accounts).insertOnConflictUpdate(
      AccountsCompanion.insert(
        id: rowId,
        updatedAt: now,
        name: name,
        type: type,
        openingBalance: openingBalance,
        notes: Value(notes),
        creditLimit: Value(creditLimit),
        billingDay: Value(billingDay),
        dueDay: Value(dueDay),
      ),
    );
    await db.syncDao.enqueue(entity: 'account', entityId: rowId);
    return rowId;
  }

  /// Case-insensitive duplicate name check among active accounts.
  Future<bool> existsByName(String name, {String? excludeId}) async {
    final rows = await activeAccounts();
    final target = name.trim().toLowerCase();
    return rows.any((a) =>
        a.id != excludeId && a.name.trim().toLowerCase() == target,);
  }

  /// Atomically renames an account and updates every referencing row
  /// (Transactions.accountFrom/accountTo, RecurringRules.accountFrom) plus bumps
  /// `updatedAt`.
  Future<void> renameWithCascade(String oldName, String newName) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      final matching = await (select(accounts)
            ..where((a) => a.name.equals(oldName)))
          .get();
      final fromRows = db.update(db.transactions)
        ..where((t) => t.accountFrom.equals(oldName));
      await fromRows.write(TransactionsCompanion(
        accountFrom: Value(newName),
        updatedAt: Value(now),
      ),);
      final toRows = db.update(db.transactions)
        ..where((t) => t.accountTo.equals(oldName));
      await toRows.write(TransactionsCompanion(
        accountTo: Value(newName),
        updatedAt: Value(now),
      ),);
      final ruleRows = db.update(db.recurringRules)
        ..where((r) => r.accountFrom.equals(oldName));
      await ruleRows.write(RecurringRulesCompanion(
        accountFrom: Value(newName),
        updatedAt: Value(now),
      ),);
      final accountRows = update(accounts)
        ..where((a) => a.name.equals(oldName));
      await accountRows.write(AccountsCompanion(
        name: Value(newName),
        updatedAt: Value(now),
      ),);
      for (final a in matching) {
        await db.syncDao.enqueue(entity: 'account', entityId: a.id);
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

  Future<List<Account>> activeAccounts() {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.name)]))
        .get();
  }

  Stream<List<Account>> watchActive() {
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
