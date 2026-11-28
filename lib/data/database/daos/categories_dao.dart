import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../seed/default_categories.dart';
import '../database.dart';
import '../tables.dart';

part 'categories_dao.g.dart';

/// CRUD + cascade rename for custom & system categories.
@DriftAccessor(tables: [Categories])
class CategoriesDao extends DatabaseAccessor<AppDatabase>
    with _$CategoriesDaoMixin {
  CategoriesDao(super.db);

  Future<String> upsert({
    required String name,
    required String kind,
    required String iconKey,
    required int colorValue,
    int sortOrder = 0,
    bool isSystem = false,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    await into(categories).insertOnConflictUpdate(
      CategoriesCompanion.insert(
        id: rowId,
        updatedAt: now,
        name: name,
        kind: kind,
        iconKey: iconKey,
        colorValue: colorValue,
        sortOrder: Value(sortOrder),
        isSystem: Value(isSystem),
      ),
    );
    await db.syncDao.enqueue(entity: 'category', entityId: rowId);
    return rowId;
  }

  Future<void> softDelete(String id) async {
    await (update(categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
    await db.syncDao.enqueue(entity: 'category', entityId: id);
  }

  Future<List<Category>> activeCategories() {
    return (select(categories)
          ..where((c) => c.deleted.equals(false))
          ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
        .get();
  }

  Stream<List<Category>> watchActive() {
    return (select(categories)
          ..where((c) => c.deleted.equals(false))
          ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]))
        .watch();
  }

  Future<List<Category>> allRows() => select(categories).get();

  /// Case-insensitive duplicate name check within a kind (or across all when
  /// [kind] is null).
  Future<bool> existsByName(
    String name, {
    String? kind,
    String? excludeId,
  }) async {
    final rows = await activeCategories();
    final target = name.trim().toLowerCase();
    return rows.any((c) {
      if (excludeId != null && c.id == excludeId) return false;
      if (kind != null && c.kind != kind) return false;
      return c.name.trim().toLowerCase() == target;
    });
  }

  /// Seeds the 20 default BDT categories when none exist. Idempotent.
  Future<void> seedDefaultsIfEmpty() async {
    final existing = await activeCategories();
    if (existing.isNotEmpty) return;
    final now = DateTime.now().toUtc();
    final seededIds = <String>[];
    await transaction(() async {
      await batch((b) {
        for (final c in defaultCategories) {
          final id = const Uuid().v4();
          seededIds.add(id);
          b.insert(
            categories,
            CategoriesCompanion.insert(
              id: id,
              updatedAt: now,
              name: c.name,
              kind: c.kind.name,
              iconKey: c.iconKey,
              colorValue: c.colorValue,
              sortOrder: Value(c.sortOrder),
              isSystem: const Value(true),
            ),
          );
        }
      });
      for (final id in seededIds) {
        await db.syncDao.enqueue(entity: 'category', entityId: id);
      }
    });
  }

  /// Atomically renames a category and updates every referencing row
  /// (Transactions, BudgetLines, RecurringRules) plus bumps `updatedAt`.
  Future<void> renameWithCascade(String oldName, String newName) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      final matching = await (select(categories)
            ..where((c) => c.name.equals(oldName)))
          .get();
      final txnRows = db.update(db.transactions)
        ..where((t) => t.category.equals(oldName));
      await txnRows.write(TransactionsCompanion(
        category: Value(newName),
        updatedAt: Value(now),
      ),);
      final budgetRows = db.update(db.budgetLines)
        ..where((b) => b.category.equals(oldName));
      await budgetRows.write(BudgetLinesCompanion(
        category: Value(newName),
        updatedAt: Value(now),
      ),);
      final ruleRows = db.update(db.recurringRules)
        ..where((r) => r.category.equals(oldName));
      await ruleRows.write(RecurringRulesCompanion(
        category: Value(newName),
        updatedAt: Value(now),
      ),);
      final catRows = update(categories)
        ..where((c) => c.name.equals(oldName));
      await catRows.write(CategoriesCompanion(
        name: Value(newName),
        updatedAt: Value(now),
      ),);
      for (final c in matching) {
        await db.syncDao.enqueue(entity: 'category', entityId: c.id);
      }
    });
  }
}