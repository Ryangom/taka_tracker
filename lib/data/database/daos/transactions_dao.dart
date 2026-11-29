import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'transactions_dao.g.dart';

/// Runtime data access for transactions. All money in paisa.
@DriftAccessor(tables: [Transactions])
class TransactionsDao extends DatabaseAccessor<AppDatabase>
    with _$TransactionsDaoMixin {
  TransactionsDao(super.db);

  /// Insert or update a transaction (we use id as the natural key).
  /// Dual-writes [accountFromId] and [accountToId] by resolving matching
  /// accounts when not explicitly provided.
  Future<String> upsert({
    required DateTime date,
    required String type,
    required String category,
    required String accountFrom,
    required int amount,
    String description = '',
    String? accountTo,
    String? accountFromId,
    String? accountToId,
    String? linkedTo,
    String? notes,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    final resolvedFromId =
        accountFromId ?? (await db.accountsDao.byName(accountFrom))?.id;
    final resolvedToId = accountToId ??
        (accountTo == null || accountTo.isEmpty
            ? null
            : (await db.accountsDao.byName(accountTo))?.id);
    final companion = TransactionsCompanion.insert(
      id: rowId,
      updatedAt: now,
      deleted: const Value(false),
      date: date,
      type: type,
      category: category,
      description: Value(description),
      accountFrom: accountFrom,
      amount: amount,
      accountTo: Value(accountTo),
      accountFromId: Value(resolvedFromId),
      accountToId: Value(resolvedToId),
      linkedTo: Value(linkedTo),
      notes: Value(notes),
    );
    await into(transactions).insertOnConflictUpdate(companion);
    await db.syncDao.enqueue(entity: 'transaction', entityId: rowId);
    return rowId;
  }

  /// Soft-delete (tombstone) for sync.
  Future<void> softDelete(String id) async {
    await (update(transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
    await db.syncDao.enqueue(entity: 'transaction', entityId: id);
  }

  Future<List<Transaction>> watchAllActive() {
    return (select(transactions)
          ..where((t) => t.deleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .get();
  }

  Stream<List<Transaction>> watchActive() {
    return (select(transactions)
          ..where((t) => t.deleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .watch();
  }

  /// Active transactions within [start, end). Used by monthly calculators.
  Future<List<Transaction>> activeInRange(DateTime start, DateTime end) {
    return (select(transactions)
          ..where((t) =>
              t.deleted.equals(false) &
              t.date.isBetweenValues(start, end),)
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .get();
  }

  /// Everything (including tombstones) — used by sync merge.
  Future<List<Transaction>> allRows() {
    return select(transactions).get();
  }

  Future<List<Transaction>> forAccount(
    String accountName, {
    String? accountId,
  }) {
    return (select(transactions)
          ..where((t) {
            final matchesName = t.accountFrom.equals(accountName) |
                t.accountTo.equals(accountName);
            final matchesId = accountId == null
                ? const Constant(false)
                : (t.accountFromId.equals(accountId) |
                    t.accountToId.equals(accountId));
            return t.deleted.equals(false) & (matchesName | matchesId);
          })
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .get();
  }

  Future<List<Transaction>> forLoan(String loanName) {
    return (select(transactions)
          ..where((t) =>
              t.deleted.equals(false) &
              t.linkedTo.equals(loanName) &
              t.type.equals('debtPayment'),)
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .get();
  }

  Future<List<Transaction>> forSavingsGoal(String goalName) {
    return (select(transactions)
          ..where((t) =>
              t.deleted.equals(false) &
              t.linkedTo.equals(goalName) &
              (t.type.equals('savingsDeposit') |
                  t.type.equals('savingsWithdrawal')),)
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .get();
  }
}
