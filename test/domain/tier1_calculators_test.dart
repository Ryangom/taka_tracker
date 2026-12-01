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
}