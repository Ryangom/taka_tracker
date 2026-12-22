import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'sms_dao.g.dart';

/// Local SMS ingestion inbox. Uniqueness is enforced by the `fingerprint`
/// primary key; rejected rows are kept (with `rawBody` cleared) so rescans
/// never resurrect them and raw SMS text does not linger on disk.
@DriftAccessor(tables: [SmsMessages])
class SmsDao extends DatabaseAccessor<AppDatabase> with _$SmsDaoMixin {
  SmsDao(super.db);

  Future<SmsMessage?> byFingerprint(String fingerprint) => (select(smsMessages)
        ..where((s) => s.fingerprint.equals(fingerprint)))
      .getSingleOrNull();

  /// Inserts a new row; returns `false` (no-op) when the fingerprint exists.
  Future<bool> insertIfNew(SmsMessagesCompanion row) async {
    final fp = row.fingerprint.value;
    if (await byFingerprint(fp) != null) return false;
    await into(smsMessages).insert(row, mode: InsertMode.insertOrIgnore);
    return true;
  }

  Stream<List<SmsMessage>> watchPending() => (select(smsMessages)
        ..where((s) => s.status.equals('pending'))
        ..orderBy([(s) => OrderingTerm.desc(s.occurredAt)]))
      .watch();

  /// Marks the SMS accepted and wipes `rawBody` for data minimization.
  Future<void> markAccepted(String fingerprint, String transactionId) =>
      (update(smsMessages)..where((s) => s.fingerprint.equals(fingerprint)))
          .write(
        SmsMessagesCompanion(
          status: const Value('accepted'),
          transactionId: Value(transactionId),
          rawBody: const Value(''),
        ),
      );

  /// Marks the SMS rejected and wipes `rawBody` for data minimization.
  Future<void> markRejected(String fingerprint) =>
      (update(smsMessages)..where((s) => s.fingerprint.equals(fingerprint)))
          .write(
        const SmsMessagesCompanion(
          status: Value('rejected'),
          rawBody: Value(''),
        ),
      );
}
