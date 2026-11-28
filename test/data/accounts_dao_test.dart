import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.accountsDao.upsert(name: 'Cash', type: 'cash', openingBalance: 2900000);
    await db.accountsDao.upsert(name: 'Bank Account', type: 'bank', openingBalance: 0);
  });

  tearDown(() async => db.close());

  test('renameWithCascade updates accountFrom, accountTo and recurring',
      () async {
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 23),
      type: 'transfer',
      category: 'Transfer',
      accountFrom: 'Cash',
      accountTo: 'Bank Account',
      amount: 500000,
    );
    await db.recurringDao.upsert(
      title: 'Salary',
      type: 'income',
      category: 'Salary',
      accountFrom: 'Cash',
      amount: 5000000,
      frequency: 'monthly',
      nextDueDate: DateTime.utc(2026, 12, 1),
    );

    await db.accountsDao.renameWithCascade('Cash', 'Wallet');

    final txns = await db.transactionsDao.allRows();
    expect(txns.single.accountFrom, 'Wallet');
    expect(txns.single.accountTo, 'Bank Account');

    final rules = await db.recurringDao.allRows();
    expect(rules.single.accountFrom, 'Wallet');

    final accounts = await db.accountsDao.activeAccounts();
    expect(accounts.any((a) => a.name == 'Wallet'), isTrue);
  });

  test('existsByName rejects case-insensitive duplicates', () async {
    expect(await db.accountsDao.existsByName('cash'), isTrue);
    expect(await db.accountsDao.existsByName('CASH'), isTrue);
    expect(await db.accountsDao.existsByName('Cash', excludeId: 'x'), isTrue);
    expect(await db.accountsDao.existsByName('New Bank'), isFalse);
  });

  test('persists credit card fields', () async {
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
    expect(row.openingBalance, -1821200);
  });
}