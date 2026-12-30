import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'ious_dao.g.dart';

/// Combined parent [IousData] row with its active partial payments (newest first).
class IouWithPayments {
  const IouWithPayments({
    required this.iou,
    required this.payments,
  });

  final IousData iou;
  final List<IouPayment> payments;
}

/// CRUD, partial-payment & settlement actions for the Pabo / Dibo (IOUs) ledger.
@DriftAccessor(tables: [Ious, IouPayments])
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
    return db.transaction(() async {
      final rowId = id ?? const Uuid().v4();
      final now = updatedAt ?? DateTime.now().toUtc();

      var effectiveIsPaid = isPaid;
      DateTime? effectivePaidDate = isPaid ? (paidDate ?? now) : null;

      if (id != null) {
        final existingPayments = await paymentsForIou(rowId);
        if (existingPayments.isNotEmpty) {
          final totalPaid = existingPayments.fold<int>(
            0,
            (sum, p) => sum + p.amount,
          );
          if (totalPaid >= amount) {
            effectiveIsPaid = true;
            effectivePaidDate =
                paidDate ?? _latestPaidDate(existingPayments) ?? now;
          } else if (!isPaid) {
            effectiveIsPaid = false;
            effectivePaidDate = null;
          }
        }
      }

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
          isPaid: Value(effectiveIsPaid),
          paidDate: Value(effectivePaidDate?.toUtc()),
          notes: Value(notes?.trim().isEmpty == true ? null : notes?.trim()),
        ),
      );
      await db.syncDao.enqueue(entity: 'iou', entityId: rowId);
      return rowId;
    });
  }

  /// Records a partial (or final) payment against [iouId].
  ///
  /// When total active payments reach or exceed the parent IOU's amount, the
  /// parent entry is automatically marked paid with the latest payment date.
  Future<String> addPayment({
    required String iouId,
    required int amount,
    required DateTime paidDate,
    String? notes,
    String? id,
    DateTime? updatedAt,
  }) async {
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Must be > 0');
    }
    return db.transaction(() async {
      final parent = await (select(ious)
            ..where((i) => i.id.equals(iouId) & i.deleted.equals(false)))
          .getSingleOrNull();
      if (parent == null) {
        throw StateError('IOU entry not found for payment: $iouId');
      }

      final paymentId = id ?? const Uuid().v4();
      final now = (updatedAt ?? DateTime.now()).toUtc();
      final trimmedNotes = notes?.trim();

      await into(iouPayments).insertOnConflictUpdate(
        IouPaymentsCompanion.insert(
          id: paymentId,
          updatedAt: now,
          deleted: const Value(false),
          iouId: iouId,
          amount: amount,
          paidDate: paidDate.toUtc(),
          notes: Value(trimmedNotes?.isEmpty == true ? null : trimmedNotes),
        ),
      );
      await db.syncDao.enqueue(entity: 'iouPayment', entityId: paymentId);

      final activePayments = await paymentsForIou(iouId);
      final totalPaid = activePayments.fold<int>(0, (sum, p) => sum + p.amount);
      if (totalPaid >= parent.amount) {
        final latestDate = _latestPaidDate(activePayments) ?? paidDate.toUtc();
        await (update(ious)..where((i) => i.id.equals(iouId))).write(
          IousCompanion(
            isPaid: const Value(true),
            paidDate: Value(latestDate),
            updatedAt: Value(now),
          ),
        );
        await db.syncDao.enqueue(entity: 'iou', entityId: iouId);
      }

      return paymentId;
    });
  }

  /// Soft-deletes a payment and reopens the parent IOU if its remaining active
  /// payments no longer cover the full amount.
  Future<void> deletePayment(String paymentId) async {
    await db.transaction(() async {
      final payment = await (select(iouPayments)
            ..where((p) => p.id.equals(paymentId)))
          .getSingleOrNull();
      if (payment == null || payment.deleted) return;

      final now = DateTime.now().toUtc();
      await (update(iouPayments)..where((p) => p.id.equals(paymentId))).write(
        IouPaymentsCompanion(
          deleted: const Value(true),
          updatedAt: Value(now),
        ),
      );
      await db.syncDao.enqueue(entity: 'iouPayment', entityId: paymentId);

      final parent = await (select(ious)
            ..where(
              (i) => i.id.equals(payment.iouId) & i.deleted.equals(false),
            ))
          .getSingleOrNull();
      if (parent == null) return;

      final remaining = await paymentsForIou(payment.iouId);
      final totalPaid = remaining.fold<int>(0, (sum, p) => sum + p.amount);

      if (parent.isPaid && totalPaid < parent.amount) {
        await (update(ious)..where((i) => i.id.equals(parent.id))).write(
          IousCompanion(
            isPaid: const Value(false),
            paidDate: const Value(null),
            updatedAt: Value(now),
          ),
        );
        await db.syncDao.enqueue(entity: 'iou', entityId: parent.id);
      } else if (parent.isPaid && remaining.isNotEmpty) {
        final latestDate = _latestPaidDate(remaining);
        if (latestDate != null && parent.paidDate?.toUtc() != latestDate) {
          await (update(ious)..where((i) => i.id.equals(parent.id))).write(
            IousCompanion(
              paidDate: Value(latestDate),
              updatedAt: Value(now),
            ),
          );
          await db.syncDao.enqueue(entity: 'iou', entityId: parent.id);
        }
      }
    });
  }

  /// Marks an IOU as paid on [paidDate] (defaults to now UTC).
  ///
  /// When partial payments already exist, records a final settlement payment
  /// for the remaining balance so payment history sums up cleanly.
  Future<void> markPaid(String id, {DateTime? paidDate}) async {
    await db.transaction(() async {
      final now = DateTime.now().toUtc();
      final effectivePaidDate = (paidDate ?? now).toUtc();

      final parent = await (select(ious)..where((i) => i.id.equals(id)))
          .getSingleOrNull();
      if (parent != null) {
        final activePayments = await paymentsForIou(id);
        if (activePayments.isNotEmpty) {
          final totalPaid =
              activePayments.fold<int>(0, (sum, p) => sum + p.amount);
          final remaining = parent.amount - totalPaid;
          if (remaining > 0) {
            final settlementId = const Uuid().v4();
            await into(iouPayments).insert(
              IouPaymentsCompanion.insert(
                id: settlementId,
                updatedAt: now,
                deleted: const Value(false),
                iouId: id,
                amount: remaining,
                paidDate: effectivePaidDate,
                notes: const Value('Final settlement'),
              ),
            );
            await db.syncDao.enqueue(
              entity: 'iouPayment',
              entityId: settlementId,
            );
          }
        }
      }

      await (update(ious)..where((i) => i.id.equals(id))).write(
        IousCompanion(
          isPaid: const Value(true),
          paidDate: Value(effectivePaidDate),
          updatedAt: Value(now),
        ),
      );
      await db.syncDao.enqueue(entity: 'iou', entityId: id);
    });
  }

  /// Reopens a settled IOU back to unpaid, clearing [paidDate].
  /// When [clearPayments] is `true`, soft-deletes all recorded partial payments.
  Future<void> markUnpaid(String id, {bool clearPayments = true}) async {
    await db.transaction(() async {
      final now = DateTime.now().toUtc();
      if (clearPayments) {
        await _softDeletePaymentsForIou(id, now);
      }
      await (update(ious)..where((i) => i.id.equals(id))).write(
        IousCompanion(
          isPaid: const Value(false),
          paidDate: const Value(null),
          updatedAt: Value(now),
        ),
      );
      await db.syncDao.enqueue(entity: 'iou', entityId: id);
    });
  }

  Future<void> softDelete(String id) async {
    await db.transaction(() async {
      final now = DateTime.now().toUtc();
      await _softDeletePaymentsForIou(id, now);
      await (update(ious)..where((i) => i.id.equals(id))).write(
        IousCompanion(
          deleted: const Value(true),
          updatedAt: Value(now),
        ),
      );
      await db.syncDao.enqueue(entity: 'iou', entityId: id);
    });
  }

  Future<void> _softDeletePaymentsForIou(String iouId, DateTime now) async {
    final activePayments = await paymentsForIou(iouId);
    for (final p in activePayments) {
      await (update(iouPayments)..where((row) => row.id.equals(p.id))).write(
        IouPaymentsCompanion(
          deleted: const Value(true),
          updatedAt: Value(now),
        ),
      );
      await db.syncDao.enqueue(entity: 'iouPayment', entityId: p.id);
    }
  }

  DateTime? _latestPaidDate(List<IouPayment> payments) {
    if (payments.isEmpty) return null;
    DateTime latest = payments.first.paidDate.toUtc();
    for (final p in payments.skip(1)) {
      final d = p.paidDate.toUtc();
      if (d.isAfter(latest)) latest = d;
    }
    return latest;
  }

  Future<List<IouPayment>> paymentsForIou(String iouId) {
    return (select(iouPayments)
          ..where((p) => p.iouId.equals(iouId) & p.deleted.equals(false))
          ..orderBy([
            (p) => OrderingTerm.desc(p.paidDate),
            (p) => OrderingTerm.desc(p.updatedAt),
          ]))
        .get();
  }

  Future<List<IouPayment>> allPaymentRows() => select(iouPayments).get();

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

  Stream<List<IouWithPayments>> watchActiveWithPayments() {
    final query = select(ious).join([
      leftOuterJoin(
        iouPayments,
        iouPayments.iouId.equalsExp(ious.id) &
            iouPayments.deleted.equals(false),
      ),
    ])
      ..where(ious.deleted.equals(false))
      ..orderBy([
        OrderingTerm.asc(ious.isPaid),
        OrderingTerm.desc(ious.givenDate),
        OrderingTerm.desc(iouPayments.paidDate),
        OrderingTerm.desc(iouPayments.updatedAt),
      ]);

    return query.watch().map((rows) {
      final grouped = <String, _IouGroup>{};
      for (final row in rows) {
        final iou = row.readTable(ious);
        final payment = row.readTableOrNull(iouPayments);
        final group = grouped.putIfAbsent(iou.id, () => _IouGroup(iou));
        if (payment != null) {
          group.payments.add(payment);
        }
      }
      return [
        for (final g in grouped.values)
          IouWithPayments(iou: g.iou, payments: g.payments),
      ];
    });
  }

  Future<List<IousData>> allRows() => select(ious).get();
}

class _IouGroup {
  _IouGroup(this.iou);

  final IousData iou;
  final List<IouPayment> payments = <IouPayment>[];
}
