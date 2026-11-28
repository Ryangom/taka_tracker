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
    return rowId;
  }

  Future<void> softDelete(String id) async {
    await (update(savingsGoals)..where((g) => g.id.equals(id))).write(
      SavingsGoalsCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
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
