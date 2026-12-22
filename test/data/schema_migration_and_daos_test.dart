import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.categoriesDao.seedDefaultsIfEmpty();
  });

  tearDown(() async => db.close());

  test('schema version is 5', () {
    expect(db.schemaVersion, 5);
  });

  test('upgrades v4 database to v5 by creating sms_messages table', () async {
    final upgraded = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (rawDb) {
          rawDb.execute('PRAGMA user_version = 4;');
        },
      ),
    );
    addTearDown(upgraded.close);

    // Accessing sms_messages triggers onUpgrade(4 -> 5).
    final rows = await upgraded.select(upgraded.smsMessages).get();
    expect(rows, isEmpty);
  });

  test('IousDao upsert, markPaid, markUnpaid, and softDelete', () async {
    final id = await db.iousDao.upsert(
      direction: 'pabo',
      personName: 'Rahim',
      amount: 150000,
      givenDate: DateTime.utc(2026, 11, 10),
    );
    var active = await db.iousDao.activeIous();
    expect(active.length, 1);
    expect(active.single.isPaid, isFalse);
    expect(active.single.paidDate, isNull);

    final paidAt = DateTime.utc(2026, 11, 20);
    await db.iousDao.markPaid(id, paidDate: paidAt);
    active = await db.iousDao.activeIous();
    expect(active.single.isPaid, isTrue);
    expect(active.single.paidDate?.toUtc(), paidAt);

    await db.iousDao.markUnpaid(id);
    active = await db.iousDao.activeIous();
    expect(active.single.isPaid, isFalse);
    expect(active.single.paidDate, isNull);

    await db.iousDao.softDelete(id);
    expect(await db.iousDao.activeIous(), isEmpty);
  });

  test('RecurringDao.processAutoLogDueRules logs due autoLog rules once',
      () async {
    await db.accountsDao.upsert(
      name: 'Cash',
      type: 'cash',
      openingBalance: 1000000,
    );
    await db.recurringDao.upsert(
      title: 'Internet Bill',
      type: 'expense',
      category: 'Mobile & Internet',
      accountFrom: 'Cash',
      amount: 120000,
      frequency: 'monthly',
      dayOfMonth: 5,
      nextDueDate: DateTime.utc(2026, 11, 5),
      autoLog: true,
    );
    await db.recurringDao.upsert(
      title: 'Manual Bill',
      type: 'expense',
      category: 'Bills & Fees',
      accountFrom: 'Cash',
      amount: 50000,
      frequency: 'monthly',
      dayOfMonth: 5,
      nextDueDate: DateTime.utc(2026, 11, 5),
      autoLog: false,
    );

    final posted = await db.recurringDao.processAutoLogDueRules(
      now: DateTime.utc(2026, 11, 20),
    );
    expect(posted, 1);
    final txns = await db.transactionsDao.watchAllActive();
    expect(txns.length, 1);
    expect(txns.single.description, 'Internet Bill');
    expect(txns.single.accountFromId, isNotNull);

    // Running again on the same day should be a no-op.
    final postedAgain = await db.recurringDao.processAutoLogDueRules(
      now: DateTime.utc(2026, 11, 20),
    );
    expect(postedAgain, 0);
  });

  test('seedDefaultsIfEmpty seeds 20 categories and is idempotent', () async {
    final first = await db.categoriesDao.activeCategories();
    expect(first.length, 20);
    // Running again must not duplicate.
    await db.categoriesDao.seedDefaultsIfEmpty();
    final second = await db.categoriesDao.activeCategories();
    expect(second.length, 20);
  });

  test('existsByName rejects case-insensitive duplicates within kind',
      () async {
    expect(
      await db.categoriesDao.existsByName('food & groceries',
          kind: 'expense',),
      isTrue,
    );
    expect(
      await db.categoriesDao.existsByName('FOOD & GROCERIES', kind: 'expense'),
      isTrue,
    );
    expect(
      await db.categoriesDao.existsByName('Unique New', kind: 'expense'),
      isFalse,
    );
  });

  test('renameWithCascade updates transactions, budgets and recurring rules',
      () async {
    // Arrange: a transaction, budget line and recurring rule using the category.
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 23),
      type: 'expense',
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 25000,
    );
    await db.budgetDao.upsert(category: 'Food & Groceries', monthlyBudget: 800000);
    await db.recurringDao.upsert(
      title: 'Grocery run',
      type: 'expense',
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 500000,
      frequency: 'monthly',
      nextDueDate: DateTime.utc(2026, 12, 1),
    );

    await db.categoriesDao.renameWithCascade(
      'Food & Groceries',
      'Groceries',
    );

    final txns = await db.transactionsDao.allRows();
    expect(txns.single.category, 'Groceries');

    final budgets = await db.budgetDao.allRows();
    expect(budgets.single.category, 'Groceries');

    final rules = await db.recurringDao.allRows();
    expect(rules.single.category, 'Groceries');

    final categories = await db.categoriesDao.activeCategories();
    expect(
      categories.any((c) => c.name == 'Groceries'),
      isTrue,
    );
    expect(
      categories.any((c) => c.name == 'Food & Groceries'),
      isFalse,
    );
  });

  test('RecurringDao.markPosted advances nextDueDate (day-31 Feb clamp)',
      () async {
    final id = await db.recurringDao.upsert(
      title: 'Rent',
      type: 'expense',
      category: 'Rent & Utilities',
      accountFrom: 'Cash',
      amount: 1000000,
      frequency: 'monthly',
      dayOfMonth: 31,
      nextDueDate: DateTime.utc(2027, 1, 31),
    );

    final next = await db.recurringDao.markPosted(
      id,
      from: DateTime.utc(2027, 1, 31),
    );
    expect(next, DateTime.utc(2027, 2, 28));

    final reloaded = await db.recurringDao.byId(id);
    expect(reloaded!.nextDueDate, DateTime.utc(2027, 2, 28));
  });

  test('AccountsDao persists card fields and rejects duplicate names',
      () async {
    final id = await db.accountsDao.upsert(
      name: 'DBBL Gold',
      type: 'creditCard',
      openingBalance: -1821200,
      creditLimit: 10000000,
      billingDay: 1,
      dueDay: 15,
    );
    final row = (await db.accountsDao.allRows()).firstWhere((a) => a.id == id);
    expect(row.creditLimit, 10000000);
    expect(row.billingDay, 1);
    expect(row.dueDay, 15);

    expect(await db.accountsDao.existsByName('dbbl gold'), isTrue);
    expect(await db.accountsDao.existsByName('New Bank'), isFalse);
  });

  test('AccountsDao.renameWithCascade preserves balances', () async {
    await db.accountsDao.upsert(
      name: 'Cash',
      type: 'cash',
      openingBalance: 2900000,
    );
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 23),
      type: 'expense',
      category: 'Other',
      accountFrom: 'Cash',
      amount: 25000,
    );
    await db.accountsDao.renameWithCascade('Cash', 'Wallet');

    final txns = await db.transactionsDao.allRows();
    expect(txns.single.accountFrom, 'Wallet');
    final accounts = await db.accountsDao.activeAccounts();
    expect(accounts.single.name, 'Wallet');
    expect(accounts.single.openingBalance, 2900000);
  });
}