import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'sync_dao.g.dart';

/// Manages the local sync outbox (pending local mutations) and sync logs.
@DriftAccessor(tables: [SyncOutbox, SyncLogs])
class SyncDao extends DatabaseAccessor<AppDatabase> with _$SyncDaoMixin {
  SyncDao(super.db);

  /// Records a pending local mutation for the next sync push.
  Future<void> enqueue({
    required String entity,
    required String entityId,
  }) async {
    await into(syncOutbox).insert(
      SyncOutboxCompanion.insert(
        queuedAt: DateTime.now().toUtc(),
        entity: entity,
        entityId: entityId,
      ),
    );
  }

  /// Watches the current number of pending local changes in the outbox.
  Stream<int> watchPendingCount() {
    final countExp = syncOutbox.id.count();
    final query = selectOnly(syncOutbox)..addColumns([countExp]);
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// Returns the current number of pending local changes in the outbox.
  Future<int> pendingCount() async {
    final countExp = syncOutbox.id.count();
    final query = selectOnly(syncOutbox)..addColumns([countExp]);
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// Removes all pending outbox entries (called after a successful push).
  Future<void> clearOutbox() async {
    await delete(syncOutbox).go();
  }

  /// Returns the highest queued `syncOutbox.id`, or `null` when empty.
  ///
  /// Captured right before a sync reads local tables so that only entries
  /// queued up to that watermark are acknowledged after a successful push.
  Future<int?> latestOutboxId() async {
    final maxExp = syncOutbox.id.max();
    final query = selectOnly(syncOutbox)..addColumns([maxExp]);
    final row = await query.getSingle();
    return row.read(maxExp);
  }

  /// Deletes only outbox rows with `id <= maxId`, preserving later entries
  /// that were queued while the sync was awaiting network I/O.
  Future<void> clearOutboxUpTo(int maxId) async {
    await (delete(syncOutbox)..where((o) => o.id.isSmallerOrEqualValue(maxId)))
        .go();
  }

  /// Returns all outbox rows with `id <= maxId`, ordered oldest-first.
  ///
  /// Snapshotting the outbox at the same watermark used by
  /// [clearOutboxUpTo] lets an incremental push target exactly the entities
  /// that were dirty when the round started.
  Future<List<SyncOutboxData>> entriesUpTo(int maxId) async {
    return (select(syncOutbox)
          ..where((o) => o.id.isSmallerOrEqualValue(maxId))
          ..orderBy([(o) => OrderingTerm.asc(o.id)]))
        .get();
  }

  /// Watches the most recent sync log entries ordered newest-first.
  Stream<List<SyncLog>> watchRecentLogs({int limit = 50}) {
    return (select(syncLogs)
          ..orderBy([
            (l) => OrderingTerm.desc(l.at),
            (l) => OrderingTerm.desc(l.id),
          ])
          ..limit(limit))
        .watch();
  }

  /// Retains only the newest [keep] sync log rows and deletes older ones.
  Future<void> pruneOldLogs({int keep = 100}) async {
    await transaction(() async {
      if (keep <= 0) {
        await delete(syncLogs).go();
        return;
      }
      final keepRows = await (select(syncLogs)
            ..orderBy([
              (l) => OrderingTerm.desc(l.at),
              (l) => OrderingTerm.desc(l.id),
            ])
            ..limit(keep))
          .get();
      if (keepRows.length < keep) return;
      final keepIds = keepRows.map((l) => l.id).toList();
      await (delete(syncLogs)..where((l) => l.id.isNotIn(keepIds))).go();
    });
  }
}
