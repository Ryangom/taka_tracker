// Domain entities used by the pure calculators. These are deliberately
// decoupled from drift's generated row classes so the calculators can be
// unit-tested without a database.

/// Transaction type enum. The string value (`name`) is what gets stored
/// in the DB and in the Excel file — stable across renames.
enum TransactionType {
  income,
  expense,
  debtPayment,
  transfer,
  savingsDeposit,
  savingsWithdrawal;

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
  final String? linkedTo;
  final String? notes;
}

class AccountView {
  const AccountView({
    required this.id,
    required this.name,
    required this.type,
    required this.openingBalance,
  });

  final String id;
  final String name;
  final AccountType type;
  final int openingBalance; // paisa; credit card owed → negative
}

class LoanView {
  const LoanView({
    required this.id,
    required this.name,
    required this.monthlyEmi,
    required this.firstDueDate,
    required this.installmentsRemainingAtStart,
  });

  final String id;
  final String name;
  final int monthlyEmi; // paisa
  final DateTime firstDueDate; // next due at tracking start
  final int installmentsRemainingAtStart;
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
