import '../entities/entities.dart';

/// Monthly figures calculator. Implements section 4 of the brief.
///
/// All inputs are filtered to the month in question by the caller; this
/// calculator then sums them up. Transfers NEVER count as income/expense.
class MonthlyCalculator {
  const MonthlyCalculator();

  int income(Iterable<TxnView> txns) =>
      txns
          .where((t) => t.type == TransactionType.income)
          .fold(0, (s, t) => s + t.amount);

  int expenses(Iterable<TxnView> txns) =>
      txns
          .where((t) => t.type == TransactionType.expense)
          .fold(0, (s, t) => s + t.amount);

  int debtPaid(Iterable<TxnView> txns) =>
      txns
          .where((t) => t.type == TransactionType.debtPayment)
          .fold(0, (s, t) => s + t.amount);

  int savingsDeposited(Iterable<TxnView> txns) =>
      txns
          .where((t) => t.type == TransactionType.savingsDeposit)
          .fold(0, (s, t) => s + t.amount);

  int savingsWithdrawn(Iterable<TxnView> txns) =>
      txns
          .where((t) => t.type == TransactionType.savingsWithdrawal)
          .fold(0, (s, t) => s + t.amount);

  /// Net change in savings this month.
  int savedNet(Iterable<TxnView> txns) =>
      savingsDeposited(txns) - savingsWithdrawn(txns);

  /// income - expenses - debtPaid. Transfers excluded by definition.
  int netCashFlow(Iterable<TxnView> txns) =>
      income(txns) - expenses(txns) - debtPaid(txns);

  /// What's left of cash flow after setting aside savings.
  int leftAfterSavings(Iterable<TxnView> txns) =>
      netCashFlow(txns) - savedNet(txns);

  /// savedNet / income, or 0 when income is 0. As per-mille (‰) integer
  /// for display precision; 0..1000.
  int savingsRatePerMille(Iterable<TxnView> txns) {
    final inc = income(txns);
    if (inc <= 0) return 0;
    return (savedNet(txns) * 1000) ~/ inc;
  }
}
