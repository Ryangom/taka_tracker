import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'ious_dao.g.dart';

/// CRUD & settlement actions for the Pabo / Dibo (IOUs) ledger.
@DriftAccessor(tables: [Ious])
class IousDao extends DatabaseAccessor<AppDatabase> with _$IousDaoMixin {
  IousDao(super.db);

  Future<String> upsert({
    required String direction,
    required String personName,
    required int amount,
    required DateTime givenDate,
    DateTime? dueDate,
    bool isPaid = false,
    DateTime? paidDate,
    String? notes,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    final resolvedPaidDate = isPaid ? (paidDate ?? now) : null;
    await into(ious).insertOnConflictUpdate(
      IousCompanion.insert(
        id: rowId,
        updatedAt: now,
        deleted: const Value(false),
        direction: direction,
        personName: personName.trim(),
        amount: amount,
        givenDate: givenDate.toUtc(),
        dueDate: Value(dueDate?.toUtc()),
        isPaid: Value(isPaid),
        paidDate: Value(resolvedPaidDate?.toUtc()),
        notes: Value(notes?.trim().isEmpty == true ? null : notes?.trim()),
      ),
    );
    await db.syncDao.enqueue(entity: 'iou', entityId: rowId);
    return rowId;
  }

  /// Marks an IOU as paid on [paidDate] (defaults to now UTC).
  Future<void> markPaid(String id, {DateTime? paidDate}) async {
    final now = DateTime.now().toUtc();
    final effectivePaidDate = (paidDate ?? now).toUtc();
    await (update(ious)..where((i) => i.id.equals(id))).write(
      IousCompanion(
        isPaid: const Value(true),
        paidDate: Value(effectivePaidDate),
        updatedAt: Value(now),
      ),
    );
    await db.syncDao.enqueue(entity: 'iou', entityId: id);
  }

  /// Reopens a settled IOU back to unpaid, clearing [paidDate].
  Future<void> markUnpaid(String id) async {
    await (update(ious)..where((i) => i.id.equals(id))).write(
      IousCompanion(
        isPaid: const Value(false),
        paidDate: const Value(null),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    await db.syncDao.enqueue(entity: 'iou', entityId: id);
  }

  Future<void> softDelete(String id) async {
    await (update(ious)..where((i) => i.id.equals(id))).write(
      IousCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    await db.syncDao.enqueue(entity: 'iou', entityId: id);
  }

  Future<List<IousData>> activeIous() {
    return (select(ious)
          ..where((i) => i.deleted.equals(false))
          ..orderBy([
            (i) => OrderingTerm.asc(i.isPaid),
            (i) => OrderingTerm.desc(i.givenDate),
          ]))
        .get();
  }

  Stream<List<IousData>> watchActive() {
    return (select(ious)
          ..where((i) => i.deleted.equals(false))
          ..orderBy([
            (i) => OrderingTerm.asc(i.isPaid),
            (i) => OrderingTerm.desc(i.givenDate),
          ]))
        .watch();
  }

  Future<List<IousData>> allRows() => select(ious).get();
}
