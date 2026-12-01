import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/domain/calculators/account_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/accounts/account_form_sheet.dart';
import 'package:taka_tracker/presentation/screens/accounts/account_ledger_screen.dart';
import 'package:taka_tracker/presentation/screens/accounts/accounts_screen.dart';

Future<AppDatabase> _seededDb() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await db.accountsDao
      .upsert(name: 'Cash', type: 'cash', openingBalance: 2900000);
  await db.accountsDao.upsert(
    name: 'DBBL Gold',
    type: 'creditCard',
    openingBalance: -1821200,
    creditLimit: 10000000,
    billingDay: 1,
    dueDay: 15,
  );
  return db;
}

Widget _wrap(AppDatabase db, {Widget home = const AccountsScreen()}) {
  return ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: MaterialApp(home: home),
  );
}

void main() {
  testWidgets('shows credit card utilization, formatted due date, and Pay Bill',
      (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    final expectedDue = const AccountCalculator().nextCardDueDate(
      const AccountView(
        id: 'card',
        name: 'DBBL Gold',
        type: AccountType.creditCard,
        openingBalance: -1821200,
        creditLimit: 10000000,
        billingDay: 1,
        dueDay: 15,
      ),
      DateTime.now(),
    );

    expect(find.text('DBBL Gold'), findsOneWidget);
    expect(find.text('18%'), findsOneWidget); // 18,212 / 1,00,000
    expect(
      find.text('Due ${DateFormat('d MMM').format(expectedDue!)}'),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Pay Bill'), findsOneWidget);
  });

  testWidgets('Add account validates a name', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add'));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets(
      'AccountLedgerScreen shows Edit button and renders Expense with -৳',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final cashId = await db.accountsDao.upsert(
      name: 'Cash',
      type: 'cash',
      openingBalance: 2900000,
    );
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 20),
      type: 'expense',
      category: 'Food',
      accountFrom: 'Cash',
      amount: 50000,
      description: 'Lunch',
    );
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 21),
      type: 'income',
      category: 'Salary',
      accountFrom: 'Cash',
      amount: 100000,
      description: 'Bonus',
    );

    await tester.pumpWidget(
      _wrap(db, home: AccountLedgerScreen(accountId: cashId)),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Edit account'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.text('-৳500'), findsOneWidget);
    expect(find.text('+৳500'), findsNothing);
    expect(find.text('+৳1,000'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit account'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountFormSheet), findsOneWidget);
    expect(find.text('Edit Account'), findsOneWidget);
  });

  testWidgets(
      'renaming an account via AccountFormSheet preserves transactions via renameWithCascade',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final cashId = await db.accountsDao.upsert(
      name: 'Cash',
      type: 'cash',
      openingBalance: 2900000,
    );
    await db.accountsDao.upsert(
      name: 'Bank',
      type: 'bank',
      openingBalance: 5000000,
    );
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 20),
      type: 'expense',
      category: 'Food',
      accountFrom: 'Cash',
      amount: 50000,
      description: 'Groceries',
    );
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 21),
      type: 'transfer',
      category: 'Transfer',
      accountFrom: 'Bank',
      accountTo: 'Cash',
      amount: 100000,
      description: 'ATM Withdrawal',
    );

    await tester.pumpWidget(
      _wrap(db, home: AccountLedgerScreen(accountId: cashId)),
    );
    await tester.pumpAndSettle();

    expect(find.text('History (2)'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit account'));
    await tester.pumpAndSettle();

    final nameField = find.widgetWithText(TextField, 'Name');
    await tester.enterText(nameField, 'Cash Wallet');
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    final oldTxns = await db.transactionsDao.forAccount('Cash');
    final renamedTxns = await db.transactionsDao.forAccount('Cash Wallet');
    expect(oldTxns, isEmpty);
    expect(renamedTxns, hasLength(2));
    expect(
      renamedTxns.any(
        (t) => t.description == 'Groceries' && t.accountFrom == 'Cash Wallet',
      ),
      isTrue,
    );
    expect(
      renamedTxns.any(
        (t) =>
            t.description == 'ATM Withdrawal' && t.accountTo == 'Cash Wallet',
      ),
      isTrue,
    );

    expect(find.text('Cash Wallet'), findsOneWidget);
    expect(find.text('History (2)'), findsOneWidget);
  });

  testWidgets(
      'AccountLedgerScreen filters transactions by account UUID before legacy '
      'display name', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final cashId = await db.accountsDao.upsert(
      name: 'Cash',
      type: 'cash',
      openingBalance: 2900000,
    );
    final bankId = await db.accountsDao.upsert(
      name: 'Bank',
      type: 'bank',
      openingBalance: 5000000,
    );
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 20),
      type: 'expense',
      category: 'Food',
      accountFrom: 'Cash Wallet',
      accountFromId: cashId,
      amount: 50000,
      description: 'UUID-linked lunch',
    );
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 21),
      type: 'expense',
      category: 'Food',
      accountFrom: 'Cash',
      accountFromId: bankId,
      amount: 70000,
      description: 'Other account expense',
    );

    await tester.pumpWidget(
      _wrap(db, home: AccountLedgerScreen(accountId: cashId)),
    );
    await tester.pumpAndSettle();

    expect(find.text('History (1)'), findsOneWidget);
    expect(find.text('UUID-linked lunch'), findsOneWidget);
    expect(find.text('Other account expense'), findsNothing);
  });

  testWidgets(
    'reconciliation records a dated balance adjustment without mutating openingBalance',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final cashId = await db.accountsDao.upsert(
        name: 'Cash',
        type: 'cash',
        openingBalance: 2900000,
      );

      await tester.pumpWidget(
        _wrap(db, home: AccountLedgerScreen(accountId: cashId)),
      );
      await tester.pumpAndSettle();

      final reconcileButton = find.widgetWithText(OutlinedButton, 'Reconcile');
      expect(reconcileButton, findsOneWidget);
      await tester.tap(reconcileButton);
      await tester.pumpAndSettle();

      // Raise the actual balance from ৳29,000 to ৳30,000 (+৳1,000).
      await tester.enterText(find.byType(TextField), '30000');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      final adjustments = (await db.transactionsDao.allRows())
          .where(
            (t) =>
                t.type == TransactionType.balanceAdjustmentIn.name ||
                t.type == TransactionType.balanceAdjustmentOut.name,
          )
          .toList();
      expect(adjustments, hasLength(1));
      final adjustment = adjustments.single;
      expect(adjustment.type, TransactionType.balanceAdjustmentIn.name);
      expect(adjustment.amount, 100000);
      expect(adjustment.category, 'Balance Adjustment');
      expect(adjustment.description, 'Balance reconciliation');
      expect(adjustment.accountFromId, cashId);

      // Opening balance is untouched; displayed balance rises via history.
      final account = (await db.accountsDao.allRows()).single;
      expect(account.openingBalance, 2900000);
      expect(find.text('৳30,000'), findsOneWidget);
    },
  );

  testWidgets(
      'Add Account sheet lifts Opening Balance field above the keyboard',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FloatingActionButton, 'Add'));
    await tester.pumpAndSettle();

    final openingField = find.widgetWithText(TextField, 'Opening Balance');
    expect(openingField, findsOneWidget);

    await tester.tap(openingField);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();

    // Keyboard occupies y = 480..800; Opening Balance & Save must sit above y = 480.
    expect(tester.getBottomLeft(openingField).dy, lessThanOrEqualTo(480));
    expect(
      tester.getBottomLeft(find.widgetWithText(FilledButton, 'Save')).dy,
      lessThanOrEqualTo(480),
    );
  });
}
