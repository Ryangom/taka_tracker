import '../entities/entities.dart';
import 'loan_calculator.dart';

/// Recurring bills & salary date math.
///
/// - [nextOccurrence] advances a rule's `nextDueDate` past [from], clamping
///   the day-of-month to the target month length (31 → 28/29 Feb) via
///   [LoanCalculator.addMonths].
/// - [dueRules] returns rules whose next occurrence is on/before [today].
/// - [upcomingBillsAmount] sums expense rules due within a window (used by
///   `safeToSpend`).
class RecurringCalculator {
  const RecurringCalculator();

  final LoanCalculator _loans = const LoanCalculator();

  /// The next occurrence strictly after [from]. For monthly/yearly rules the
  /// day is taken from [RecurringRuleView.dayOfMonth] (clamped) or the current
  /// due date's day.
  DateTime nextOccurrence(RecurringRuleView rule, DateTime from) {
    var due = rule.nextDueDate;
    final limit = _dayStart(from);
    switch (rule.frequency) {
      case RecurringFrequency.weekly:
        while (!_dayStart(due).isAfter(limit)) {
          due = due.add(const Duration(days: 7));
        }
      case RecurringFrequency.monthly:
        final day = rule.dayOfMonth ?? due.day;
        while (!_dayStart(due).isAfter(limit)) {
          due = _withDay(_loans.addMonths(due, 1), day);
        }
      case RecurringFrequency.yearly:
        final day = rule.dayOfMonth ?? due.day;
        while (!_dayStart(due).isAfter(limit)) {
          due = _withDay(_loans.addMonths(due, 12), day);
        }
    }
    return due;
  }

  /// Rules due now or overdue (next occurrence on/before end of [today]).
  List<RecurringRuleView> dueRules(
    Iterable<RecurringRuleView> rules,
    DateTime today,
  ) {
    final end = _dayStart(today);
    return rules.where((r) => !_dayStart(r.nextDueDate).isAfter(end)).toList();
  }

  /// Sum of expense amounts due within [windowDays] from [today] (inclusive),
  /// including overdue rules. Used to subtract upcoming bills from safe spend.
  int upcomingBillsAmount(
    Iterable<RecurringRuleView> rules,
    DateTime today, {
    int windowDays = 30,
  }) {
    final start = _dayStart(today);
    final end = start.add(Duration(days: windowDays));
    return rules.where((r) {
      if (!r.isExpense) return false;
      final due = _dayStart(r.nextDueDate);
      return !due.isAfter(end);
    }).fold(0, (sum, r) => sum + r.amount);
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