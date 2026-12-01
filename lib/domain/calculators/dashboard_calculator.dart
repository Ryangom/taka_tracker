import '../entities/entities.dart';
import 'account_calculator.dart';
import 'loan_calculator.dart';
import 'recurring_calculator.dart';
import 'savings_calculator.dart';

/// Top-level dashboard aggregates. The seed-data sanity check (section 4)
/// should produce:
///   cashAndBank   = 29,000
///   cardOwed      = 18,212
///   EMI outstanding = 110,760  (Meghna 96,000 + bKash 14,760)
///   netPosition   = -99,972
class DashboardCalculator {
  const DashboardCalculator();

  final AccountCalculator _accounts = const AccountCalculator();
  final LoanCalculator _loans = const LoanCalculator();
  final SavingsCalculator _savings = const SavingsCalculator();
  final RecurringCalculator _recurring = const RecurringCalculator();

  int cashAndBank(Iterable<AccountView> accounts, Iterable<TxnView> txns) =>
      _accounts.cashAndBank(accounts, txns);

  int totalCardOwed(Iterable<AccountView> accounts, Iterable<TxnView> txns) =>
      _accounts.totalCardOwed(accounts, txns);

  int totalEmiOutstanding(
    Iterable<LoanView> loans,
    Iterable<TxnView> txns,
    DateTime trackingStart,
  ) {
    return loans.fold(0, (sum, loan) {
      final paid = _loans.paid(loan, txns, trackingStart);
      final left = _loans.left(paid, loan);
      return sum + _loans.outstanding(loan, left);
    });
  }

  int totalSavings(
    Iterable<SavingsGoalView> goals,
    Iterable<TxnView> txns,
  ) {
    return goals.fold(0, (sum, g) => sum + _savings.saved(g, txns));
  }

  /// cashAndBank + totalSavings - cardOwed - totalEmiOutstanding.
  ///
  /// Credit-card overpayments (positive card balance, e.g. refunds) are
  /// preserved: they add to net position via `totalCardPositiveCredit`
  /// instead of vanishing when `cardOwed` clamps at zero.
  int netPosition({
    required Iterable<AccountView> accounts,
    required Iterable<SavingsGoalView> goals,
    required Iterable<LoanView> loans,
    required Iterable<TxnView> txns,
    required DateTime trackingStart,
  }) {
    return cashAndBank(accounts, txns) +
        totalCardPositiveCredit(accounts, txns) +
        totalSavings(goals, txns) -
        totalCardOwed(accounts, txns) -
        totalEmiOutstanding(loans, txns, trackingStart);
  }

  /// Sum of positive credit-card balances (overpayments/refunds held on the
  /// card) for accounts included in net worth. Zero for non-credit-card
  /// accounts.
  int totalCardPositiveCredit(
    Iterable<AccountView> accounts,
    Iterable<TxnView> txns,
  ) {
    return accounts
        .where((a) => a.type.isCreditCard && a.includeInNetWorth)
        .fold(0, (sum, a) {
      final balance = _accounts.currentBalance(a, txns);
      return sum + (balance > 0 ? balance : 0);
    });
  }

  /// EMIs due within [windowDays] from [today] (loans not yet cleared).
  ///
  /// Sums `monthlyEmi` for every unpaid installment — including all overdue
  /// installments — whose scheduled due date is on or before
  /// `today + windowDays`. Only remaining installments (`left`) are counted.
  int emiDueWithin(
    Iterable<LoanView> loans,
    Iterable<TxnView> txns,
    DateTime trackingStart,
    DateTime today, {
    int windowDays = 30,
  }) {
    final end = _dayStart(today).add(Duration(days: windowDays));
    return loans.fold(0, (sum, loan) {
      final paid = _loans.paid(loan, txns, trackingStart);
      final left = _loans.left(paid, loan);
      if (left == 0) return sum; // cleared
      var due = 0;
      for (var i = 0; i < left; i++) {
        final installmentDue =
            _dayStart(_loans.addMonths(loan.firstDueDate, paid + i));
        if (installmentDue.isAfter(end)) break;
        due += loan.monthlyEmi;
      }
      return sum + due;
    });
  }

  /// Recurring expense bills due within [windowDays] from [today].
  int recurringBillsDueWithin(
    Iterable<RecurringRuleView> recurringRules,
    DateTime today, {
    int windowDays = 30,
  }) {
    return _recurring.upcomingBillsAmount(
      recurringRules,
      today,
      windowDays: windowDays,
    );
  }

  /// Safe to spend = cashAndBank − cardOwed − EMIs due within 30d − recurring
  /// expense bills due within 30d. Credit-card overpayments (positive card
  /// balance) count towards spendable funds instead of vanishing.
  int safeToSpend({
    required Iterable<AccountView> accounts,
    required Iterable<LoanView> loans,
    required Iterable<RecurringRuleView> recurringRules,
    required Iterable<TxnView> txns,
    required DateTime trackingStart,
    required DateTime today,
  }) {
    final emiDue = emiDueWithin(loans, txns, trackingStart, today);
    final billsDue = recurringBillsDueWithin(recurringRules, today);
    return cashAndBank(accounts, txns) +
        totalCardPositiveCredit(accounts, txns) -
        totalCardOwed(accounts, txns) -
        emiDue -
        billsDue;
  }

  /// Balance of the Main Bank Account, or null when none is set/marked.
  int? mainBankBalance(
    Iterable<AccountView> accounts,
    Iterable<TxnView> txns,
  ) {
    final main = _accounts.mainBankAccount(accounts);
    if (main == null) return null;
    return _accounts.currentBalance(main, txns);
  }

  DateTime _dayStart(DateTime d) =>
      d.isUtc ? DateTime.utc(d.year, d.month, d.day) : DateTime(d.year, d.month, d.day);
}
