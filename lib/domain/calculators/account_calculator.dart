import '../entities/entities.dart';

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
}
