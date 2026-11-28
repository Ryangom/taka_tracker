import '../entities/entities.dart';

/// Budget calculator for a selected month.
///
///   spent     = sum(Expense in that category and month)
///   remaining = budget - spent
///   pctUsed   = spent / budget
///   status    : '-' if spent == 0; Over if > 100%; Watch if >= 80%; else OK.
class BudgetCalculator {
  const BudgetCalculator();

  int spentFor(String category, Iterable<TxnView> monthTxns) {
    return monthTxns
        .where((t) =>
            t.type == TransactionType.expense && t.category == category,)
        .fold(0, (s, t) => s + t.amount);
  }

  int remaining(BudgetLineView line, int spentAmount) {
    final r = line.monthlyBudget - spentAmount;
    return r < 0 ? r : r; // negative is meaningful (over budget)
  }

  double pctUsed(BudgetLineView line, int spentAmount) {
    if (line.monthlyBudget <= 0) return 0;
    return spentAmount / line.monthlyBudget;
  }

  BudgetStatus status(BudgetLineView line, int spentAmount) {
    if (spentAmount == 0) return BudgetStatus.none;
    final pct = pctUsed(line, spentAmount);
    if (pct > 1.0) return BudgetStatus.over;
    if (pct >= 0.80) return BudgetStatus.watch;
    return BudgetStatus.ok;
  }
}

enum BudgetStatus {
  none, // spent = 0
  ok,
  watch, // >= 80%
  over; // > 100%

  String get label {
    switch (this) {
      case BudgetStatus.none:
        return '-';
      case BudgetStatus.ok:
        return 'OK';
      case BudgetStatus.watch:
        return 'Watch';
      case BudgetStatus.over:
        return 'Over';
    }
  }
}
