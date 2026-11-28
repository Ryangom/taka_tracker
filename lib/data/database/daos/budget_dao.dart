import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'budget_dao.g.dart';

@DriftAccessor(tables: [BudgetLines])
class BudgetDao extends DatabaseAccessor<AppDatabase> with _$BudgetDaoMixin {
  BudgetDao(super.db);

  Future<String> upsert({
    required String category,
    required int monthlyBudget,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    await into(budgetLines).insertOnConflictUpdate(
      BudgetLinesCompanion.insert(
        id: rowId,
        updatedAt: now,
        category: category,
        monthlyBudget: monthlyBudget,
      ),
    );
    return rowId;
  }

  Future<void> softDelete(String id) async {
    await (update(budgetLines)..where((b) => b.id.equals(id))).write(
      BudgetLinesCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
  }

  Future<List<BudgetLine>> activeLines() {
    return (select(budgetLines)..where((b) => b.deleted.equals(false))).get();
  }

  Stream<List<BudgetLine>> watchActive() {
    return (select(budgetLines)..where((b) => b.deleted.equals(false)))
        .watch();
  }

  Future<List<BudgetLine>> allRows() => select(budgetLines).get();
}
