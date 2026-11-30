import '../entities/entities.dart';

/// Loan / EMI calculator. Implements section 4 of the brief exactly.
///
///   paid   = min(installmentsRemainingAtStart,
///                 count of DebtPayment where linkedTo = loan name and
///                       date >= trackingStartDate)
///            (one DebtPayment = one installment)
///   left   = max(0, installmentsRemainingAtStart - paid)
///   nextDue = left == 0 ? Cleared
///            : addMonths(firstDueDate, paid)  // clamp day to month length
///   finalDue = addMonths(firstDueDate, installmentsRemainingAtStart - 1)
///   outstanding = monthlyEmi * left
///   status: Cleared / Overdue / Due soon / On track
class LoanCalculator {
  const LoanCalculator();

  int paid(
    LoanView loan,
    Iterable<TxnView> txns,
    DateTime trackingStartDate,
  ) {
    final targetName = loan.name.trim();
    final startDay = _dayStartUtc(trackingStartDate);
    final count = txns
        .where(
          (t) =>
              t.type == TransactionType.debtPayment &&
              (t.linkedTo?.trim() ?? '') == targetName &&
              !_dayStartUtc(t.date).isBefore(startDay),
        )
        .length;
    return count < loan.installmentsRemainingAtStart
        ? count
        : loan.installmentsRemainingAtStart;
  }

  /// Total amount (in paisa) paid towards [loan] on or after [trackingStartDate].
  int totalPaidAmount(
    LoanView loan,
    Iterable<TxnView> txns,
    DateTime trackingStartDate,
  ) {
    final targetName = loan.name.trim();
    final startDay = _dayStartUtc(trackingStartDate);
    return txns
        .where(
          (t) =>
              t.type == TransactionType.debtPayment &&
              (t.linkedTo?.trim() ?? '') == targetName &&
              !_dayStartUtc(t.date).isBefore(startDay),
        )
        .fold(0, (sum, t) => sum + t.amount);
  }

  int left(int paidCount, LoanView loan) {
    final l = loan.installmentsRemainingAtStart - paidCount;
    return l < 0 ? 0 : l;
  }

  /// Returns null when loan is cleared ("Cleared" in the brief).
  DateTime? nextDue(LoanView loan, int paidCount) {
    if (paidCount >= loan.installmentsRemainingAtStart) return null;
    return addMonths(loan.firstDueDate, paidCount);
  }

  DateTime finalDue(LoanView loan) {
    if (loan.installmentsRemainingAtStart <= 1) return loan.firstDueDate;
    return addMonths(loan.firstDueDate, loan.installmentsRemainingAtStart - 1);
  }

  int outstanding(LoanView loan, int leftCount) =>
      loan.monthlyEmi * leftCount;

  LoanStatus status(DateTime? nextDueDate, DateTime today) {
    if (nextDueDate == null) return LoanStatus.cleared;
    final dueDay = _dayStartUtc(nextDueDate);
    final todayDay = _dayStartUtc(today);
    if (dueDay.isBefore(todayDay)) {
      return LoanStatus.overdue;
    }
    final diff = dueDay.difference(todayDay).inDays;
    if (diff <= 7) return LoanStatus.dueSoon;
    return LoanStatus.onTrack;
  }

  /// Add [n] months to [date], clamping the day to the month's length
  /// (e.g. 31 Jan + 1 month → 28/29 Feb). Preserves UTC-ness of input.
  DateTime addMonths(DateTime date, int n) {
    final year = date.year;
    final month = date.month - 1 + n;
    final day = date.day;
    final newYear = year + month ~/ 12;
    final newMonth = (month % 12) + 1;
    // DateTime(y, m+1, 0).day gives the last day of month m. Use UTC
    // variant when input is UTC to avoid TZ shift in the day clamp.
    final lastDayOfMonth = date.isUtc
        ? DateTime.utc(newYear, newMonth + 1, 0).day
        : DateTime(newYear, newMonth + 1, 0).day;
    final clampedDay = day > lastDayOfMonth ? lastDayOfMonth : day;
    return date.isUtc
        ? DateTime.utc(newYear, newMonth, clampedDay)
        : DateTime(newYear, newMonth, clampedDay);
  }

  /// Whole months between [from] and [to]. Negative if [to] is before [from].
  int monthsBetween(DateTime from, DateTime to) {
    return (to.year - from.year) * 12 + (to.month - from.month);
  }

  DateTime _dayStartUtc(DateTime d) {
    final u = d.toUtc();
    return DateTime.utc(u.year, u.month, u.day);
  }
}

enum LoanStatus {
  cleared,
  overdue,
  dueSoon,
  onTrack;

  String get label {
    switch (this) {
      case LoanStatus.cleared:
        return 'Cleared';
      case LoanStatus.overdue:
        return 'Overdue';
      case LoanStatus.dueSoon:
        return 'Due soon';
      case LoanStatus.onTrack:
        return 'On track';
    }
  }
}
