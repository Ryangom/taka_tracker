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
  /// not a credit card or has no positive limit set.
  double? creditUtilization(AccountView account, Iterable<TxnView> txns) {
    if (!account.type.isCreditCard) return null;
    final limit = account.creditLimit;
    if (limit == null || limit <= 0) return null;
    return cardOwed(account, txns) / limit;
  }

  /// Available credit = max(0, creditLimit - cardOwed), or null when not a
  /// credit card / no positive limit set.
  int? availableCredit(AccountView account, Iterable<TxnView> txns) {
    if (!account.type.isCreditCard) return null;
    final limit = account.creditLimit;
    if (limit == null || limit <= 0) return null;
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

  // ---- Main Bank Account resolution & canonical ordering ----

  /// Canonical display order: primary bank first, then bank, cash,
  /// mobileWallet, creditCard; ties broken by lowercase name, then id.
  List<AccountView> sortCanonical(Iterable<AccountView> accounts) {
    int groupRank(AccountView a) {
      switch (a.type) {
        case AccountType.bank:
          return a.isPrimary ? 0 : 1;
        case AccountType.cash:
          return 2;
        case AccountType.mobileWallet:
          return 3;
        case AccountType.creditCard:
          return 4;
      }
    }

    final list = accounts.toList()
      ..sort((a, b) {
        final byGroup = groupRank(a).compareTo(groupRank(b));
        if (byGroup != 0) return byGroup;
        final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        if (byName != 0) return byName;
        return a.id.compareTo(b.id);
      });
    return list;
  }

  /// The explicit Main Bank Account: the active bank account with
  /// [AccountView.isPrimary] set. Null when none is marked primary.
  AccountView? mainBankAccount(Iterable<AccountView> accounts) {
    for (final a in accounts) {
      if (a.isPrimary && a.type == AccountType.bank) return a;
    }
    return null;
  }

  /// The Main Bank Account when set, otherwise the first active bank account
  /// in canonical order. Null when there are no bank accounts.
  AccountView? resolveMainBankOrFallback(Iterable<AccountView> accounts) {
    return mainBankAccount(accounts) ??
        sortCanonical(
          accounts.where((a) => a.type == AccountType.bank),
        ).firstOrNull;
  }

  /// Safe default source account for a new [TransactionType].
  ///
  /// Never defaults to a credit card. Preference order:
  /// - income, debtPayment, savingsDeposit, savingsWithdrawal, transfer:
  ///   main bank → first active bank → first active non-credit-card → null.
  /// - expense: first active cash/mobileWallet → main bank → first active
  ///   bank → first active account.
  AccountView? defaultAccountFor(
    TransactionType type,
    Iterable<AccountView> accounts,
  ) {
    final sorted = sortCanonical(accounts);
    final main = mainBankAccount(sorted);
    final banks = sorted.where((a) => a.type == AccountType.bank);
    final liquid = sorted.where((a) => !a.type.isCreditCard);

    switch (type) {
      case TransactionType.income:
      case TransactionType.debtPayment:
      case TransactionType.savingsDeposit:
      case TransactionType.savingsWithdrawal:
      case TransactionType.transfer:
        return main ?? banks.firstOrNull ?? liquid.firstOrNull;
      case TransactionType.expense:
        final cashLike = sorted.where(
          (a) =>
              a.type == AccountType.cash ||
              a.type == AccountType.mobileWallet,
        );
        return cashLike.firstOrNull ?? main ?? banks.firstOrNull ?? sorted.firstOrNull;
    }
  }

  /// Single-pass computation of every account's derived metrics in O(A + T).
  /// Matches the individual calculator outputs exactly. Transactions
  /// reference accounts by name, so name collisions among active accounts
  /// would merge their flows (the DAO layer prevents duplicates).
  Map<String, AccountComputed> computeAll(
    Iterable<AccountView> accounts,
    Iterable<TxnView> txns,
  ) {
    final byName = <String, AccountView>{
      for (final a in accounts) a.name: a,
    };
    final moneyIn = {
      for (final a in accounts) a.id: 0,
    };
    final moneyOut = {
      for (final a in accounts) a.id: 0,
    };

    for (final t in txns) {
      final from = byName[t.accountFrom];
      final to = byName[t.accountTo];
      switch (t.type) {
        case TransactionType.income:
        case TransactionType.savingsWithdrawal:
          if (from != null) moneyIn[from.id] = moneyIn[from.id]! + t.amount;
        case TransactionType.expense:
        case TransactionType.debtPayment:
        case TransactionType.savingsDeposit:
          if (from != null) moneyOut[from.id] = moneyOut[from.id]! + t.amount;
        case TransactionType.transfer:
          if (from != null) moneyOut[from.id] = moneyOut[from.id]! + t.amount;
          if (to != null) moneyIn[to.id] = moneyIn[to.id]! + t.amount;
      }
    }

    return {
      for (final a in accounts)
        a.id: _computeOne(a, moneyIn[a.id]!, moneyOut[a.id]!),
    };
  }

  AccountComputed _computeOne(AccountView account, int moneyIn, int moneyOut) {
    final balance = account.openingBalance + moneyIn - moneyOut;
    var cardOwed = 0;
    double? utilization;
    int? availableCredit;
    if (account.type.isCreditCard) {
      cardOwed = balance >= 0 ? 0 : -balance;
      final limit = account.creditLimit;
      if (limit != null && limit > 0) {
        utilization = cardOwed / limit;
        final available = limit - cardOwed;
        availableCredit = available < 0 ? 0 : available;
      }
    }
    return AccountComputed(
      moneyIn: moneyIn,
      moneyOut: moneyOut,
      balance: balance,
      cardOwed: cardOwed,
      utilization: utilization,
      availableCredit: availableCredit,
    );
  }
}

/// Derived per-account metrics produced by [AccountCalculator.computeAll].
class AccountComputed {
  const AccountComputed({
    required this.moneyIn,
    required this.moneyOut,
    required this.balance,
    required this.cardOwed,
    required this.utilization,
    required this.availableCredit,
  });

  final int moneyIn;
  final int moneyOut;
  final int balance;
  final int cardOwed;
  final double? utilization;
  final int? availableCredit;
}
