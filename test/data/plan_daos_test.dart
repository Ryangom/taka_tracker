import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/seed/seed_data_builder.dart';
import 'package:taka_tracker/domain/calculators/loan_calculator.dart';
import 'package:taka_tracker/domain/calculators/savings_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

List<TxnView> _toTxnViews(List<Transaction> rows) {
  return rows
      .map(
        (r) => TxnView(
          id: r.id,
          date: r.date,
          type: TransactionType.fromName(r.type),
          category: r.category,
          accountFrom: r.accountFrom,
          amount: r.amount,
          description: r.description,
          accountTo: r.accountTo,
          linkedTo: r.linkedTo,
          notes: r.notes,
        ),
      )
      .toList();
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async => db.close());

  group('LoansDao', () {
    test('existsByName rejects case-insensitive duplicates and respects excludeId',
        () async {
      final id = await db.loansDao.upsert(
        name: 'Meghna',
        type: 'EMI',
        monthlyEmi: 800000,
        firstDueDate: DateTime.utc(2026, 12, 8),
        installmentsRemainingAtStart: 12,
      );

      expect(await db.loansDao.existsByName('meghna'), isTrue);
      expect(await db.loansDao.existsByName('  MEGHNA  '), isTrue);
      expect(await db.loansDao.existsByName('Meghna', excludeId: id), isFalse);
      expect(
        await db.loansDao.existsByName('Meghna', excludeId: 'other-id'),
        isTrue,
      );
      expect(await db.loansDao.existsByName('bKash'), isFalse);

      await db.loansDao.softDelete(id);
      expect(await db.loansDao.existsByName('Meghna'), isFalse);
    });

    test(
      'renameWithCascade updates debtPayment linkedTo and preserves paid count',
      () async {
        final trackingStart = DateTime.utc(2026, 11, 22);
        final oldUpdatedAt = DateTime.utc(2026, 11, 22);
        final loanId = await db.loansDao.upsert(
          name: 'Meghna',
          type: 'EMI',
          monthlyEmi: 800000,
          firstDueDate: DateTime.utc(2026, 12, 8),
          installmentsRemainingAtStart: 12,
          updatedAt: oldUpdatedAt,
        );

        await db.transactionsDao.upsert(
          date: DateTime.utc(2026, 12, 8),
          type: 'debtPayment',
          category: 'EMI / Loan',
          accountFrom: 'Cash',
          amount: 800000,
          linkedTo: 'Meghna',
          updatedAt: oldUpdatedAt,
        );
        // Unrelated savings deposit with the same linkedTo name must stay untouched.
        await db.transactionsDao.upsert(
          date: DateTime.utc(2026, 12, 9),
          type: 'savingsDeposit',
          category: 'Savings',
          accountFrom: 'Cash',
          amount: 500000,
          linkedTo: 'Meghna',
          updatedAt: oldUpdatedAt,
        );

        await db.loansDao.renameWithCascade('Meghna', 'Meghna Bank');

        final loans = await db.loansDao.activeLoans();
        expect(loans.single.id, loanId);
        expect(loans.single.name, 'Meghna Bank');
        expect(loans.single.updatedAt.isAfter(oldUpdatedAt), isTrue);

        final txns = await db.transactionsDao.allRows();
        final debtTxn = txns.singleWhere((t) => t.type == 'debtPayment');
        final savingsTxn = txns.singleWhere((t) => t.type == 'savingsDeposit');
        expect(debtTxn.linkedTo, 'Meghna Bank');
        expect(debtTxn.updatedAt.isAfter(oldUpdatedAt), isTrue);
        expect(savingsTxn.linkedTo, 'Meghna');

        final renamedLoan = LoanView(
          id: loans.single.id,
          name: loans.single.name,
          monthlyEmi: loans.single.monthlyEmi,
          firstDueDate: loans.single.firstDueDate,
          installmentsRemainingAtStart:
              loans.single.installmentsRemainingAtStart,
        );
        const calc = LoanCalculator();
        expect(calc.paid(renamedLoan, _toTxnViews(txns), trackingStart), 1);
      },
    );
  });

  group('SavingsDao', () {
    test('existsByName rejects case-insensitive duplicates and respects excludeId',
        () async {
      final id = await db.savingsDao.upsert(
        name: 'Emergency Fund',
        target: 10000000,
        targetDate: DateTime.utc(2027, 11, 30),
      );

      expect(await db.savingsDao.existsByName('emergency fund'), isTrue);
      expect(await db.savingsDao.existsByName('  EMERGENCY FUND '), isTrue);
      expect(
        await db.savingsDao.existsByName('Emergency Fund', excludeId: id),
        isFalse,
      );
      expect(
        await db.savingsDao.existsByName('Emergency Fund', excludeId: 'other'),
        isTrue,
      );
      expect(await db.savingsDao.existsByName('Hajj Fund'), isFalse);

      await db.savingsDao.softDelete(id);
      expect(await db.savingsDao.existsByName('Emergency Fund'), isFalse);
    });

    test(
      'renameWithCascade updates deposits & withdrawals and preserves saved total',
      () async {
        final oldUpdatedAt = DateTime.utc(2026, 11, 22);
        final goalId = await db.savingsDao.upsert(
          name: 'Emergency Fund',
          target: 10000000,
          openingSaved: 100000,
          targetDate: DateTime.utc(2027, 11, 30),
          updatedAt: oldUpdatedAt,
        );

        await db.transactionsDao.upsert(
          date: DateTime.utc(2026, 12, 1),
          type: 'savingsDeposit',
          category: 'Savings',
          accountFrom: 'Cash',
          amount: 500000,
          linkedTo: 'Emergency Fund',
          updatedAt: oldUpdatedAt,
        );
        await db.transactionsDao.upsert(
          date: DateTime.utc(2026, 12, 5),
          type: 'savingsWithdrawal',
          category: 'Savings',
          accountFrom: 'Cash',
          amount: 150000,
          linkedTo: 'Emergency Fund',
          updatedAt: oldUpdatedAt,
        );
        // Unrelated debt payment with the same linkedTo name must stay untouched.
        await db.transactionsDao.upsert(
          date: DateTime.utc(2026, 12, 6),
          type: 'debtPayment',
          category: 'EMI / Loan',
          accountFrom: 'Cash',
          amount: 200000,
          linkedTo: 'Emergency Fund',
          updatedAt: oldUpdatedAt,
        );

        await db.savingsDao.renameWithCascade('Emergency Fund', 'Rainy Day');

        final goals = await db.savingsDao.activeGoals();
        expect(goals.single.id, goalId);
        expect(goals.single.name, 'Rainy Day');
        expect(goals.single.updatedAt.isAfter(oldUpdatedAt), isTrue);

        final txns = await db.transactionsDao.allRows();
        final dep = txns.singleWhere((t) => t.type == 'savingsDeposit');
        final wdr = txns.singleWhere((t) => t.type == 'savingsWithdrawal');
        final debt = txns.singleWhere((t) => t.type == 'debtPayment');
        expect(dep.linkedTo, 'Rainy Day');
        expect(dep.updatedAt.isAfter(oldUpdatedAt), isTrue);
        expect(wdr.linkedTo, 'Rainy Day');
        expect(wdr.updatedAt.isAfter(oldUpdatedAt), isTrue);
        expect(debt.linkedTo, 'Emergency Fund');

        final renamedGoal = SavingsGoalView(
          id: goals.single.id,
          name: goals.single.name,
          target: goals.single.target,
          openingSaved: goals.single.openingSaved,
          targetDate: goals.single.targetDate,
        );
        const calc = SavingsCalculator();
        // opening 100000 + deposit 500000 - withdrawal 150000 = 450000
        expect(calc.saved(renamedGoal, _toTxnViews(txns)), 450000);
      },
    );
  });

  group('BudgetDao', () {
    test(
      'existsByCategory rejects case-insensitive duplicates and respects excludeId',
      () async {
        final id = await db.budgetDao.upsert(
          category: 'Food & Groceries',
          monthlyBudget: 800000,
        );

        expect(await db.budgetDao.existsByCategory('food & groceries'), isTrue);
        expect(
          await db.budgetDao.existsByCategory('  FOOD & GROCERIES '),
          isTrue,
        );
        expect(
          await db.budgetDao.existsByCategory(
            'Food & Groceries',
            excludeId: id,
          ),
          isFalse,
        );
        expect(
          await db.budgetDao.existsByCategory(
            'Food & Groceries',
            excludeId: 'other',
          ),
          isTrue,
        );
        expect(await db.budgetDao.existsByCategory('Transport'), isFalse);

        await db.budgetDao.softDelete(id);
        expect(await db.budgetDao.existsByCategory('Food & Groceries'), isFalse);
      },
    );

    test('seedDefaultBudgets is idempotent and inserts standard BDT categories',
        () async {
      final expectedCount = SeedData.budgetLines().length;

      await db.budgetDao.seedDefaultBudgets();
      final first = await db.budgetDao.activeLines();
      expect(first.length, expectedCount);

      // Calling a second time must not duplicate rows.
      await db.budgetDao.seedDefaultBudgets();
      final second = await db.budgetDao.activeLines();
      expect(second.length, expectedCount);
    });

    test('seedDefaultBudgets does nothing if active budget lines already exist',
        () async {
      await db.budgetDao.upsert(category: 'Transport', monthlyBudget: 300000);

      await db.budgetDao.seedDefaultBudgets();
      final rows = await db.budgetDao.activeLines();
      expect(rows.length, 1);
      expect(rows.single.category, 'Transport');
    });
  });
}
