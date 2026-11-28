import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../seed/seed_data_builder.dart';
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
    await db.syncDao.enqueue(entity: 'budgetLine', entityId: rowId);
    return rowId;
  }

  /// Case-insensitive duplicate category check among active budget lines.
  Future<bool> existsByCategory(String category, {String? excludeId}) async {
    final rows = await activeLines();
    final target = category.trim().toLowerCase();
    return rows.any(
      (b) => b.id != excludeId && b.category.trim().toLowerCase() == target,
    );
  }

  /// Seeds standard BDT budget lines when none exist. Idempotent.
  Future<void> seedDefaultBudgets() async {
    final existing = await activeLines();
    if (existing.isNotEmpty) return;
    final now = DateTime.now().toUtc();
    final seededIds = <String>[];
    await transaction(() async {
      await batch((b) {
        for (final line in SeedData.budgetLines()) {
          final id = const Uuid().v4();
          seededIds.add(id);
          b.insert(
            budgetLines,
            BudgetLinesCompanion.insert(
              id: id,
              updatedAt: now,
              category: line.category,
              monthlyBudget: line.monthlyBudget,
            ),
          );
        }
      });
      for (final id in seededIds) {
        await db.syncDao.enqueue(entity: 'budgetLine', entityId: id);
      }
    });
  }

  Future<void> softDelete(String id) async {
    await (update(budgetLines)..where((b) => b.id.equals(id))).write(
      BudgetLinesCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
    await db.syncDao.enqueue(entity: 'budgetLine', entityId: id);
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
