import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'savings_dao.g.dart';

@DriftAccessor(tables: [SavingsGoals])
class SavingsDao extends DatabaseAccessor<AppDatabase>
    with _$SavingsDaoMixin {
  SavingsDao(super.db);

  Future<String> upsert({
    required String name,
    required int target,
    int openingSaved = 0,
    required DateTime targetDate,
    String? notes,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    await into(savingsGoals).insertOnConflictUpdate(
      SavingsGoalsCompanion.insert(
        id: rowId,
        updatedAt: now,
        name: name,
        target: target,
        openingSaved: Value(openingSaved),
        targetDate: targetDate,
        notes: Value(notes),
      ),
    );
    await db.syncDao.enqueue(entity: 'savingsGoal', entityId: rowId);
    return rowId;
  }

  /// Case-insensitive duplicate name check among active savings goals.
  Future<bool> existsByName(String name, {String? excludeId}) async {
    final rows = await activeGoals();
    final target = name.trim().toLowerCase();
    return rows.any(
      (g) => g.id != excludeId && g.name.trim().toLowerCase() == target,
    );
  }

  /// Atomically renames a savings goal and updates every referencing
  /// deposit/withdrawal transaction (`linkedTo`) plus bumps `updatedAt`.
  Future<void> renameWithCascade(String oldName, String newName) async {
    final now = DateTime.now().toUtc();
    await transaction(() async {
      final matching = await (select(savingsGoals)
            ..where((g) => g.name.equals(oldName)))
          .get();
      final txnRows = db.update(db.transactions)
        ..where(
          (t) =>
              (t.type.equals('savingsDeposit') |
                  t.type.equals('savingsWithdrawal')) &
              t.linkedTo.equals(oldName),
        );
      await txnRows.write(
        TransactionsCompanion(
          linkedTo: Value(newName),
          updatedAt: Value(now),
        ),
      );
      final goalRows = update(savingsGoals)
        ..where((g) => g.name.equals(oldName));
      await goalRows.write(
        SavingsGoalsCompanion(
          name: Value(newName),
          updatedAt: Value(now),
        ),
      );
      for (final g in matching) {
        await db.syncDao.enqueue(entity: 'savingsGoal', entityId: g.id);
      }
    });
  }

  Future<void> softDelete(String id) async {
    await (update(savingsGoals)..where((g) => g.id.equals(id))).write(
      SavingsGoalsCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
    await db.syncDao.enqueue(entity: 'savingsGoal', entityId: id);
  }

  Future<List<SavingsGoal>> activeGoals() {
    return (select(savingsGoals)..where((g) => g.deleted.equals(false))).get();
  }

  Stream<List<SavingsGoal>> watchActive() {
    return (select(savingsGoals)..where((g) => g.deleted.equals(false)))
        .watch();
  }

  Future<List<SavingsGoal>> allRows() => select(savingsGoals).get();
}
