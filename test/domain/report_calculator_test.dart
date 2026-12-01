import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/seed/seed_data_builder.dart';
import 'package:taka_tracker/domain/calculators/account_calculator.dart';
import 'package:taka_tracker/domain/calculators/report_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

TxnView _txn({
  required String id,
  required DateTime date,
  required TransactionType type,
  required String category,
  required int amount,
  String accountFrom = 'Cash',
  String? accountTo,
  String? linkedTo,
}) {
  return TxnView(
    id: id,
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
  const calc = ReportCalculator();

  test('monthlyTrend returns chronological months with zeros for empty months',
      () {
    final txns = [
      _txn(
        id: '1',
        date: DateTime.utc(2026, 9, 10),
        type: TransactionType.income,
        category: 'Salary',
        amount: 5000000,
      ),
      _txn(
        id: '2',
        date: DateTime.utc(2026, 11, 5),
        type: TransactionType.expense,
        category: 'Food & Groceries',
        amount: 800000,
      ),
      _txn(
        id: '3',
        date: DateTime.utc(2026, 11, 8),
        type: TransactionType.transfer,
        category: 'Transfer',
        amount: 1000000,
        accountTo: 'Bank Account',
      ),
    ];

    final trend = calc.monthlyTrend(txns, DateTime.utc(2026, 11, 1), months: 6);
    expect(trend.length, 6);
    expect(trend.first.month, DateTime.utc(2026, 6, 1));
    expect(trend.last.month, DateTime.utc(2026, 11, 1));

    final sep = trend.firstWhere((p) => p.month == DateTime.utc(2026, 9, 1));
    expect(sep.income, 5000000);
    expect(sep.expenses, 0);

    final oct = trend.firstWhere((p) => p.month == DateTime.utc(2026, 10, 1));
    expect(oct.income, 0);
    expect(oct.expenses, 0);

    final nov = trend.last;
    expect(nov.expenses, 800000);
    expect(nov.income, 0, reason: 'Transfers never count as income/expense');
  });

  test(
      'categoryBreakdown sorts descending, sums shares to 1.0, excludes transfers',
      () {
    final monthTxns = [
      _txn(
        id: '1',
        date: DateTime.utc(2026, 11, 2),
        type: TransactionType.expense,
        category: 'Transport',
        amount: 200000,
      ),
      _txn(
        id: '2',
        date: DateTime.utc(2026, 11, 3),
        type: TransactionType.expense,
        category: 'Food & Groceries',
        amount: 600000,
      ),
      _txn(
        id: '3',
        date: DateTime.utc(2026, 11, 4),
        type: TransactionType.expense,
        category: 'Food & Groceries',
        amount: 200000,
      ),
      _txn(
        id: '4',
        date: DateTime.utc(2026, 11, 5),
        type: TransactionType.transfer,
        category: 'Transfer',
        amount: 900000,
        accountTo: 'DBBL Gold',
      ),
      _txn(
        id: '5',
        date: DateTime.utc(2026, 11, 6),
        type: TransactionType.income,
        category: 'Salary',
        amount: 5000000,
      ),
    ];

    final slices = calc.categoryBreakdown(monthTxns);
    expect(slices.length, 2);
    expect(slices.first.category, 'Food & Groceries');
    expect(slices.first.amount, 800000);
    expect(slices.first.share, closeTo(0.8, 1e-9));
    expect(slices[1].category, 'Transport');
    expect(slices[1].share, closeTo(0.2, 1e-9));
    expect(slices.fold<double>(0, (s, e) => s + e.share), closeTo(1.0, 1e-9));
  });

  test('categoryBreakdown returns empty list when no expenses exist', () {
    expect(calc.categoryBreakdown(const []), isEmpty);
  });

  test('netWorthTrend reflects cumulative cash flow across months', () {
    final accounts = SeedData.accounts();
    final loans = SeedData.loans();
    final goals = SeedData.savingsGoals();
    final txns = [
      _txn(
        id: 'sal-nov',
        date: DateTime.utc(2026, 11, 25),
        type: TransactionType.income,
        category: 'Salary',
        amount: 5000000, // +৳50,000
      ),
      _txn(
        id: 'emi-dec',
        date: DateTime.utc(2026, 12, 8),
        type: TransactionType.debtPayment,
        category: 'EMI / Loan',
        amount: 800000, // Cash -8k, EMI outstanding -8k → net worth unchanged
        linkedTo: 'Meghna',
      ),
    ];

    final points = calc.netWorthTrend(
      accounts: accounts,
      goals: goals,
      loans: loans,
      txns: txns,
      trackingStart: SeedData.trackingStart,
      endMonth: DateTime.utc(2026, 12, 1),
      months: 3,
    );

    expect(points.length, 3);
    // Oct: before salary -> seed netPosition = -99,972 BDT = -9,997,200 paisa
    expect(points[0].netWorth, -9997200);
    // Nov: after +50,000 salary -> -49,972 BDT = -4,997,200 paisa
    expect(points[1].netWorth, -4997200);
    // Dec: paying 8,000 EMI reduces cash by 8k AND reduces EMI liability by 8k -> same net worth
    expect(points[2].netWorth, -4997200);
  });

  test(
      'balance adjustments move net worth in their month only and never count as income/expense',
      () {
    final accounts = <AccountView>[
      const AccountView(
        id: 'cash',
        name: 'Cash',
        type: AccountType.cash,
        openingBalance: 100000,
      ),
    ];
    final txns = <TxnView>[
      _txn(
        id: 'adj-in',
        date: DateTime.utc(2026, 12, 5),
        type: TransactionType.balanceAdjustmentIn,
        category: 'Balance Adjustment',
        amount: 25000,
      ),
      _txn(
        id: 'adj-out',
        date: DateTime.utc(2026, 12, 6),
        type: TransactionType.balanceAdjustmentOut,
        category: 'Balance Adjustment',
        amount: 10000,
      ),
    ];

    final points = calc.netWorthTrend(
      accounts: accounts,
      goals: const <SavingsGoalView>[],
      loans: const <LoanView>[],
      txns: txns,
      trackingStart: DateTime.utc(2026, 10, 1),
      endMonth: DateTime.utc(2026, 12, 1),
      months: 3,
    );

    // October & November predate the adjustments and stay at opening balance.
    expect(points[0].month, DateTime.utc(2026, 10, 1));
    expect(points[0].netWorth, 100000);
    expect(points[1].month, DateTime.utc(2026, 11, 1));
    expect(points[1].netWorth, 100000);

    // December reflects +25,000 then -10,000.
    expect(points[2].month, DateTime.utc(2026, 12, 1));
    expect(points[2].netWorth, 115000);

    // Account balance agrees with the net-worth delta.
    const accountCalc = AccountCalculator();
    expect(
      accountCalc.currentBalance(accounts.single, txns),
      115000,
    );

    // Adjustments are neither income nor expenses, and are not categorised.
    final decTxns = calc.txnsInMonth(txns, DateTime.utc(2026, 12, 1));
    final monthly =
        calc.monthlyTrend(decTxns, DateTime.utc(2026, 12, 1), months: 1);
    expect(monthly.single.income, 0);
    expect(monthly.single.expenses, 0);
    expect(calc.categoryBreakdown(decTxns), isEmpty);
  });
}
