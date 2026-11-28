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
    return rowId;
  }

  Future<void> softDelete(String id) async {
    await (update(loans)..where((l) => l.id.equals(id))).write(
      LoansCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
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
