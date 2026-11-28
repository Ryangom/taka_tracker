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
}