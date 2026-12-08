import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async => db.close());

  group('TodosDao', () {
    test('upsert inserts and updates rows and normalizes dueDate to UTC midnight',
        () async {
      final localDue = DateTime(2026, 12, 15, 18, 45);
      final localUpdated = DateTime(2026, 12, 8, 10, 0);

      final id = await db.todosDao.upsert(
        title: '  Pay electricity bill  ',
        notes: '  DESCO account  ',
        dueDate: localDue,
        dueTimeMinutes: 570,
        priority: 'high',
        sortOrder: 2,
        updatedAt: localUpdated,
      );

      final inserted = await db.todosDao.byId(id);
      expect(inserted, isNotNull);
      expect(inserted!.title, 'Pay electricity bill');
      expect(inserted.notes, 'DESCO account');
      expect(inserted.dueDate, DateTime.utc(2026, 12, 15));
      expect(inserted.dueDate!.isUtc, isTrue);
      expect(inserted.dueTimeMinutes, 570);
      expect(inserted.priority, 'high');
      expect(inserted.isDone, isFalse);
      expect(inserted.completedAt, isNull);
      expect(inserted.sortOrder, 2);
      expect(inserted.updatedAt.isUtc, isTrue);
      expect(inserted.updatedAt, localUpdated.toUtc());

      // Update the same row via upsert
      await db.todosDao.upsert(
        id: id,
        title: 'Pay DESCO bill',
        notes: '   ',
        dueDate: null,
        priority: 'low',
        sortOrder: 5,
      );

      final updated = await db.todosDao.byId(id);
      expect(updated, isNotNull);
      expect(updated!.title, 'Pay DESCO bill');
      expect(updated.notes, isNull);
      expect(updated.dueDate, isNull);
      expect(updated.priority, 'low');
      expect(updated.sortOrder, 5);
    });

    test('setDone stamps UTC completedAt and clears it when reopened', () async {
      final id = await db.todosDao.upsert(title: 'Buy groceries');

      final doneAt = DateTime(2026, 12, 8, 16, 15);
      await db.todosDao.setDone(id, true, at: doneAt);

      final completed = await db.todosDao.byId(id);
      expect(completed!.isDone, isTrue);
      expect(completed.completedAt, doneAt.toUtc());
      expect(completed.completedAt!.isUtc, isTrue);
      expect(completed.updatedAt.isUtc, isTrue);

      await db.todosDao.setDone(id, false);

      final reopened = await db.todosDao.byId(id);
      expect(reopened!.isDone, isFalse);
      expect(reopened.completedAt, isNull);
      expect(reopened.updatedAt.isUtc, isTrue);
    });

    test('softDelete hides task from activeTasks and watchActive', () async {
      final keepId = await db.todosDao.upsert(title: 'Keep me', sortOrder: 1);
      final dropId = await db.todosDao.upsert(title: 'Drop me', sortOrder: 0);

      final streamEvents = <List<TodoTask>>[];
      final sub = db.todosDao.watchActive().listen(streamEvents.add);
      await pumpEventQueue();

      expect((await db.todosDao.activeTasks()).map((t) => t.id).toSet(), {
        keepId,
        dropId,
      });

      await db.todosDao.softDelete(dropId);
      await pumpEventQueue();

      final active = await db.todosDao.activeTasks();
      expect(active.map((t) => t.id).toList(), [keepId]);

      final deletedRow = await db.todosDao.byId(dropId);
      expect(deletedRow!.deleted, isTrue);
      expect(deletedRow.updatedAt.isUtc, isTrue);

      expect(streamEvents.last.map((t) => t.id).toList(), [keepId]);
      await sub.cancel();
    });

    test('watchActive orders open tasks first, then sortOrder, then updatedAt desc',
        () async {
      final t1 = DateTime.utc(2026, 12, 8, 9, 0);
      final t2 = DateTime.utc(2026, 12, 8, 10, 0);

      final doneId = await db.todosDao.upsert(
        title: 'Done task',
        isDone: true,
        sortOrder: 0,
        updatedAt: t2,
      );
      final openLaterId = await db.todosDao.upsert(
        title: 'Open sort 1',
        sortOrder: 1,
        updatedAt: t2,
      );
      final openOlderId = await db.todosDao.upsert(
        title: 'Open sort 0 older',
        sortOrder: 0,
        updatedAt: t1,
      );
      final openNewerId = await db.todosDao.upsert(
        title: 'Open sort 0 newer',
        sortOrder: 0,
        updatedAt: t2,
      );

      final watched = await db.todosDao.watchActive().first;
      expect(watched.map((t) => t.id).toList(), [
        openNewerId,
        openOlderId,
        openLaterId,
        doneId,
      ]);
    });

    test('upsert, setDone, and softDelete enqueue todo entries in syncOutbox',
        () async {
      final id = await db.todosDao.upsert(title: 'Sync task');
      await db.todosDao.setDone(id, true);
      await db.todosDao.softDelete(id);

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.length, 3);
      expect(outbox.every((e) => e.entity == 'todo' && e.entityId == id), isTrue);
    });
  });
}
