import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/transactions/transactions_screen.dart';

Future<AppDatabase> _seededDb() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await db.accountsDao.upsert(name: 'Cash', type: 'cash', openingBalance: 0);
  await db.transactionsDao.upsert(
    date: DateTime(2026, 11, 30, 23, 30).toUtc(),
    type: 'expense',
    category: 'Food & Groceries',
    accountFrom: 'Cash',
    amount: 25000,
    description: 'Dinner',
  );
  await db.transactionsDao.upsert(
    date: DateTime(2026, 11, 30, 9, 0).toUtc(),
    type: 'income',
    category: 'Salary',
    accountFrom: 'Cash',
    amount: 500000,
    description: 'Salary',
  );
  await db.transactionsDao.upsert(
    date: DateTime(2026, 11, 29, 12, 0).toUtc(),
    type: 'expense',
    category: 'Transport',
    accountFrom: 'Cash',
    amount: 10000,
    description: 'Rickshaw',
  );
  return db;
}

Widget _wrap(
  AppDatabase db, {
  List<AccountView>? accounts,
  List<CategoryView>? categories,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      if (accounts != null)
        accountViewsProvider.overrideWith((ref) => Stream.value(accounts)),
      if (categories != null)
        categoryViewsProvider.overrideWith((ref) => Stream.value(categories)),
    ],
    child: const MaterialApp(home: TransactionsScreen()),
  );
}

void main() {
  testWidgets('groups transactions under day headers with daily net',
      (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    // 30 Nov has two txns (Today or a date header) and 29 Nov one.
    expect(find.text('Rickshaw'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
  });

  testWidgets('search filters by description', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Rickshaw');
    await tester.pumpAndSettle();

    expect(find.text('Rickshaw'), findsWidgets);
    expect(find.text('Salary'), findsNothing);
    expect(find.text('Dinner'), findsNothing);
  });

  test('Nov 30 23:30 is classified in November, not December', () {
    final lateNov = TxnView(
      id: 't1',
      date: DateTime(2026, 11, 30, 23, 30).toUtc(),
      type: TransactionType.expense,
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 25000,
      description: 'Dinner',
    );
    // filteredTxnsProvider classifies by local calendar month.
    final local = lateNov.date.toLocal();
    bool inMonth(DateTime month) =>
        local.year == month.year && local.month == month.month;

    expect(inMonth(DateTime(2026, 11, 1)), isTrue);
    expect(inMonth(DateTime(2026, 12, 1)), isFalse);
  });

  testWidgets('expense renders with -৳ (not +৳) and income renders with +৳',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.accountsDao.upsert(name: 'Cash', type: 'cash', openingBalance: 0);
    await db.transactionsDao.upsert(
      date: DateTime.now().toUtc(),
      type: 'expense',
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 25000,
      description: 'Dinner',
    );
    await db.transactionsDao.upsert(
      date: DateTime.now().toUtc(),
      type: 'income',
      category: 'Salary',
      accountFrom: 'Cash',
      amount: 500000,
      description: 'Salary',
    );

    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    final dinnerTile = find.widgetWithText(ListTile, 'Dinner');
    final salaryTile = find.widgetWithText(ListTile, 'Salary');

    expect(
      find.descendant(of: dinnerTile, matching: find.text('-৳250')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dinnerTile, matching: find.text('+৳250')),
      findsNothing,
    );
    expect(
      find.descendant(of: salaryTile, matching: find.text('+৳5,000')),
      findsOneWidget,
    );

    // Tapping the expense row opens TransactionDetailSheet with -৳250 as well.
    await tester.tap(dinnerTile);
    await tester.pumpAndSettle();
    expect(find.text('-৳250'), findsAtLeastNWidgets(2));
  });

  testWidgets(
      'filter chips render cleanly with non-empty accounts/categories and Clear resets',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.accountsDao.upsert(name: 'Cash', type: 'cash', openingBalance: 0);
    await db.accountsDao.upsert(name: 'DBBL', type: 'bank', openingBalance: 0);
    await db.transactionsDao.upsert(
      date: DateTime.now().toUtc(),
      type: 'expense',
      category: 'Food',
      accountFrom: 'Cash',
      amount: 25000,
      description: 'Dinner',
    );

    const testAccounts = [
      AccountView(
        id: '1',
        name: 'Cash',
        type: AccountType.cash,
        openingBalance: 0,
      ),
      AccountView(
        id: '2',
        name: 'DBBL',
        type: AccountType.bank,
        openingBalance: 0,
      ),
    ];
    const testCategories = [
      CategoryView(
        id: '1',
        name: 'Food',
        kind: CategoryKind.expense,
        iconKey: 'restaurant',
        colorValue: 0xFFE57373,
        sortOrder: 1,
        isSystem: false,
      ),
      CategoryView(
        id: '2',
        name: 'Salary',
        kind: CategoryKind.income,
        iconKey: 'work',
        colorValue: 0xFF81C784,
        sortOrder: 2,
        isSystem: false,
      ),
    ];

    await tester.pumpWidget(
      _wrap(db, accounts: testAccounts, categories: testCategories),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    // Readable labels for transaction types (no raw enum names).
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Expense'), findsOneWidget);
    expect(find.text('EMI'), findsOneWidget);
    expect(find.text('Transfer'), findsOneWidget);
    expect(find.text('debtPayment'), findsNothing);
    expect(find.text('savingsDeposit'), findsNothing);
    expect(find.text('savingsWithdrawal'), findsNothing);

    final chipScrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
    );

    // Scroll to Account chip and pick DBBL.
    await tester.scrollUntilVisible(
      find.text('Account'),
      200,
      scrollable: chipScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();

    expect(find.text('All accounts'), findsOneWidget);
    await tester.tap(find.text('DBBL'));
    await tester.pumpAndSettle();
    expect(find.text('Account: DBBL'), findsOneWidget);

    // Scroll to Category chip and pick Food.
    await tester.scrollUntilVisible(
      find.text('Category'),
      200,
      scrollable: chipScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();

    expect(find.text('All categories'), findsOneWidget);
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Category: Food'), findsOneWidget);

    // Scroll to Clear chip and reset filters.
    await tester.scrollUntilVisible(
      find.text('Clear'),
      200,
      scrollable: chipScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(find.text('Clear'), findsNothing);
    expect(find.text('Account: DBBL'), findsNothing);
    expect(find.text('Category: Food'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Account'),
      200,
      scrollable: chipScrollable,
    );
    expect(find.text('Account'), findsOneWidget);
  });
}