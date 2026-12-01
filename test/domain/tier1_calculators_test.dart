import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/seed/seed_data_builder.dart';
import 'package:taka_tracker/domain/calculators/account_calculator.dart';
import 'package:taka_tracker/domain/calculators/dashboard_calculator.dart';
import 'package:taka_tracker/domain/calculators/recurring_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

RecurringRuleView _rentRule(DateTime due) => RecurringRuleView(
      id: 'r-rent',
      title: 'Rent',
      type: TransactionType.expense,
      category: 'Rent & Utilities',
      accountFrom: 'Cash',
      amount: 1000000, // ৳10,000
      frequency: RecurringFrequency.monthly,
      dayOfMonth: 1,
      nextDueDate: due,
    );

RecurringRuleView _rule({
  required String id,
  required int amount,
  required RecurringFrequency frequency,
  required DateTime nextDueDate,
  int? dayOfMonth,
  TransactionType type = TransactionType.expense,
}) =>
    RecurringRuleView(
      id: id,
      title: id,
      type: type,
      category: 'Test',
      accountFrom: 'Cash',
      amount: amount,
      frequency: frequency,
      dayOfMonth: dayOfMonth,
      nextDueDate: nextDueDate,
    );

LoanView _loan({
  required DateTime firstDueDate,
  required int installments,
  int monthlyEmi = 100000, // ৳1,000
  String name = 'Test Loan',
}) =>
    LoanView(
      id: 'loan-$name',
      name: name,
      monthlyEmi: monthlyEmi,
      firstDueDate: firstDueDate,
      installmentsRemainingAtStart: installments,
    );

TxnView _debtPayment(DateTime date, String name) => TxnView(
      id: 'p-${date.millisecondsSinceEpoch}-$name',
      date: date,
      type: TransactionType.debtPayment,
      category: 'Debt',
      accountFrom: 'Cash',
      linkedTo: name,
      amount: 100000,
    );

void main() {
  group('DashboardCalculator.safeToSpend', () {
    final today = DateTime.utc(2026, 11, 28);

    test('seed data without recurring bills = -৳2,132', () {
      const calc = DashboardCalculator();
      final value = calc.safeToSpend(
        accounts: SeedData.accounts(),
        loans: SeedData.loans(),
        recurringRules: const [],
        txns: const [],
        trackingStart: SeedData.trackingStart,
        today: today,
      );
      expect(value, -213200);
      expect(value ~/ 100, -2132);
    });

    test('with a ৳10,000 rent bill within 30 days = -৳12,132', () {
      const calc = DashboardCalculator();
      final value = calc.safeToSpend(
        accounts: SeedData.accounts(),
        loans: SeedData.loans(),
        recurringRules: [_rentRule(DateTime.utc(2026, 12, 1))],
        txns: const [],
        trackingStart: SeedData.trackingStart,
        today: today,
      );
      expect(value, -1213200);
      expect(value ~/ 100, -12132);
    });
  });

  group('AccountCalculator credit metrics', () {
    test('creditUtilization and availableCredit for DBBL Gold', () {
      const calc = AccountCalculator();
      final dbbl = SeedData.accounts().firstWhere((a) => a.name == 'DBBL Gold');
      const txns = <TxnView>[];

      final util = calc.creditUtilization(dbbl, txns);
      final available = calc.availableCredit(dbbl, txns);

      expect(util, closeTo(0.18212, 1e-9));
      expect(available, 8178800);
      expect(available! ~/ 100, 81788);
    });

    test('non-credit account returns null metrics', () {
      const calc = AccountCalculator();
      final cash = SeedData.accounts().firstWhere((a) => a.name == 'Cash');
      expect(calc.creditUtilization(cash, const []), isNull);
      expect(calc.availableCredit(cash, const []), isNull);
    });
  });

  group('RecurringCalculator.nextOccurrence', () {
    test('clamps day 31 Jan → 28 Feb (non-leap)', () {
      const calc = RecurringCalculator();
      final rule = RecurringRuleView(
        id: 'r',
        title: 'x',
        type: TransactionType.expense,
        category: 'c',
        accountFrom: 'Cash',
        amount: 100,
        frequency: RecurringFrequency.monthly,
        dayOfMonth: 31,
        nextDueDate: DateTime.utc(2027, 1, 31),
      );
      final next = calc.nextOccurrence(rule, DateTime.utc(2027, 1, 31));
      expect(next, DateTime.utc(2027, 2, 28));
    });

    test('clamps day 31 Jan → 29 Feb (leap year)', () {
      const calc = RecurringCalculator();
      final rule = RecurringRuleView(
        id: 'r',
        title: 'x',
        type: TransactionType.expense,
        category: 'c',
        accountFrom: 'Cash',
        amount: 100,
        frequency: RecurringFrequency.monthly,
        dayOfMonth: 31,
        nextDueDate: DateTime.utc(2024, 1, 31),
      );
      final next = calc.nextOccurrence(rule, DateTime.utc(2024, 1, 31));
      expect(next, DateTime.utc(2024, 2, 29));
    });
  });

  group('RecurringCalculator.upcomingBillsAmount', () {
    const calc = RecurringCalculator();
    final today = DateTime.utc(2026, 12, 1);

    test('weekly rule counts every occurrence within 30 days', () {
      final amount = calc.upcomingBillsAmount(
        [
          _rule(
            id: 'weekly',
            amount: 10000, // ৳100
            frequency: RecurringFrequency.weekly,
            nextDueDate: DateTime.utc(2026, 12, 1),
          ),
        ],
        today,
      );
      // Dec 1, 8, 15, 22, 29 → 5 occurrences (not 1).
      expect(amount, 5 * 10000);
    });

    test('monthly rule: day 0 and day 30 included, day 31 excluded', () {
      final amount = calc.upcomingBillsAmount(
        [
          _rule(
            id: 'today',
            amount: 1000,
            frequency: RecurringFrequency.monthly,
            nextDueDate: DateTime.utc(2026, 12, 1),
          ),
          _rule(
            id: 'day30',
            amount: 1000,
            frequency: RecurringFrequency.monthly,
            nextDueDate: DateTime.utc(2026, 12, 31),
          ),
          _rule(
            id: 'day31',
            amount: 1000,
            frequency: RecurringFrequency.monthly,
            nextDueDate: DateTime.utc(2027, 1, 1),
          ),
        ],
        today,
      );
      // Day 0 (Dec 1) + day 30 (Dec 31) counted; day 31 (Jan 1) excluded.
      expect(amount, 2000);
    });

    test('overdue occurrences plus upcoming ones inside the window', () {
      final amount = calc.upcomingBillsAmount(
        [
          _rule(
            id: 'overdue',
            amount: 10000,
            frequency: RecurringFrequency.monthly,
            nextDueDate: DateTime.utc(2026, 10, 15),
          ),
        ],
        today,
      );
      // Oct 15 (overdue), Nov 15 (overdue), Dec 15 (upcoming) → 3.
      expect(amount, 3 * 10000);
    });

    test('ignores income rules and respects the iteration cap', () {
      final income = _rule(
        id: 'income',
        amount: 5000,
        frequency: RecurringFrequency.monthly,
        nextDueDate: DateTime.utc(2026, 12, 1),
        type: TransactionType.income,
      );
      final ancient = _rule(
        id: 'ancient',
        amount: 1,
        frequency: RecurringFrequency.weekly,
        nextDueDate: DateTime.utc(2000, 1, 1),
      );
      expect(calc.upcomingBillsAmount([income], today), 0);
      // Capped at 60 iterations: 60 * 1 paisa, never an infinite loop.
      expect(calc.upcomingBillsAmount([ancient], today), 60);
    });
  });

  group('DashboardCalculator.emiDueWithin', () {
    const calc = DashboardCalculator();
    final today = DateTime.utc(2026, 12, 1);
    final trackingStart = SeedData.trackingStart;

    test('counts 2 overdue EMIs + 1 upcoming EMI inside 30 days', () {
      final loan = _loan(
        firstDueDate: DateTime.utc(2026, 10, 1),
        installments: 12,
      );
      final value = calc.emiDueWithin([loan], const [], trackingStart, today);
      // Oct 1, Nov 1 (overdue), Dec 1 (inside window) → 3 installments.
      expect(value, 3 * 100000);
    });

    test('caps at remaining installments', () {
      final loan = _loan(
        firstDueDate: DateTime.utc(2026, 10, 1),
        installments: 2,
      );
      final value = calc.emiDueWithin([loan], const [], trackingStart, today);
      expect(value, 2 * 100000);
    });

    test('cleared loan counts 0', () {
      final loan = _loan(
        firstDueDate: DateTime.utc(2026, 10, 1),
        installments: 2,
      );
      final payments = [
        _debtPayment(DateTime.utc(2026, 11, 23), loan.name),
        _debtPayment(DateTime.utc(2026, 11, 24), loan.name),
      ];
      final value = calc.emiDueWithin([loan], payments, trackingStart, today);
      expect(value, 0);
    });
  });

  group('DashboardCalculator.breakdown', () {
    const calc = DashboardCalculator();
    final today = DateTime.utc(2026, 11, 28);

    test('matches netPosition and safeToSpend on seed data', () {
      final accounts = SeedData.accounts();
      final goals = SeedData.savingsGoals();
      final loans = SeedData.loans();
      final rules = [_rentRule(DateTime.utc(2026, 12, 1))];
      const txns = <TxnView>[];

      final bd = calc.breakdown(
        accounts: accounts,
        goals: goals,
        loans: loans,
        recurringRules: rules,
        txns: txns,
        trackingStart: SeedData.trackingStart,
        today: today,
      );

      final expectedNet = calc.netPosition(
        accounts: accounts,
        goals: goals,
        loans: loans,
        txns: txns,
        trackingStart: SeedData.trackingStart,
      );
      final expectedSafe = calc.safeToSpend(
        accounts: accounts,
        loans: loans,
        recurringRules: rules,
        txns: txns,
        trackingStart: SeedData.trackingStart,
        today: today,
      );

      expect(bd.cashAndBank, 2900000);
      expect(bd.cardPositiveCredit, 0);
      expect(bd.totalSavings, 0);
      expect(bd.cardOwed, 1821200);
      expect(bd.emiOutstanding, 11076000);
      expect(bd.netPosition, expectedNet);
      expect(bd.netPosition, -9997200);
      expect(bd.emiDue30d, 1292000);
      expect(bd.recurringBillsDue30d, 1000000);
      expect(bd.safeToSpend, expectedSafe);
      expect(bd.safeToSpend, -1213200);
      expect(bd.emiDueItems.fold<int>(0, (s, e) => s + e.amount), bd.emiDue30d);
      expect(
        bd.recurringDueItems.fold<int>(0, (s, e) => s + e.amount),
        bd.recurringBillsDue30d,
      );
    });

    test('includes cardPositiveCredit when credit card has positive balance',
        () {
      const accounts = [
        AccountView(
          id: 'cash',
          name: 'Cash',
          type: AccountType.cash,
          openingBalance: 100000, // ৳1,000
        ),
        AccountView(
          id: 'cc-pos',
          name: 'Overpaid Card',
          type: AccountType.creditCard,
          openingBalance: 50000, // +৳500 overpayment/refund
        ),
        AccountView(
          id: 'cc-owed',
          name: 'Active Card',
          type: AccountType.creditCard,
          openingBalance: -20000, // -৳200 owed
        ),
      ];
      final goals = [
        SavingsGoalView(
          id: 'g1',
          name: 'Trip',
          target: 500000,
          openingSaved: 30000, // ৳300
          targetDate: DateTime.utc(2027, 6, 1),
        ),
      ];

      final bd = calc.breakdown(
        accounts: accounts,
        goals: goals,
        loans: const [],
        recurringRules: const [],
        txns: const [],
        trackingStart: SeedData.trackingStart,
        today: today,
      );

      expect(bd.cashAndBank, 100000);
      expect(bd.cardPositiveCredit, 50000);
      expect(bd.totalSavings, 30000);
      expect(bd.cardOwed, 20000);
      expect(
        bd.netPosition,
        calc.netPosition(
          accounts: accounts,
          goals: goals,
          loans: const [],
          txns: const [],
          trackingStart: SeedData.trackingStart,
        ),
      );
      expect(bd.netPosition, 160000); // 1,000 + 500 + 300 - 200
      expect(
        bd.safeToSpend,
        calc.safeToSpend(
          accounts: accounts,
          loans: const [],
          recurringRules: const [],
          txns: const [],
          trackingStart: SeedData.trackingStart,
          today: today,
        ),
      );
      expect(bd.safeToSpend, 130000); // 1,000 + 500 - 200 (savings excluded)
    });

    test(
        'itemizes multi-installment EMIs and multi-occurrence recurring bills with exact sum invariants',
        () {
      final refToday = DateTime.utc(2026, 12, 1);
      final loans = [
        _loan(
          name: 'Overdue Loan',
          firstDueDate: DateTime.utc(2026, 10, 1), // Oct 1, Nov 1, Dec 1 → 3
          installments: 10,
          monthlyEmi: 150000,
        ),
        _loan(
          name: 'Single EMI',
          firstDueDate: DateTime.utc(2026, 12, 15),
          installments: 5,
          monthlyEmi: 200000,
        ),
        _loan(
          name: 'Future Loan',
          firstDueDate: DateTime.utc(2027, 2, 1),
          installments: 5,
          monthlyEmi: 300000,
        ),
      ];
      final rules = [
        _rule(
          id: 'Weekly Groceries',
          amount: 10000,
          frequency: RecurringFrequency.weekly,
          nextDueDate: DateTime.utc(2026, 12, 1), // Dec 1,8,15,22,29 → 5x
        ),
        _rule(
          id: 'Internet',
          amount: 120000,
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime.utc(2026, 12, 10), // 1x
        ),
        _rule(
          id: 'Salary',
          amount: 5000000,
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime.utc(2026, 12, 1),
          type: TransactionType.income, // ignored
        ),
      ];
      const accounts = [
        AccountView(
          id: 'cash',
          name: 'Cash',
          type: AccountType.cash,
          openingBalance: 2000000,
        ),
      ];

      final bd = calc.breakdown(
        accounts: accounts,
        goals: const [],
        loans: loans,
        recurringRules: rules,
        txns: const [],
        trackingStart: SeedData.trackingStart,
        today: refToday,
      );

      expect(bd.emiDueItems.length, 2);
      expect(bd.emiDueItems[0].label, 'Overdue Loan');
      expect(bd.emiDueItems[0].amount, 450000);
      expect(bd.emiDueItems[0].subtitle, '3 installments');
      expect(bd.emiDueItems[1].label, 'Single EMI');
      expect(bd.emiDueItems[1].amount, 200000);
      expect(bd.emiDueItems[1].subtitle, isNull);
      expect(bd.emiDue30d, 650000);
      expect(bd.emiDueItems.fold<int>(0, (s, e) => s + e.amount), bd.emiDue30d);

      expect(bd.recurringDueItems.length, 2);
      expect(bd.recurringDueItems[0].label, 'Weekly Groceries');
      expect(bd.recurringDueItems[0].amount, 50000);
      expect(bd.recurringDueItems[0].subtitle, '5x');
      expect(bd.recurringDueItems[1].label, 'Internet');
      expect(bd.recurringDueItems[1].amount, 120000);
      expect(bd.recurringDueItems[1].subtitle, isNull);
      expect(bd.recurringBillsDue30d, 170000);
      expect(
        bd.recurringDueItems.fold<int>(0, (s, e) => s + e.amount),
        bd.recurringBillsDue30d,
      );

      expect(
        bd.safeToSpend,
        calc.safeToSpend(
          accounts: accounts,
          loans: loans,
          recurringRules: rules,
          txns: const [],
          trackingStart: SeedData.trackingStart,
          today: refToday,
        ),
      );
      expect(bd.safeToSpend, 2000000 - 650000 - 170000);
    });
  });
}