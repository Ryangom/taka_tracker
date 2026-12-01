import 'package:drift/drift.dart' show driftRuntimeOptions;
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

  group('RecurringDao.processAutoLogDueRules', () {
    Future<String> seedAutoLogRule(
      AppDatabase database, {
      String id = 'rule-1',
      DateTime? nextDueDate,
    }) async {
      await database.accountsDao.upsert(
        name: 'Cash',
        type: 'cash',
        openingBalance: 1000000,
      );
      return database.recurringDao.upsert(
        id: id,
        title: 'Internet Bill',
        type: 'expense',
        category: 'Mobile & Internet',
        accountFrom: 'Cash',
        amount: 120000,
        frequency: 'monthly',
        dayOfMonth: 5,
        nextDueDate: nextDueDate ?? DateTime.utc(2026, 11, 5),
        autoLog: true,
      );
    }

    test('running twice for the same date creates only one transaction',
        () async {
      final ruleId = await seedAutoLogRule(db);
      final nowDate = DateTime.utc(2026, 11, 20);

      final first = await db.recurringDao.processAutoLogDueRules(now: nowDate);
      final second = await db.recurringDao.processAutoLogDueRules(now: nowDate);

      expect(first, 1);
      expect(second, 0);
      final txns = await db.transactionsDao.watchAllActive();
      expect(txns.length, 1);
      expect(txns.single.description, 'Internet Bill');
      expect(txns.single.id, isNotEmpty);
      expect(ruleId, isNotEmpty);
    });

    test('deterministic id matches across two independent databases',
        () async {
      // Two separate in-memory executors simulate two synced devices.
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final db2 = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db2.close);

      await seedAutoLogRule(db);
      await seedAutoLogRule(db2);

      final now = DateTime.utc(2026, 11, 20);
      await db.recurringDao.processAutoLogDueRules(now: now);
      await db2.recurringDao.processAutoLogDueRules(now: now);

      final id1 = (await db.transactionsDao.allRows()).single.id;
      final id2 = (await db2.transactionsDao.allRows()).single.id;
      expect(id1, id2);
    });

    test('soft-deleted auto-logged transaction is not resurrected', () async {
      final ruleId = await seedAutoLogRule(db);
      final now = DateTime.utc(2026, 11, 20);

      await db.recurringDao.processAutoLogDueRules(now: now);
      final txnId = (await db.transactionsDao.allRows()).single.id;
      await db.transactionsDao.softDelete(txnId);

      // Simulate a crash/retry or sync pull that rewinds the rule's due date:
      // the tombstoned occurrence is still due and must stay deleted.
      await db.recurringDao.upsert(
        id: ruleId,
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

      final posted = await db.recurringDao.processAutoLogDueRules(now: now);

      expect(posted, 0);
      final all = await db.transactionsDao.allRows();
      expect(all.length, 1);
      expect(all.single.id, txnId);
      expect(all.single.deleted, isTrue);
      expect(await db.transactionsDao.watchAllActive(), isEmpty);
    });

    test('multi-cycle catch-up posts distinct ids and advances nextDueDate',
        () async {
      final ruleId = await seedAutoLogRule(
        db,
        nextDueDate: DateTime.utc(2026, 9, 5),
      );
      final now = DateTime.utc(2026, 11, 20);

      final posted = await db.recurringDao.processAutoLogDueRules(now: now);

      expect(posted, 3);
      final txns = await db.transactionsDao.watchAllActive();
      expect(txns.length, 3);
      final ids = txns.map((t) => t.id).toSet();
      expect(ids.length, 3);

      final rule = await db.recurringDao.byId(ruleId);
      expect(rule, isNotNull);
      expect(rule!.nextDueDate.toUtc(), DateTime.utc(2026, 12, 5));

      // Re-running is a no-op: same ids, no advance, nothing posted.
      final again = await db.recurringDao.processAutoLogDueRules(now: now);
      expect(again, 0);
      expect((await db.transactionsDao.watchAllActive()).length, 3);
      expect(
        (await db.recurringDao.byId(ruleId))!.nextDueDate.toUtc(),
        DateTime.utc(2026, 12, 5),
      );
    });
  });
}
