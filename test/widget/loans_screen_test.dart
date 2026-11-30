import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/seed/seed_data_builder.dart';
import 'package:taka_tracker/domain/calculators/loan_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/loans/loans_screen.dart';
import 'package:taka_tracker/presentation/screens/plan/plan_screen.dart';

Future<AppDatabase> _seededDb() async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  await db.accountsDao.upsert(name: 'Cash', type: 'cash', openingBalance: 2900000);
  for (final l in SeedData.loans()) {
    await db.loansDao.upsert(
      id: l.id,
      name: l.name,
      type: 'EMI',
      monthlyEmi: l.monthlyEmi,
      firstDueDate: l.firstDueDate,
      installmentsRemainingAtStart: l.installmentsRemainingAtStart,
    );
  }
  await db.settingsDao.putDate('trackingStartDate', SeedData.trackingStart);
  return db;
}

void main() {
  testWidgets('shows Meghna paid 0/12', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    const cash = AccountView(
      id: 'seed-cash',
      name: 'Cash',
      type: AccountType.cash,
      openingBalance: 2900000,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          accountViewsProvider.overrideWith((ref) => Stream.value([cash])),
          loanViewsProvider.overrideWith((ref) => Stream.value(SeedData.loans())),
          txnViewsProvider.overrideWith((ref) => Stream.value(<TxnView>[])),
        ],
        child: const MaterialApp(home: LoansScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Meghna'), findsOneWidget);
    expect(find.text('Paid 0/12'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Mark Paid'), findsWidgets);
  });

  test('Mark Paid math: one DebtPayment → paid 1, left 11, next Jan 8', () async {
    final db = await _seededDb();
    addTearDown(db.close);
    final loan = SeedData.loans().firstWhere((l) => l.name == 'Meghna');

    // Simulate the Mark Paid handler's insert.
    await db.transactionsDao.upsert(
      date: DateTime.now().toUtc(),
      type: 'debtPayment',
      category: 'EMI / Loan',
      accountFrom: 'Cash',
      amount: loan.monthlyEmi,
      linkedTo: loan.name,
      description: '${loan.name} EMI',
    );

    const calc = LoanCalculator();
    final rows = await db.transactionsDao.allRows();
    final txns = rows
        .map(
          (r) => TxnView(
            id: r.id,
            date: r.date,
            type: TransactionType.fromName(r.type),
            category: r.category,
            accountFrom: r.accountFrom,
            amount: r.amount,
            accountTo: r.accountTo,
            linkedTo: r.linkedTo,
            notes: r.notes,
            description: r.description,
          ),
        )
        .toList();
    final paid = calc.paid(loan, txns, SeedData.trackingStart);
    final left = calc.left(paid, loan);
    final next = calc.nextDue(loan, paid);

    expect(paid, 1);
    expect(left, 11);
    expect(next, DateTime.utc(2027, 1, 8));
  });

  test('same-day EMI payment at midnight counts even if trackingStart has non-zero time', () {
    const calc = LoanCalculator();
    final loan = SeedData.loans().firstWhere((l) => l.name == 'Meghna');
    final trackingStartWithTime = DateTime.utc(2026, 11, 23, 14, 30);
    final sameDayMidnightPayment = TxnView(
      id: 't1',
      date: DateTime.utc(2026, 11, 23),
      type: TransactionType.debtPayment,
      category: 'EMI / Loan',
      accountFrom: 'Cash',
      amount: loan.monthlyEmi,
      linkedTo: 'Meghna',
    );

    expect(
      calc.paid(loan, [sameDayMidnightPayment], trackingStartWithTime),
      1,
    );
    expect(
      calc.totalPaidAmount(loan, [sameDayMidnightPayment], trackingStartWithTime),
      loan.monthlyEmi,
    );
  });

  test('LoansDao.renameWithCascade enqueues both loan and affected transactions', () async {
    final db = await _seededDb();
    addTearDown(db.close);

    final txnId = await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 12, 8),
      type: 'debtPayment',
      category: 'EMI / Loan',
      accountFrom: 'Cash',
      amount: 800000,
      linkedTo: 'Meghna',
      description: 'Meghna EMI',
    );
    await db.syncDao.clearOutbox();

    await db.loansDao.renameWithCascade('Meghna', 'Meghna Bank');

    // Both the loan row and its referencing debtPayment transaction are queued.
    expect(await db.syncDao.pendingCount(), 2);
    final updatedTxn =
        (await db.transactionsDao.allRows()).firstWhere((t) => t.id == txnId);
    expect(updatedTxn.linkedTo, 'Meghna Bank');
  });

  testWidgets(
    'PlanScreen renders real Loans, Savings, and Budget tabs without placeholders',
    (tester) async {
      final db = await _seededDb();
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            accountViewsProvider.overrideWith(
              (ref) => Stream.value(SeedData.accounts()),
            ),
            loanViewsProvider.overrideWith(
              (ref) => Stream.value(SeedData.loans()),
            ),
            savingsViewsProvider.overrideWith(
              (ref) => Stream.value(SeedData.savingsGoals()),
            ),
            budgetViewsProvider.overrideWith(
              (ref) => Stream.value(SeedData.budgetLines()),
            ),
            txnViewsProvider.overrideWith((ref) => Stream.value(<TxnView>[])),
          ],
          child: const MaterialApp(home: PlanScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // No Phase 3 placeholders anywhere.
      expect(find.text('Phase 3'), findsNothing);
      // AppBar has Recurring shortcut and context-aware Add button.
      expect(find.byTooltip('Recurring'), findsOneWidget);
      expect(find.byTooltip('Add Loan'), findsOneWidget);

      // Loans tab renders real loan data.
      expect(find.text('Meghna'), findsOneWidget);

      // Switch to Savings tab.
      await tester.tap(find.text('Savings'));
      await tester.pumpAndSettle();
      expect(find.text('Emergency Fund'), findsOneWidget);
      expect(find.byTooltip('Add Goal'), findsOneWidget);

      // Switch to Budget tab.
      await tester.tap(find.text('Budget'));
      await tester.pumpAndSettle();
      expect(find.text('Food & Groceries'), findsOneWidget);
      expect(find.byTooltip('Add Budget Line'), findsOneWidget);
    },
  );
}