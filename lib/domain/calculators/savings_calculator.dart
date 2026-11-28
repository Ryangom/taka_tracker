import '../entities/entities.dart';
import 'loan_calculator.dart';

/// Savings goal calculator.
///
///   saved     = openingSaved + deposits(linkedTo goal)
///                          - withdrawals(linkedTo goal)
///   progress  = target > 0 ? min(1, saved/target) : 0
///   remaining = max(0, target - saved)
///   neededPerMonth = remaining == 0 ? 0
///                   : remaining / max(1, monthsBetween(today, targetDate))
class SavingsCalculator {
  const SavingsCalculator();

  int saved(SavingsGoalView goal, Iterable<TxnView> txns) {
    final deposits = txns
        .where(
          (t) =>
              t.type == TransactionType.savingsDeposit &&
              t.linkedTo == goal.name,
        )
        .fold(0, (s, t) => s + t.amount);
    final withdrawals = txns
        .where(
          (t) =>
              t.type == TransactionType.savingsWithdrawal &&
              t.linkedTo == goal.name,
        )
        .fold(0, (s, t) => s + t.amount);
    return goal.openingSaved + deposits - withdrawals;
  }

  double progress(SavingsGoalView goal, int savedAmount) {
    if (goal.target <= 0) return 0;
    final p = savedAmount / goal.target;
    return p < 0 ? 0 : (p > 1 ? 1 : p);
  }

  int remaining(SavingsGoalView goal, int savedAmount) {
    final r = goal.target - savedAmount;
    return r < 0 ? 0 : r;
  }

  /// Monthly contribution needed to hit the target by [targetDate].
  /// Returns 0 when goal already complete.
  int neededPerMonth(SavingsGoalView goal, int savedAmount, DateTime today) {
    final r = remaining(goal, savedAmount);
    if (r == 0) return 0;
    final months = const LoanCalculator().monthsBetween(today, goal.targetDate);
    final divisor = months < 1 ? 1 : months;
    return (r / divisor).ceil();
  }
}
