import '../entities/entities.dart';
import 'loan_calculator.dart';

/// Account balance calculator. Implements the rules from section 4 of the
/// brief, exactly:
///
///   moneyIn(account)  = sum(Income, accountFrom = account)
///                     + sum(SavingsWithdrawal, accountFrom = account)
///                     + sum(Transfer, accountTo = account)
///   moneyOut(account) = sum(Expense, accountFrom = account)
///                     + sum(DebtPayment, accountFrom = account)
///                     + sum(SavingsDeposit, accountFrom = account)
///                     + sum(Transfer, accountFrom = account)
///   currentBalance    = openingBalance + moneyIn - moneyOut
///   Credit card owed  = max(0, -balance) for CreditCard accounts.
class AccountCalculator {
  const AccountCalculator();

  int moneyIn(String account, Iterable<TxnView> txns) {
    return txns.fold(0, (sum, t) {
      if (t.type == TransactionType.income && t.accountFrom == account) {
        return sum + t.amount;
      }
      if (t.type == TransactionType.savingsWithdrawal &&
          t.accountFrom == account) {
        return sum + t.amount;
      }
      if (t.type == TransactionType.transfer && t.accountTo == account) {
        return sum + t.amount;
      }
      return sum;
    });
  }

  int moneyOut(String account, Iterable<TxnView> txns) {
    return txns.fold(0, (sum, t) {
      if (t.type == TransactionType.expense && t.accountFrom == account) {
        return sum + t.amount;
      }
      if (t.type == TransactionType.debtPayment && t.accountFrom == account) {
        return sum + t.amount;
      }
      if (t.type == TransactionType.savingsDeposit &&
          t.accountFrom == account) {
        return sum + t.amount;
      }
      if (t.type == TransactionType.transfer && t.accountFrom == account) {
        return sum + t.amount;
      }
      return sum;
    });
  }

  int currentBalance(AccountView account, Iterable<TxnView> txns) {
    return account.openingBalance +
        moneyIn(account.name, txns) -
        moneyOut(account.name, txns);
  }

  /// Credit card owed = max(0, -balance). Zero if balance is positive.
  int cardOwed(AccountView account, Iterable<TxnView> txns) {
    if (!account.type.isCreditCard) return 0;
    final balance = currentBalance(account, txns);
    return balance >= 0 ? 0 : -balance;
  }

  /// Cash & Bank = sum of balances of non-CreditCard accounts.
  int cashAndBank(Iterable<AccountView> accounts, Iterable<TxnView> txns) {
    return accounts
        .where((a) => !a.type.isCreditCard)
        .fold(0, (sum, a) => sum + currentBalance(a, txns));
  }

  int totalCardOwed(Iterable<AccountView> accounts, Iterable<TxnView> txns) {
    return accounts
        .where((a) => a.type.isCreditCard)
        .fold(0, (sum, a) => sum + cardOwed(a, txns));
  }

  /// Credit utilization = cardOwed / creditLimit, or null when the account is
  /// not a credit card or has no limit set.
  double? creditUtilization(AccountView account, Iterable<TxnView> txns) {
    if (!account.type.isCreditCard) return null;
    final limit = account.creditLimit;
    if (limit == null || limit <= 0) return null;
    return cardOwed(account, txns) / limit;
  }

  /// Available credit = max(0, creditLimit - cardOwed), or null when not a
  /// credit card / no limit set.
  int? availableCredit(AccountView account, Iterable<TxnView> txns) {
    if (!account.type.isCreditCard) return null;
    final limit = account.creditLimit;
    if (limit == null) return null;
    final available = limit - cardOwed(account, txns);
    return available < 0 ? 0 : available;
  }

  /// Next credit-card payment due date on/after [today], clamped to month
  /// length. Null when not a credit card or no due day set.
  DateTime? nextCardDueDate(AccountView account, DateTime today) {
    if (!account.type.isCreditCard) return null;
    final dueDay = account.dueDay;
    if (dueDay == null) return null;
    const loans = LoanCalculator();
    var candidate = _withDay(
      today.isUtc
          ? DateTime.utc(today.year, today.month, 1)
          : DateTime(today.year, today.month, 1),
      dueDay,
    );
    if (candidate.isBefore(_dayStart(today))) {
      candidate = _withDay(
        loans.addMonths(candidate, 1),
        dueDay,
      );
    }
    return candidate;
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
