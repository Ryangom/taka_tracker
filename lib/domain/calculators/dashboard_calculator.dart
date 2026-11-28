import '../entities/entities.dart';
import 'account_calculator.dart';
import 'loan_calculator.dart';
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

  /// cashAndBank + totalSavings - cardOwed - totalEmiOutstanding
  int netPosition({
    required Iterable<AccountView> accounts,
    required Iterable<SavingsGoalView> goals,
    required Iterable<LoanView> loans,
    required Iterable<TxnView> txns,
    required DateTime trackingStart,
  }) {
    return cashAndBank(accounts, txns) +
        totalSavings(goals, txns) -
        totalCardOwed(accounts, txns) -
        totalEmiOutstanding(loans, txns, trackingStart);
  }
}
