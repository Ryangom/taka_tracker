import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'loans_dao.g.dart';

@DriftAccessor(tables: [Loans])
class LoansDao extends DatabaseAccessor<AppDatabase> with _$LoansDaoMixin {
  LoansDao(super.db);

  Future<String> upsert({
    required String name,
    required String type,
    required int monthlyEmi,
    required DateTime firstDueDate,
    required int installmentsRemainingAtStart,
    String? notes,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    await into(loans).insertOnConflictUpdate(
      LoansCompanion.insert(
        id: rowId,
        updatedAt: now,
        name: name,
        type: type,
        monthlyEmi: monthlyEmi,
        firstDueDate: firstDueDate,
        installmentsRemainingAtStart: installmentsRemainingAtStart,
        notes: Value(notes),
      ),
    );
    await db.syncDao.enqueue(entity: 'loan', entityId: rowId);
    return rowId;
  }

  /// Case-insensitive duplicate name check among active loans.
  Future<bool> existsByName(String name, {String? excludeId}) async {
    final rows = await activeLoans();
    final target = name.trim().toLowerCase();
    return rows.any(
      (l) => l.id != excludeId && l.name.trim().toLowerCase() == target,
    );
  }

  /// Atomically renames a loan and updates every referencing debt-payment
  /// transaction (`linkedTo`) plus bumps `updatedAt`.
  Future<void> renameWithCascade(String oldName, String newName) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      final matching = await (select(loans)
            ..where((l) => l.name.equals(oldName)))
          .get();
      final affectedTxns = await (db.select(db.transactions)
            ..where(
              (t) => t.type.equals('debtPayment') & t.linkedTo.equals(oldName),
            ))
          .get();
      final txnRows = db.update(db.transactions)
        ..where(
          (t) => t.type.equals('debtPayment') & t.linkedTo.equals(oldName),
        );
      await txnRows.write(
        TransactionsCompanion(
          linkedTo: Value(newName),
          updatedAt: Value(now),
        ),
      );
      final loanRows = update(loans)..where((l) => l.name.equals(oldName));
      await loanRows.write(
        LoansCompanion(
          name: Value(newName),
          updatedAt: Value(now),
        ),
      );
      for (final l in matching) {
        await db.syncDao.enqueue(entity: 'loan', entityId: l.id);
      }
      for (final t in affectedTxns) {
        await db.syncDao.enqueue(entity: 'transaction', entityId: t.id);
      }
    });
  }

  Future<void> softDelete(String id) async {
    await (update(loans)..where((l) => l.id.equals(id))).write(
      LoansCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
    await db.syncDao.enqueue(entity: 'loan', entityId: id);
  }

  Future<List<Loan>> activeLoans() {
    return (select(loans)..where((l) => l.deleted.equals(false))).get();
  }

  Stream<List<Loan>> watchActive() {
    return (select(loans)..where((l) => l.deleted.equals(false))).watch();
  }

  Future<List<Loan>> allRows() => select(loans).get();

  Future<Loan?> byName(String name) {
    return (select(loans)
          ..where((l) => l.deleted.equals(false) & l.name.equals(name)))
        .getSingleOrNull();
  }
}
