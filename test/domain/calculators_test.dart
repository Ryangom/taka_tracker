import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/onesync/sync_merger.dart';
import 'package:taka_tracker/data/seed/seed_data_builder.dart';
import 'package:taka_tracker/domain/calculators/account_calculator.dart';
import 'package:taka_tracker/domain/calculators/budget_calculator.dart';
import 'package:taka_tracker/domain/calculators/dashboard_calculator.dart';
import 'package:taka_tracker/domain/calculators/loan_calculator.dart';
import 'package:taka_tracker/domain/calculators/monthly_calculator.dart';
import 'package:taka_tracker/domain/calculators/savings_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

/// Test helpers.
AccountView cashAccount() => SeedData.accounts().firstWhere((a) => a.name == 'Cash');
AccountView dbblAccount() =>
    SeedData.accounts().firstWhere((a) => a.name == 'DBBL Gold');
LoanView meghnaLoan() => SeedData.loans().firstWhere((l) => l.name == 'Meghna');
LoanView bkashLoan() => SeedData.loans().firstWhere((l) => l.name == 'bKash');

TxnView txn({
  required DateTime date,
  required TransactionType type,
  String category = 'Other',
  String accountFrom = 'Cash',
  String? accountTo,
  String? linkedTo,
  int amount = 0,
}) {
  return TxnView(
    id: 't-${date.millisecondsSinceEpoch}-${type.name}',
    date: date,
    type: type,
    category: category,
    accountFrom: accountFrom,
    accountTo: accountTo,
    linkedTo: linkedTo,
    amount: amount,
  );
}

void main() {
  // ====================================================================
  // Required test (a): a ৳250 Cash Expense lowers Cash to 28,750.
  // ====================================================================
  test('(a) ৳250 Cash Expense lowers Cash to ৳28,750', () {
    const calc = AccountCalculator();
    final expense = txn(
      date: DateTime.utc(2026, 11, 23),
      type: TransactionType.expense,
      accountFrom: 'Cash',
      amount: 25000, // ৳250 = 25,000 paisa
    );
    final balance = calc.currentBalance(cashAccount(), [expense]);
    expect(balance, 2900000 - 25000);
    expect(balance ~/ 100, 28750);
  });

  // ====================================================================
  // Required test (b): Paying DBBL ৳18,212 as a Transfer from Cash to
  // DBBL Gold sets the card to 0 and Cash to 10,788 without changing
  // monthly expenses.
  // ====================================================================
  test('(b) DBBL bill ৳18,212 as Transfer → card 0, Cash 10,788, expenses 0', () {
    const accCalc = AccountCalculator();
    const monCalc = MonthlyCalculator();
    final transfer = txn(
      date: DateTime.utc(2026, 11, 23),
      type: TransactionType.transfer,
      accountFrom: 'Cash',
      accountTo: 'DBBL Gold',
      amount: 1821200, // ৳18,212 = 1,821,200 paisa
    );
    final txns = [transfer];

    final cashBalance = accCalc.currentBalance(cashAccount(), txns);
    final cardOwed = accCalc.cardOwed(dbblAccount(), txns);
    final expenses = monCalc.expenses(txns);

    expect(cashBalance ~/ 100, 10788, reason: 'Cash should be ৳10,788');
    expect(cardOwed, 0, reason: 'Credit card owed should be 0');
    expect(expenses, 0, reason: 'Transfers do not count as expenses');
  });

  // ====================================================================
  // Required test (c): one DebtPayment linked to Meghna leaves 11
  // installments and moves nextDue to 2027-01-08.
  // ====================================================================
  test('(c) one Meghna DebtPayment → 11 left, nextDue 2027-01-08', () {
    const calc = LoanCalculator();
    final loan = meghnaLoan();
    final payment = txn(
      date: DateTime.utc(2026, 12, 8),
      type: TransactionType.debtPayment,
      accountFrom: 'Cash',
      linkedTo: 'Meghna',
      amount: 800000, // ৳8,000
    );
    final paid = calc.paid(loan, [payment], SeedData.trackingStart);
    final left = calc.left(paid, loan);
    final next = calc.nextDue(loan, paid);

    expect(paid, 1);
    expect(left, 11);
    expect(next, DateTime.utc(2027, 1, 8));
  });

  // ====================================================================
  // Required test (d): a Transfer never changes income/expense totals.
  // ====================================================================
  test('(d) Transfer never affects income or expense totals', () {
    const calc = MonthlyCalculator();
    final txns = [
      txn(
        date: DateTime.utc(2026, 11, 23),
        type: TransactionType.transfer,
        accountFrom: 'Cash',
        accountTo: 'Bank Account',
        amount: 500000, // ৳5,000
      ),
      txn(
        date: DateTime.utc(2026, 11, 23),
        type: TransactionType.income,
        accountFrom: 'Cash',
        amount: 100000,
      ),
      txn(
        date: DateTime.utc(2026, 11, 23),
        type: TransactionType.expense,
        accountFrom: 'Cash',
        amount: 50000,
      ),
    ];

    expect(calc.income(txns), 100000, reason: 'Income = ৳1,000 only');
    expect(calc.expenses(txns), 50000, reason: 'Expense = ৳500 only');
    expect(calc.debtPaid(txns), 0);
  });

  // ====================================================================
  // Required test (e): status flips to "Due soon" when nextDue is within
  // 7 days.
  // ====================================================================
  test('(e) status flips to Due soon within 7 days', () {
    const calc = LoanCalculator();
    final today = DateTime.utc(2026, 11, 26);

    // 5 days away → Due soon.
    final in5 = DateTime.utc(2026, 12, 1);
    expect(calc.status(in5, today), LoanStatus.dueSoon);

    // 8 days away → On track.
    final in8 = DateTime.utc(2026, 12, 4);
    expect(calc.status(in8, today), LoanStatus.onTrack);

    // Yesterday → Overdue.
    final yesterday = DateTime.utc(2026, 11, 25);
    expect(calc.status(yesterday, today), LoanStatus.overdue);

    // Cleared.
    expect(calc.status(null, today), LoanStatus.cleared);
  });

  // ====================================================================
  // Required test (f): sync merge — two edits to the same row resolve by
  // newest updatedAt; a deleted row stays deleted (tombstone).
  // ====================================================================
  test('(f) sync merge: newest wins, tombstones persist', () {
    const merger = SyncMerger();

    final older = _Row('r1', DateTime.utc(2026, 11, 22, 10), false);
    final newer = _Row('r1', DateTime.utc(2026, 11, 22, 11), false);
    expect(merger.merge([older], [newer]).single.updatedAt, newer.updatedAt);
    expect(merger.merge([newer], [older]).single.updatedAt, newer.updatedAt);

    // Tombstone beats an older non-tombstone.
    final tombstone = _Row('r2', DateTime.utc(2026, 11, 22, 12), true);
    final alive = _Row('r2', DateTime.utc(2026, 11, 22, 9), false);
    final merged = merger.merge([alive], [tombstone]);
    expect(merged.single.deleted, true, reason: 'Tombstone must win');

    // Newer alive row beats older tombstone (rare but possible).
    final newerAlive = _Row('r3', DateTime.utc(2026, 11, 22, 15), false);
    final olderTomb = _Row('r3', DateTime.utc(2026, 11, 22, 10), true);
    expect(merger.merge([olderTomb], [newerAlive]).single.deleted, false);
  });

  // ====================================================================
  // Required test (g): a 412 on upload triggers re-download, merge, retry.
  // This is enforced in the sync service (Phase 4); here we sanity-test
  // that the merge+retry loop converges: two rounds with no fresh remote
  // change produce a stable merged set.
  // ====================================================================
  test('(g) merge+retry converges: idempotent second round', () {
    const merger = SyncMerger();
    final local = [
      _Row('a', DateTime.utc(2026, 11, 22, 9), false),
      _Row('b', DateTime.utc(2026, 11, 22, 10), false),
    ];
    final remote = [
      _Row('b', DateTime.utc(2026, 11, 22, 11), false),
      _Row('c', DateTime.utc(2026, 11, 22, 12), false),
    ];

    // First merge round (simulates processing a 412-retry remote).
    final first = merger.merge(local, remote);
    // Second merge round (re-download returns the same set we just wrote).
    final second = merger.merge(first, first);

    expect(second.length, 3);
    // Round 2 is stable (idempotent).
    expect(second.map((r) => r.id).toSet(), first.map((r) => r.id).toSet());
    // The newer 'b' wins.
    final b = second.firstWhere((r) => r.id == 'b');
    expect(b.updatedAt, DateTime.utc(2026, 11, 22, 11));
  });

  // ====================================================================
  // Seed-data sanity check from section 4: with no transactions,
  // cashAndBank = 29,000, card owed = 18,212, EMI outstanding = 110,760,
  // netPosition = -99,972.
  // ====================================================================
  test('seed-data check: netPosition = -৳99,972 with no transactions', () {
    const calc = DashboardCalculator();
    final accounts = SeedData.accounts();
    final loans = SeedData.loans();
    final goals = SeedData.savingsGoals();
    const txns = <TxnView>[];

    final cashAndBank = calc.cashAndBank(accounts, txns);
    final cardOwed = calc.totalCardOwed(accounts, txns);
    final emiOut = calc.totalEmiOutstanding(loans, txns, SeedData.trackingStart);
    final savings = calc.totalSavings(goals, txns);
    final net = calc.netPosition(
      accounts: accounts,
      goals: goals,
      loans: loans,
      txns: txns,
      trackingStart: SeedData.trackingStart,
    );

    expect(cashAndBank ~/ 100, 29000, reason: 'cashAndBank');
    expect(cardOwed ~/ 100, 18212, reason: 'cardOwed');
    expect(emiOut ~/ 100, 110760,
        reason: 'EMI outstanding (Meghna 96,000 + bKash 14,760)',);
    expect(savings, 0);
    expect(net ~/ 100, -99972, reason: 'netPosition');
  });

  // ====================================================================
  // Loan calculator: addMonths clamps day to month length.
  // ====================================================================
  test('LoanCalculator.addMonths clamps day to month length', () {
    const calc = LoanCalculator();
    // 31 Jan 2027 + 1 month → 28 Feb 2027 (not a leap year).
    expect(
      calc.addMonths(DateTime.utc(2027, 1, 31), 1),
      DateTime.utc(2027, 2, 28),
    );
    // 30 Jan + 1 month → 28 Feb.
    expect(
      calc.addMonths(DateTime.utc(2027, 1, 30), 1),
      DateTime.utc(2027, 2, 28),
    );
    // 31 Jan 2024 + 1 month → 29 Feb 2024 (leap year).
    expect(
      calc.addMonths(DateTime.utc(2024, 1, 31), 1),
      DateTime.utc(2024, 2, 29),
    );
    // Cross year: 8 Dec 2026 + 1 month → 8 Jan 2027.
    expect(
      calc.addMonths(DateTime.utc(2026, 12, 8), 1),
      DateTime.utc(2027, 1, 8),
    );
  });

  test('LoanCalculator.finalDue = firstDueDate + (n-1) months', () {
    const calc = LoanCalculator();
    // Meghna: firstDue 2026-12-08, 12 remaining → final = 2027-11-08.
    expect(
      calc.finalDue(meghnaLoan()),
      DateTime.utc(2027, 11, 8),
    );
    // bKash: firstDue 2026-12-02, 3 remaining → final = 2027-02-02.
    expect(
      calc.finalDue(bkashLoan()),
      DateTime.utc(2027, 2, 2),
    );
  });

  // ====================================================================
  // Budget calculator: status transitions.
  // ====================================================================
  test('BudgetCalculator.status transitions', () {
    const calc = BudgetCalculator();
    const line = BudgetLineView(
      id: 'food',
      category: 'Food & Groceries',
      monthlyBudget: 800000, // ৳8,000
    );

    expect(calc.status(line, 0).label, '-');
    expect(calc.status(line, 400000).label, 'OK'); // 50%
    expect(calc.status(line, 640000).label, 'Watch'); // 80%
    expect(calc.status(line, 800000).label, 'Watch'); // 100%
    expect(calc.status(line, 800001).label, 'Over'); // >100%
    expect(calc.status(line, 900000).label, 'Over');
  });

  // ====================================================================
  // Savings calculator: progress clamps to 1.0; neededPerMonth divides
  // remaining by months to targetDate.
  // ====================================================================
  test('SavingsCalculator: progress, remaining, neededPerMonth', () {
    const calc = SavingsCalculator();
    final goal = SavingsGoalView(
      id: 'g',
      name: 'Emergency Fund',
      target: 10000000, // ৳1,00,000
      openingSaved: 2500000, // ৳25,000 (25%)
      targetDate: DateTime.utc(2027, 11, 30),
    );
    const txns = <TxnView>[];

    final saved = calc.saved(goal, txns);
    expect(saved, 2500000);
    expect(calc.progress(goal, saved), closeTo(0.25, 1e-9));
    expect(calc.remaining(goal, saved), 7500000);

    // 12 months from 2026-11-22 to 2027-11-30.
    final today = DateTime.utc(2026, 11, 22);
    final perMonth = calc.neededPerMonth(goal, saved, today);
    expect(perMonth, (7500000 / 12).ceil());
  });

  test('SavingsCalculator: clamps progress to 1.0 when over-funded', () {
    const calc = SavingsCalculator();
    final goal = SavingsGoalView(
      id: 'g',
      name: 'Car',
      target: 100000,
      openingSaved: 200000,
      targetDate: DateTime.utc(2027, 1, 1),
    );
    expect(calc.progress(goal, 200000), 1.0);
    expect(calc.remaining(goal, 200000), 0);
    expect(calc.neededPerMonth(goal, 200000, DateTime.utc(2026, 11, 1)), 0);
  });

  test('MonthlyCalculator.savingsRatePerMille: 0 when income is 0', () {
    const calc = MonthlyCalculator();
    expect(calc.savingsRatePerMille([]), 0);
    expect(
      calc.savingsRatePerMille([
        txn(
          date: DateTime.utc(2026, 11, 5),
          type: TransactionType.expense,
          amount: 50000,
        ),
      ]),
      0,
    );
  });

  test('MonthlyCalculator: full snapshot', () {
    const calc = MonthlyCalculator();
    final txns = [
      txn(
          date: DateTime.utc(2026, 11, 5),
          type: TransactionType.income,
          amount: 500000,), // ৳5,000
      txn(
          date: DateTime.utc(2026, 11, 6),
          type: TransactionType.expense,
          amount: 100000,), // ৳1,000
      txn(
          date: DateTime.utc(2026, 11, 7),
          type: TransactionType.debtPayment,
          amount: 800000,), // ৳8,000
      txn(
          date: DateTime.utc(2026, 11, 8),
          type: TransactionType.savingsDeposit,
          amount: 200000,), // ৳2,000
      txn(
          date: DateTime.utc(2026, 11, 9),
          type: TransactionType.savingsWithdrawal,
          amount: 50000,), // ৳500
    ];
    expect(calc.income(txns), 500000);
    expect(calc.expenses(txns), 100000);
    expect(calc.debtPaid(txns), 800000);
    expect(calc.savedNet(txns), 150000);
    expect(calc.netCashFlow(txns), -400000); // 500k - 100k - 800k
    expect(calc.leftAfterSavings(txns), -550000); // -400k - 150k
    expect(calc.savingsRatePerMille(txns), 300); // 150k/500k = 30% = 300‰
  });
}

/// Minimal Versioned row for sync tests.
class _Row extends VersionedRow {
  const _Row(super.id, super.updatedAt, super.deleted);
}
