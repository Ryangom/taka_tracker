import '../entities/entities.dart';
import 'dashboard_calculator.dart';
import 'monthly_calculator.dart';

/// Aggregated cash-flow metrics for a single calendar month.
class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.month,
    required this.income,
    required this.expenses,
    required this.debtPaid,
    required this.savedNet,
    required this.netCashFlow,
  });

  final DateTime month; // First day of month (UTC)
  final int income;
  final int expenses;
  final int debtPaid;
  final int savedNet;
  final int netCashFlow;
}

/// Expense breakdown slice for one category in a month.
class CategorySlice {
  const CategorySlice({
    required this.category,
    required this.amount,
    required this.share,
  });

  final String category;
  final int amount; // paisa
  final double share; // 0.0 .. 1.0
}

/// Estimated end-of-month net worth point.
class NetWorthPoint {
  const NetWorthPoint({
    required this.month,
    required this.netWorth,
  });

  final DateTime month; // First day of month (UTC)
  final int netWorth; // paisa
}

/// Pure analytics calculator powering the Reports & Charts screen.
/// Transfers are excluded from income/expense/category totals.
class ReportCalculator {
  const ReportCalculator();

  final MonthlyCalculator _monthly = const MonthlyCalculator();
  final DashboardCalculator _dashboard = const DashboardCalculator();

  /// Computes a chronological list of [months] ending at [endMonth] inclusive.
  List<MonthlyTrendPoint> monthlyTrend(
    Iterable<TxnView> txns,
    DateTime endMonth, {
    int months = 6,
  }) {
    final count = months < 1 ? 1 : months;
    final list = txns.toList();
    final result = <MonthlyTrendPoint>[];
    for (var i = count - 1; i >= 0; i--) {
      final month = _shiftMonth(endMonth, -i);
      final monthTxns = _inMonth(list, month);
      result.add(
        MonthlyTrendPoint(
          month: month,
          income: _monthly.income(monthTxns),
          expenses: _monthly.expenses(monthTxns),
          debtPaid: _monthly.debtPaid(monthTxns),
          savedNet: _monthly.savedNet(monthTxns),
          netCashFlow: _monthly.netCashFlow(monthTxns),
        ),
      );
    }
    return result;
  }

  /// Groups expenses in [monthTxns] by category, sorted descending by amount.
  /// Non-expense transactions (including transfers) are ignored.
  List<CategorySlice> categoryBreakdown(Iterable<TxnView> monthTxns) {
    final totals = <String, int>{};
    var grandTotal = 0;
    for (final t in monthTxns) {
      if (t.type != TransactionType.expense) continue;
      totals[t.category] = (totals[t.category] ?? 0) + t.amount;
      grandTotal += t.amount;
    }
    if (grandTotal <= 0) return const [];

    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries
        .map(
          (e) => CategorySlice(
            category: e.key,
            amount: e.value,
            share: e.value / grandTotal,
          ),
        )
        .toList();
  }

  /// Computes end-of-month net worth for each of the [months] ending at
  /// [endMonth] by evaluating [DashboardCalculator.netPosition] using only
  /// transactions up through the end of each month.
  List<NetWorthPoint> netWorthTrend({
    required Iterable<AccountView> accounts,
    required Iterable<SavingsGoalView> goals,
    required Iterable<LoanView> loans,
    required Iterable<TxnView> txns,
    required DateTime trackingStart,
    required DateTime endMonth,
    int months = 6,
  }) {
    final count = months < 1 ? 1 : months;
    final allTxns = txns.toList();
    final result = <NetWorthPoint>[];
    for (var i = count - 1; i >= 0; i--) {
      final month = _shiftMonth(endMonth, -i);
      final nextMonthStart = _shiftMonth(month, 1);
      final txnsThroughMonth = allTxns
          .where((t) => t.date.toUtc().isBefore(nextMonthStart))
          .toList();
      final nw = _dashboard.netPosition(
        accounts: accounts,
        goals: goals,
        loans: loans,
        txns: txnsThroughMonth,
        trackingStart: trackingStart,
      );
      result.add(NetWorthPoint(month: month, netWorth: nw));
    }
    return result;
  }

  /// Returns active transactions falling inside calendar month [month].
  List<TxnView> txnsInMonth(Iterable<TxnView> txns, DateTime month) =>
      _inMonth(txns, month);

  List<TxnView> _inMonth(Iterable<TxnView> txns, DateTime month) {
    final start = DateTime.utc(month.year, month.month, 1);
    final end = _shiftMonth(start, 1);
    return txns
        .where(
          (t) =>
              !t.date.toUtc().isBefore(start) && t.date.toUtc().isBefore(end),
        )
        .toList();
  }

  DateTime _shiftMonth(DateTime base, int delta) {
    final total = base.year * 12 + (base.month - 1) + delta;
    final year = total ~/ 12;
    final month = (total % 12) + 1;
    return DateTime.utc(year, month, 1);
  }
}
