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
  /// including every overdue occurrence and all occurrences falling on/before
  /// `today + windowDays`. Used to subtract upcoming bills from safe spend.
  ///
  /// Each rule is advanced from its `nextDueDate` by its frequency. Iteration
  /// is capped at [maxOccurrences] per rule so an ancient `nextDueDate` can
  /// never loop forever.
  int upcomingBillsAmount(
    Iterable<RecurringRuleView> rules,
    DateTime today, {
    int windowDays = 30,
    int maxOccurrences = 60,
  }) {
    final end = _dayStart(today).add(Duration(days: windowDays));
    var total = 0;
    for (final r in rules) {
      if (!r.isExpense) continue;
      var due = _dayStart(r.nextDueDate);
      final day = r.dayOfMonth ?? due.day;
      var iterations = 0;
      while (!due.isAfter(end) && iterations < maxOccurrences) {
        total += r.amount;
        iterations++;
        switch (r.frequency) {
          case RecurringFrequency.weekly:
            due = due.add(const Duration(days: 7));
          case RecurringFrequency.monthly:
            due = _withDay(_loans.addMonths(due, 1), day);
          case RecurringFrequency.yearly:
            due = _withDay(_loans.addMonths(due, 12), day);
        }
      }
    }
    return total;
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