import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'todos_dao.g.dart';

/// CRUD & completion actions for the personal To-Do list.
///
/// Tasks are intentionally independent of money: completing one only flips
/// `isDone` and never writes transactions or touches account balances.
@DriftAccessor(tables: [TodoTasks])
class TodosDao extends DatabaseAccessor<AppDatabase> with _$TodosDaoMixin {
  TodosDao(super.db);

  Future<String> upsert({
    required String title,
    String? notes,
    DateTime? dueDate,
    int? dueTimeMinutes,
    String priority = 'medium',
    bool isDone = false,
    DateTime? completedAt,
    int sortOrder = 0,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = (updatedAt ?? DateTime.now()).toUtc();
    final normalizedDueDate = dueDate == null
        ? null
        : DateTime.utc(dueDate.year, dueDate.month, dueDate.day);
    final resolvedCompletedAt = isDone ? (completedAt ?? now).toUtc() : null;
    await into(todoTasks).insertOnConflictUpdate(
      TodoTasksCompanion.insert(
        id: rowId,
        updatedAt: now,
        deleted: const Value(false),
        title: title.trim(),
        notes: Value(notes?.trim().isEmpty == true ? null : notes?.trim()),
        dueDate: Value(normalizedDueDate),
        dueTimeMinutes: Value(dueTimeMinutes),
        priority: Value(priority),
        isDone: Value(isDone),
        completedAt: Value(resolvedCompletedAt),
        sortOrder: Value(sortOrder),
      ),
    );
    await db.syncDao.enqueue(entity: 'todo', entityId: rowId);
    return rowId;
  }

  /// Toggles completion. Completing stamps [completedAt]; reopening clears it.
  Future<void> setDone(String id, bool done, {DateTime? at}) async {
    final now = DateTime.now().toUtc();
    final effectiveCompletedAt = done ? (at ?? now).toUtc() : null;
    await (update(todoTasks)..where((t) => t.id.equals(id))).write(
      TodoTasksCompanion(
        isDone: Value(done),
        completedAt: Value(effectiveCompletedAt),
        updatedAt: Value(now),
      ),
    );
    await db.syncDao.enqueue(entity: 'todo', entityId: id);
  }

  Future<void> softDelete(String id) async {
    await (update(todoTasks)..where((t) => t.id.equals(id))).write(
      TodoTasksCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    await db.syncDao.enqueue(entity: 'todo', entityId: id);
  }

  Future<List<TodoTask>> activeTasks() {
    return (select(todoTasks)..where((t) => t.deleted.equals(false))).get();
  }

  Stream<List<TodoTask>> watchActive() {
    return (select(todoTasks)
          ..where((t) => t.deleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm.asc(t.isDone),
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.desc(t.updatedAt),
          ]))
        .watch();
  }

  Future<List<TodoTask>> allRows() => select(todoTasks).get();

  Future<TodoTask?> byId(String id) {
    return (select(todoTasks)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }
}
