import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/onesync/sync_merger.dart';

class _PayloadRow extends VersionedRow {
  const _PayloadRow(
    super.id,
    super.updatedAt,
    super.deleted,
    this.payload,
  );

  final String payload;

  bool contentEquals(_PayloadRow o) =>
      id == o.id && deleted == o.deleted && payload == o.payload;
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async => db.close());

  test(
    'DAO writes and soft-deletes increment outbox pendingCount and emit on watchPendingCount',
    () async {
      final emitted = <int>[];
      final sub = db.syncDao.watchPendingCount().listen(emitted.add);

      expect(await db.syncDao.pendingCount(), 0);

      final txnId = await db.transactionsDao.upsert(
        date: DateTime.utc(2026, 11, 28),
        type: 'expense',
        category: 'Food',
        accountFrom: 'Cash',
        amount: 25000,
      );
      expect(await db.syncDao.pendingCount(), 1);

      await db.transactionsDao.softDelete(txnId);
      expect(await db.syncDao.pendingCount(), 2);

      final accountId = await db.accountsDao.upsert(
        name: 'Cash',
        type: 'cash',
        openingBalance: 100000,
      );
      expect(await db.syncDao.pendingCount(), 3);

      await db.accountsDao.renameWithCascade('Cash', 'Wallet');
      expect(await db.syncDao.pendingCount(), 4);

      await db.accountsDao.softDelete(accountId);
      expect(await db.syncDao.pendingCount(), 5);

      final loanId = await db.loansDao.upsert(
        name: 'Car Loan',
        type: 'EMI',
        monthlyEmi: 1500000,
        firstDueDate: DateTime.utc(2026, 12, 1),
        installmentsRemainingAtStart: 12,
      );
      expect(await db.syncDao.pendingCount(), 6);

      await db.loansDao.renameWithCascade('Car Loan', 'Auto Loan');
      expect(await db.syncDao.pendingCount(), 7);

      await db.loansDao.softDelete(loanId);
      expect(await db.syncDao.pendingCount(), 8);

      final goalId = await db.savingsDao.upsert(
        name: 'Emergency',
        target: 50000000,
        targetDate: DateTime.utc(2027, 12, 31),
      );
      expect(await db.syncDao.pendingCount(), 9);

      await db.savingsDao.renameWithCascade('Emergency', 'Safety Net');
      expect(await db.syncDao.pendingCount(), 10);

      await db.savingsDao.softDelete(goalId);
      expect(await db.syncDao.pendingCount(), 11);

      final budgetId = await db.budgetDao.upsert(
        category: 'Food',
        monthlyBudget: 1500000,
      );
      expect(await db.syncDao.pendingCount(), 12);

      await db.budgetDao.softDelete(budgetId);
      expect(await db.syncDao.pendingCount(), 13);

      final categoryId = await db.categoriesDao.upsert(
        name: 'Coffee',
        kind: 'expense',
        iconKey: 'coffee',
        colorValue: 0xFF795548,
      );
      expect(await db.syncDao.pendingCount(), 14);

      await db.categoriesDao.renameWithCascade('Coffee', 'Cafe');
      expect(await db.syncDao.pendingCount(), 15);

      await db.categoriesDao.softDelete(categoryId);
      expect(await db.syncDao.pendingCount(), 16);

      final ruleId = await db.recurringDao.upsert(
        title: 'Internet',
        type: 'expense',
        category: 'Utilities',
        accountFrom: 'Wallet',
        amount: 120000,
        frequency: 'monthly',
        nextDueDate: DateTime.utc(2026, 12, 5),
      );
      expect(await db.syncDao.pendingCount(), 17);

      await db.recurringDao.markPosted(
        ruleId,
        from: DateTime.utc(2026, 12, 5),
      );
      expect(await db.syncDao.pendingCount(), 18);

      await db.recurringDao.softDelete(ruleId);
      expect(await db.syncDao.pendingCount(), 19);

      await db.settingsDao.put('themeMode', 'dark');
      expect(await db.syncDao.pendingCount(), 20);

      // Pump microtasks/event queue so stream listener receives latest count.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(emitted, isNotEmpty);
      expect(emitted.last, 20);

      await sub.cancel();
    },
  );

  test(
    'device-local settings and queueOutbox: false do not increment outbox',
    () async {
      expect(await db.syncDao.pendingCount(), 0);

      await db.settingsDao.put('lastSyncAt', '2026-11-28T10:00:00Z');
      expect(await db.syncDao.pendingCount(), 0);

      await db.settingsDao.put('themeMode', 'light', queueOutbox: false);
      expect(await db.syncDao.pendingCount(), 0);

      await db.settingsDao.put('currency', 'BDT');
      expect(await db.syncDao.pendingCount(), 1);
    },
  );

  test('clearOutbox resets pending count to 0', () async {
    await db.syncDao.enqueue(entity: 'transaction', entityId: 'tx-1');
    await db.syncDao.enqueue(entity: 'account', entityId: 'acc-1');
    expect(await db.syncDao.pendingCount(), 2);

    await db.syncDao.clearOutbox();
    expect(await db.syncDao.pendingCount(), 0);
  });

  test('latestOutboxId returns null when empty and the highest id otherwise',
      () async {
    expect(await db.syncDao.latestOutboxId(), isNull);

    await db.syncDao.enqueue(entity: 'transaction', entityId: 'tx-1');
    final first = await db.syncDao.latestOutboxId();
    expect(first, isNotNull);

    await db.syncDao.enqueue(entity: 'account', entityId: 'acc-1');
    final second = await db.syncDao.latestOutboxId();
    expect(second, greaterThan(first!));
  });

  test('clearOutboxUpTo preserves entries queued after the watermark',
      () async {
    await db.syncDao.enqueue(entity: 'transaction', entityId: 'tx-1');
    await db.syncDao.enqueue(entity: 'account', entityId: 'acc-1');
    final watermark = await db.syncDao.latestOutboxId();
    expect(watermark, isNotNull);

    // Simulate a local write queued while sync awaited network I/O.
    await db.syncDao.enqueue(entity: 'loan', entityId: 'loan-1');
    expect(await db.syncDao.pendingCount(), 3);

    await db.syncDao.clearOutboxUpTo(watermark!);

    expect(await db.syncDao.pendingCount(), 1);
    final remaining = await db.select(db.syncOutbox).get();
    expect(remaining.single.entity, 'loan');
    expect(remaining.single.entityId, 'loan-1');
    expect(await db.syncDao.latestOutboxId(), greaterThan(watermark));
  });

  test(
      'SyncMerger.diffToApply applies equal-timestamp rows only when content differs',
      () {
    const merger = SyncMerger();
    final ts = DateTime.utc(2026, 12, 1, 10, 0, 0);

    final baseline = <_PayloadRow>[
      _PayloadRow('same', ts, false, 'unchanged'),
      _PayloadRow('conflict', ts, false, 'local'),
    ];
    final merged = <_PayloadRow>[
      _PayloadRow('same', ts, false, 'unchanged'),
      _PayloadRow('conflict', ts, false, 'remote'),
      _PayloadRow('new', ts, false, 'fresh'),
    ];

    final toApply = merger.diffToApply(
      baseline,
      merged,
      sameContent: (a, b) => a.contentEquals(b),
    );

    expect(toApply.map((r) => r.id).toSet(), {'conflict', 'new'});
    expect(
      toApply.singleWhere((r) => r.id == 'conflict').payload,
      'remote',
    );
  });

  test('pruneOldLogs keeps only the 5 newest entries', () async {
    final base = DateTime.utc(2026, 11, 28, 10, 0, 0);
    for (var i = 0; i < 10; i++) {
      await db.into(db.syncLogs).insert(
            SyncLogsCompanion.insert(
              at: base.add(Duration(minutes: i)),
              result: 'ok',
              rowsPushed: Value(i),
              message: Value('log-$i'),
            ),
          );
    }

    await db.syncDao.pruneOldLogs(keep: 5);

    final remaining = await db.syncDao.watchRecentLogs(limit: 50).first;
    expect(remaining.length, 5);
    expect(
      remaining.map((l) => l.message).toList(),
      ['log-9', 'log-8', 'log-7', 'log-6', 'log-5'],
    );
  });

  test('SettingsDao.watchAll reacts live when a key is updated', () async {
    final emissions = <Map<String, String>>[];
    final sub = db.settingsDao.watchAll().listen(emissions.add);

    await Future<void>.delayed(const Duration(milliseconds: 30));
    await db.settingsDao.put('currency', 'BDT');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await db.settingsDao.put('themeMode', 'dark');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await db.settingsDao.put('themeMode', 'light');
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(emissions.last, {'currency': 'BDT', 'themeMode': 'light'});
    expect(await db.settingsDao.getAll(), {
      'currency': 'BDT',
      'themeMode': 'light',
    });

    await sub.cancel();
  });

  test('seedDefaultBudgets and seedDefaultsIfEmpty enqueue seeded rows',
      () async {
    await db.budgetDao.seedDefaultBudgets();
    final budgetCount = (await db.budgetDao.activeLines()).length;
    expect(budgetCount, greaterThan(0));
    expect(await db.syncDao.pendingCount(), budgetCount);

    await db.categoriesDao.seedDefaultsIfEmpty();
    final categoryCount = (await db.categoriesDao.activeCategories()).length;
    expect(categoryCount, greaterThan(0));
    expect(await db.syncDao.pendingCount(), budgetCount + categoryCount);
  });
}
