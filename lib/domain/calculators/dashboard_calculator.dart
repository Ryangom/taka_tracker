import '../entities/entities.dart';
import 'account_calculator.dart';
import 'loan_calculator.dart';
import 'recurring_calculator.dart';
import 'savings_calculator.dart';

/// A single contributor line item in a [DashboardBreakdown] section.
class BreakdownLineItem {
  const BreakdownLineItem({
    required this.label,
    required this.amount,
    this.subtitle,
  });

  final String label;
  final int amount; // paisa
  final String? subtitle;
}

/// Complete, reconciled breakdown of both Net Position and Safe to Spend
/// computed from a single snapshot of domain entities.
class DashboardBreakdown {
  const DashboardBreakdown({
    required this.cashAndBank,
    required this.cardPositiveCredit,
    required this.totalSavings,
    required this.cardOwed,
    required this.emiOutstanding,
    required this.netPosition,
    required this.emiDue30d,
    required this.recurringBillsDue30d,
    required this.safeToSpend,
    required this.emiDueItems,
    required this.recurringDueItems,
  });

  final int cashAndBank;
  final int cardPositiveCredit;
  final int totalSavings;
  final int cardOwed;
  final int emiOutstanding;
  final int netPosition;
  final int emiDue30d;
  final int recurringBillsDue30d;
  final int safeToSpend;
  final List<BreakdownLineItem> emiDueItems;
  final List<BreakdownLineItem> recurringDueItems;
}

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
    return loans.fold(
      0,
      (sum, loan) => sum + _emiDueForLoan(loan, txns, trackingStart, end).amount,
    );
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

  /// Full itemized breakdown for both Net Position and Safe to Spend over
  /// [windowDays], matching [netPosition] and [safeToSpend] exactly.
  DashboardBreakdown breakdown({
    required Iterable<AccountView> accounts,
    required Iterable<SavingsGoalView> goals,
    required Iterable<LoanView> loans,
    required Iterable<RecurringRuleView> recurringRules,
    required Iterable<TxnView> txns,
    required DateTime trackingStart,
    required DateTime today,
    int windowDays = 30,
  }) {
    final cash = cashAndBank(accounts, txns);
    final cardCredit = totalCardPositiveCredit(accounts, txns);
    final savings = totalSavings(goals, txns);
    final owed = totalCardOwed(accounts, txns);
    final emiTotal = totalEmiOutstanding(loans, txns, trackingStart);
    final net = cash + cardCredit + savings - owed - emiTotal;

    final end = _dayStart(today).add(Duration(days: windowDays));

    var emiDue = 0;
    final emiDueItems = <BreakdownLineItem>[];
    for (final loan in loans) {
      final result = _emiDueForLoan(loan, txns, trackingStart, end);
      if (result.count > 0) {
        emiDue += result.amount;
        emiDueItems.add(
          BreakdownLineItem(
            label: loan.name,
            amount: result.amount,
            subtitle:
                result.count > 1 ? '${result.count} installments' : null,
          ),
        );
      }
    }

    var recurringDue = 0;
    final recurringDueItems = <BreakdownLineItem>[];
    for (final rule in recurringRules) {
      if (!rule.isExpense) continue;
      final result = _recurringDueForRule(rule, end);
      if (result.count > 0) {
        recurringDue += result.amount;
        recurringDueItems.add(
          BreakdownLineItem(
            label: rule.title,
            amount: result.amount,
            subtitle: result.count > 1 ? '${result.count}x' : null,
          ),
        );
      }
    }

    final safe = cash + cardCredit - owed - emiDue - recurringDue;

    return DashboardBreakdown(
      cashAndBank: cash,
      cardPositiveCredit: cardCredit,
      totalSavings: savings,
      cardOwed: owed,
      emiOutstanding: emiTotal,
      netPosition: net,
      emiDue30d: emiDue,
      recurringBillsDue30d: recurringDue,
      safeToSpend: safe,
      emiDueItems: List.unmodifiable(emiDueItems),
      recurringDueItems: List.unmodifiable(recurringDueItems),
    );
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

  ({int amount, int count}) _emiDueForLoan(
    LoanView loan,
    Iterable<TxnView> txns,
    DateTime trackingStart,
    DateTime end,
  ) {
    final paid = _loans.paid(loan, txns, trackingStart);
    final left = _loans.left(paid, loan);
    if (left == 0) return (amount: 0, count: 0);
    var due = 0;
    var count = 0;
    for (var i = 0; i < left; i++) {
      final installmentDue =
          _dayStart(_loans.addMonths(loan.firstDueDate, paid + i));
      if (installmentDue.isAfter(end)) break;
      due += loan.monthlyEmi;
      count++;
    }
    return (amount: due, count: count);
  }

  ({int amount, int count}) _recurringDueForRule(
    RecurringRuleView rule,
    DateTime end, {
    int maxOccurrences = 60,
  }) {
    var due = _dayStart(rule.nextDueDate);
    final day = rule.dayOfMonth ?? due.day;
    var count = 0;
    var total = 0;
    while (!due.isAfter(end) && count < maxOccurrences) {
      total += rule.amount;
      count++;
      switch (rule.frequency) {
        case RecurringFrequency.weekly:
          due = due.add(const Duration(days: 7));
        case RecurringFrequency.monthly:
          due = _withDay(_loans.addMonths(due, 1), day);
        case RecurringFrequency.yearly:
          due = _withDay(_loans.addMonths(due, 12), day);
      }
    }
    return (amount: total, count: count);
  }

  DateTime _withDay(DateTime date, int day) {
    final lastDay = date.isUtc
        ? DateTime.utc(date.year, date.month + 1, 0).day
        : DateTime(date.year, date.month + 1, 0).day;
    final clamped = day > lastDay ? lastDay : day;
    return date.isUtc
        ? DateTime.utc(date.year, date.month, clamped)
        : DateTime(date.year, date.month, clamped);
  }

  DateTime _dayStart(DateTime d) =>
      d.isUtc ? DateTime.utc(d.year, d.month, d.day) : DateTime(d.year, d.month, d.day);
}
