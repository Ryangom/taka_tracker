import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/quick_add/quick_add_sheet.dart';

Future<AppDatabase> _seededDb() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await db.accountsDao.upsert(name: 'Cash', type: 'cash', openingBalance: 0);
  await db.accountsDao.upsert(name: 'Bank Account', type: 'bank', openingBalance: 0);
  await db.categoriesDao.seedDefaultsIfEmpty();
  return db;
}

Widget _wrap(Widget child, AppDatabase db) {
  return ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

Future<void> _tapButton(WidgetTester tester, String label) async {
  final finder = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders and switches type', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(const QuickAddSheet(), db));
    await tester.pumpAndSettle();

    expect(find.text('Quick Add'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Expense'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Income'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Income'), findsOneWidget);
  });

  testWidgets('invalid amount shows an error and does not pop', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(const QuickAddSheet(), db));
    await tester.pumpAndSettle();

    await _tapButton(tester, 'Save');
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Quick Add'), findsOneWidget);
  });

  testWidgets('saves an expense with a custom category', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(const QuickAddSheet(), db));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '250');
    await tester.pumpAndSettle();
    await _tapButton(tester, 'Save');

    final rows = await db.transactionsDao.allRows();
    expect(rows.length, 1);
    expect(rows.single.amount, 25000);
    expect(rows.single.type, 'expense');
  });

  testWidgets('edit mode updates the existing row by id', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    final id = await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 23),
      type: 'expense',
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 25000,
    );
    final editing = (await db.transactionsDao.allRows())
        .firstWhere((t) => t.id == id);
    final view = TxnView(
      id: editing.id,
      date: editing.date,
      type: TransactionType.expense,
      category: editing.category,
      accountFrom: editing.accountFrom,
      amount: editing.amount,
    );

    await tester.pumpWidget(_wrap(QuickAddSheet(editing: view), db));
    await tester.pumpAndSettle();

    expect(find.text('Edit Transaction'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '500');
    await tester.pumpAndSettle();
    await _tapButton(tester, 'Update');

    final rows = await db.transactionsDao.allRows();
    expect(rows.length, 1);
    expect(rows.single.id, id);
    expect(rows.single.amount, 50000);
  });

  testWidgets(
      'savingsWithdrawal prefill displays Withdraw segment and Savings goal dropdown',
      (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await db.savingsDao.upsert(
      name: 'Emergency Fund',
      target: 10000000,
      openingSaved: 2000000,
      targetDate: DateTime.utc(2027, 12, 31),
    );

    await tester.pumpWidget(
      _wrap(
        const QuickAddSheet(
          initial: QuickAddPrefill(
            type: 'savingsWithdrawal',
            linkedTo: 'Emergency Fund',
          ),
        ),
        db,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Withdraw'), findsOneWidget);
    expect(find.text('Deposit'), findsOneWidget);
    expect(find.text('Savings goal'), findsOneWidget);
    expect(find.text('Emergency Fund'), findsOneWidget);

    final seg = tester.widget<SegmentedButton<bool>>(
      find.byType(SegmentedButton<bool>),
    );
    expect(seg.selected, {true});
  });

  testWidgets('does not crash when streams are empty with prefill values',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          accountViewsProvider.overrideWith(
            (ref) => const Stream<List<AccountView>>.empty(),
          ),
          categoryViewsProvider.overrideWith(
            (ref) => const Stream<List<CategoryView>>.empty(),
          ),
          loanViewsProvider.overrideWith(
            (ref) => const Stream<List<LoanView>>.empty(),
          ),
          savingsViewsProvider.overrideWith(
            (ref) => const Stream<List<SavingsGoalView>>.empty(),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: QuickAddSheet(
              initial: QuickAddPrefill(
                type: 'savingsWithdrawal',
                accountFrom: 'Cash',
                linkedTo: 'Emergency Fund',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Withdraw'), findsOneWidget);
    expect(find.text('Savings goal'), findsOneWidget);
  });

  testWidgets(
      'selecting a Loan in EMI mode auto-fills monthlyEmi when amount is empty',
      (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await db.loansDao.upsert(
      name: 'Car Loan',
      type: 'auto',
      monthlyEmi: 1500000,
      firstDueDate: DateTime.utc(2026, 12, 5),
      installmentsRemainingAtStart: 12,
    );

    await tester.pumpWidget(
      _wrap(
        const QuickAddSheet(
          initial: QuickAddPrefill(type: 'debtPayment'),
        ),
        db,
      ),
    );
    await tester.pumpAndSettle();

    final loanDropdown = find.widgetWithText(
      DropdownButtonFormField<String>,
      'Loan',
    );
    await tester.ensureVisible(loanDropdown);
    await tester.pumpAndSettle();
    await tester.tap(loanDropdown);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Car Loan').last);
    await tester.pumpAndSettle();

    final amountField = tester.widget<TextField>(find.byType(TextField).first);
    expect(amountField.controller?.text, '15000.00');
  });
}