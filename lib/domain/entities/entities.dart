// Domain entities used by the pure calculators. These are deliberately
// decoupled from drift's generated row classes so the calculators can be
// unit-tested without a database.

/// Returns a signed paisa value and display config for a transaction type.
///
/// - `income`, `savingsWithdrawal` → positive (green, showSign: true, colorizeBySign: true)
/// - `expense`, `debtPayment`, `savingsDeposit` → negative (red/amber, showSign: true, colorizeBySign: true)
/// - `balanceAdjustmentIn` → positive, `balanceAdjustmentOut` → negative
/// - `transfer` → unsigned (neutral/teal, showSign: false, colorizeBySign: false)
({int signedPaisa, bool showSign, bool colorizeBySign}) signedAmountForType(
  TransactionType type,
  int amount, {
  bool transferUnsigned = true,
}) {
  switch (type) {
    case TransactionType.income:
    case TransactionType.savingsWithdrawal:
    case TransactionType.balanceAdjustmentIn:
      return (signedPaisa: amount, showSign: true, colorizeBySign: true);
    case TransactionType.expense:
    case TransactionType.debtPayment:
    case TransactionType.savingsDeposit:
    case TransactionType.balanceAdjustmentOut:
      return (signedPaisa: -amount, showSign: true, colorizeBySign: true);
    case TransactionType.transfer:
      return (
        signedPaisa: transferUnsigned ? amount : -amount,
        showSign: false,
        colorizeBySign: false
      );
  }
}

/// Transaction type enum. The string value (`name`) is what gets stored
/// in the DB and in the Excel file — stable across renames.
enum TransactionType {
  income,
  expense,
  debtPayment,
  transfer,
  savingsDeposit,
  savingsWithdrawal,

  /// Hands-off balance reconciliation that increases the account balance
  /// without counting as income.
  balanceAdjustmentIn,

  /// Hands-off balance reconciliation that decreases the account balance
  /// without counting as an expense.
  balanceAdjustmentOut;

  bool get isBalanceAdjustment =>
      this == TransactionType.balanceAdjustmentIn ||
      this == TransactionType.balanceAdjustmentOut;

  static TransactionType fromName(String s) {
    final normalized = s.toLowerCase();
    return TransactionType.values.firstWhere(
      (t) => t.name.toLowerCase() == normalized,
      orElse: () => TransactionType.expense,
    );
  }
}

enum AccountType {
  cash,
  bank,
  mobileWallet,
  creditCard;

  static AccountType fromName(String s) {
    final normalized = s.toLowerCase();
    return AccountType.values.firstWhere(
      (t) => t.name.toLowerCase() == normalized,
      orElse: () => AccountType.cash,
    );
  }

  bool get isCreditCard => this == AccountType.creditCard;
}

class TxnView {
  const TxnView({
    required this.id,
    required this.date,
    required this.type,
    required this.category,
    required this.accountFrom,
    required this.amount,
    this.description = '',
    this.accountTo,
    this.accountFromId,
    this.accountToId,
    this.linkedTo,
    this.notes,
  });

  final String id;
  final DateTime date;
  final TransactionType type;
  final String category;
  final String accountFrom;
  final int amount; // paisa, always > 0
  final String description;
  final String? accountTo;
  final String? accountFromId;
  final String? accountToId;
  final String? linkedTo;
  final String? notes;
}

class AccountView {
  const AccountView({
    required this.id,
    required this.name,
    required this.type,
    required this.openingBalance,
    this.creditLimit,
    this.billingDay,
    this.dueDay,
    this.isPrimary = false,
    this.isArchived = false,
    this.includeInNetWorth = true,
    this.notes,
  });

  final String id;
  final String name;
  final AccountType type;
  final int openingBalance; // paisa; credit card owed → negative
  final int? creditLimit; // paisa; credit cards only
  final int? billingDay; // 1–31; credit cards only
  final int? dueDay; // 1–31; credit cards only

  /// Whether this is the user's Main Bank Account (active bank only).
  final bool isPrimary;

  /// Non-destructive archive flag: hidden from pickers while preserving history.
  final bool isArchived;

  /// Whether this account's balance counts toward Net Position / Safe to Spend.
  final bool includeInNetWorth;

  /// Free-form user notes about the account.
  final String? notes;
}

/// Category kind: which transaction types a category applies to.
enum CategoryKind {
  expense,
  income,
  both;

  static CategoryKind fromName(String s) {
    final normalized = s.toLowerCase();
    return CategoryKind.values.firstWhere(
      (k) => k.name.toLowerCase() == normalized,
      orElse: () => CategoryKind.expense,
    );
  }

  /// Whether this category is selectable for the given transaction type.
  bool accepts(TransactionType type) {
    switch (this) {
      case CategoryKind.expense:
        return type == TransactionType.expense;
      case CategoryKind.income:
        return type == TransactionType.income;
      case CategoryKind.both:
        return type == TransactionType.expense ||
            type == TransactionType.income;
    }
  }
}

class CategoryView {
  const CategoryView({
    required this.id,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorValue,
    required this.sortOrder,
    required this.isSystem,
  });

  final String id;
  final String name;
  final CategoryKind kind;
  final String iconKey;
  final int colorValue;
  final int sortOrder;
  final bool isSystem;
}

/// Frequency of a recurring rule.
enum RecurringFrequency {
  weekly,
  monthly,
  yearly;

  static RecurringFrequency fromName(String s) {
    final normalized = s.toLowerCase();
    return RecurringFrequency.values.firstWhere(
      (f) => f.name.toLowerCase() == normalized,
      orElse: () => RecurringFrequency.monthly,
    );
  }

  String get label {
    switch (this) {
      case RecurringFrequency.weekly:
        return 'Weekly';
      case RecurringFrequency.monthly:
        return 'Monthly';
      case RecurringFrequency.yearly:
        return 'Yearly';
    }
  }
}

class RecurringRuleView {
  const RecurringRuleView({
    required this.id,
    required this.title,
    required this.type,
    required this.category,
    required this.accountFrom,
    this.accountFromId,
    required this.amount,
    required this.frequency,
    required this.nextDueDate,
    this.dayOfMonth,
    this.autoLog = false,
    this.notes,
  });

  final String id;
  final String title;
  final TransactionType type; // expense | income
  final String category;
  final String accountFrom;
  final String? accountFromId;
  final int amount; // paisa
  final RecurringFrequency frequency;
  final int? dayOfMonth; // 1–31
  final DateTime nextDueDate;
  final bool autoLog;
  final String? notes;

  bool get isExpense => type == TransactionType.expense;
  bool get isIncome => type == TransactionType.income;
}

/// Direction of an informal IOU ("Pabo / Dibo").
enum IouDirection {
  /// I gave money — owed to me (পাবো).
  pabo,

  /// I borrowed money — I owe (দিবো).
  dibo;

  static IouDirection fromName(String s) {
    return s.toLowerCase() == 'dibo' ? IouDirection.dibo : IouDirection.pabo;
  }
}

class IouPaymentView {
  const IouPaymentView({
    required this.id,
    required this.iouId,
    required this.amount,
    required this.paidDate,
    this.notes,
  });

  final String id;
  final String iouId;
  final int amount; // paisa, always > 0
  final DateTime paidDate;
  final String? notes;
}

class IouView {
  const IouView({
    required this.id,
    required this.direction,
    required this.personName,
    required this.amount,
    required this.givenDate,
    this.dueDate,
    this.isPaid = false,
    this.paidDate,
    this.notes,
    this.payments = const <IouPaymentView>[],
  });

  final String id;
  final IouDirection direction;
  final String personName;
  final int amount; // paisa, always > 0
  final DateTime givenDate;
  final DateTime? dueDate;
  final bool isPaid;
  final DateTime? paidDate;
  final String? notes;
  final List<IouPaymentView> payments;

  bool get isPabo => direction == IouDirection.pabo;
  bool get isDibo => direction == IouDirection.dibo;

  int get recordedPaidAmount => payments.fold(0, (sum, p) => sum + p.amount);

  int get paidAmount => isPaid
      ? (recordedPaidAmount > amount ? recordedPaidAmount : amount)
      : (recordedPaidAmount > amount ? amount : recordedPaidAmount);

  int get remainingAmount => isPaid
      ? 0
      : (amount - recordedPaidAmount > 0 ? amount - recordedPaidAmount : 0);

  bool get isPartiallyPaid =>
      !isPaid && recordedPaidAmount > 0 && remainingAmount > 0;

  double get paidProgress => amount <= 0
      ? (isPaid ? 1.0 : 0.0)
      : (paidAmount / amount).clamp(0.0, 1.0);
}

class LoanView {
  const LoanView({
    required this.id,
    required this.name,
    this.type = 'EMI',
    required this.monthlyEmi,
    required this.firstDueDate,
    required this.installmentsRemainingAtStart,
    this.notes,
  });

  final String id;
  final String name;
  final String type;
  final int monthlyEmi; // paisa
  final DateTime firstDueDate; // next due at tracking start
  final int installmentsRemainingAtStart;
  final String? notes;
}

class SavingsGoalView {
  const SavingsGoalView({
    required this.id,
    required this.name,
    required this.target,
    required this.openingSaved,
    required this.targetDate,
  });

  final String id;
  final String name;
  final int target; // paisa
  final int openingSaved; // paisa
  final DateTime targetDate;
}

class BudgetLineView {
  const BudgetLineView({
    required this.id,
    required this.category,
    required this.monthlyBudget,
  });

  final String id;
  final String category;
  final int monthlyBudget; // paisa
}

/// Priority of a task. [TodoPriority.low] tasks sort after [TodoPriority.medium],
/// and [TodoPriority.high] tasks sort before [TodoPriority.medium].
enum TodoPriority {
  low,
  medium,
  high;

  static TodoPriority fromName(String s) {
    switch (s.toLowerCase()) {
      case 'high':
        return TodoPriority.high;
      case 'low':
        return TodoPriority.low;
      default:
        return TodoPriority.medium;
    }
  }
}

/// A task in the personal To-Do list. Tasks are independent of money.
class TodoTaskView {
  const TodoTaskView({
    required this.id,
    required this.title,
    this.notes,
    this.dueDate,
    this.dueTimeMinutes,
    this.priority = TodoPriority.medium,
    this.isDone = false,
    this.completedAt,
    this.sortOrder = 0,
  });

  final String id;
  final String title;
  final String? notes;
  final DateTime? dueDate;      // Calendar date (year, month, day) of the due day
  final int? dueTimeMinutes;    // 0–1439; minute of day on [dueDate] (local wall-clock)
  final TodoPriority priority;
  final bool isDone;
  final DateTime? completedAt;
  final int sortOrder;

  /// Exact due instant (date + time) as local wall-clock [DateTime].
  /// When [dueDate] is set but [dueTimeMinutes] is null, returns midnight (00:00) of that day.
  /// Never shifts by UTC offset — safe for formatting and local comparison.
  DateTime? get dueAt {
    if (dueDate == null) return null;
    final d = dueDate!;
    final minute = dueTimeMinutes ?? 0;
    final h = minute ~/ 60;
    final m = minute % 60;
    return DateTime(d.year, d.month, d.day, h, m);
  }
}

/// Computed bucket for a single task relative to [now] (local wall-clock).
enum TodoBucket {
  overdue,
  today,
  tomorrow,
  thisWeek,
  later,
  noDate,
}

/// Holds summary counts for the todo header.
class TodoSummary {
  const TodoSummary({
    required this.openCount,
    required this.doneCount,
    required this.overdueCount,
    required this.dueTodayCount,
  });

  final int openCount;
  final int doneCount;
  final int overdueCount;
  final int dueTodayCount;

  int get completedCount => doneCount;
}

class AppSettings {
  const AppSettings({
    required this.trackingStartDate,
    required this.firstMonthShown,
    this.currency = 'BDT',
    this.numberGrouping = 'en_IN',
    this.emiReminderLeadDays = 3,
  });

  final DateTime trackingStartDate;
  final DateTime firstMonthShown;
  final String currency;
  final String numberGrouping;
  final int emiReminderLeadDays;
}
