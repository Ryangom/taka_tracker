import '../entities/entities.dart';

/// Hard errors (block save) and warnings (show but allow) returned by
/// [TxnValidator].
typedef TxnValidationResult = ({List<String> errors, List<String> warnings});

/// Pure validation rules from section 4. Returns a list of issues
/// (empty list = valid). Warnings are returned separately so the UI can
/// show them without blocking save.
class TxnValidator {
  const TxnValidator();

  /// Returns hard errors (block save) and warnings (show but allow).
  TxnValidationResult validate({
    required int amount,
    required TransactionType type,
    required String accountFrom,
    required String? accountTo,
    required String? linkedTo,
    required Iterable<String> loanNames,
    required Iterable<String> savingsGoalNames,
    required Iterable<String> accountNames,
  }) {
    final errors = <String>[];
    final warnings = <String>[];

    if (amount <= 0) {
      errors.add('Amount must be greater than zero.');
    }
    if (!accountNames.contains(accountFrom)) {
      errors.add('From account does not exist.');
    }
    if (type == TransactionType.transfer) {
      if (accountTo == null || accountTo.isEmpty) {
        errors.add('Transfer requires a destination account.');
      } else if (accountTo == accountFrom) {
        errors.add('Transfer source and destination must differ.');
      } else if (!accountNames.contains(accountTo)) {
        errors.add('Destination account does not exist.');
      }
    }
    if (type == TransactionType.debtPayment) {
      if (linkedTo == null ||
          linkedTo.isEmpty ||
          !loanNames.contains(linkedTo)) {
        errors.add('Debt payment must be linked to a loan.');
      }
    }
    if (type == TransactionType.savingsDeposit ||
        type == TransactionType.savingsWithdrawal) {
      if (linkedTo == null ||
          linkedTo.isEmpty ||
          !savingsGoalNames.contains(linkedTo)) {
        errors.add('Savings transactions must be linked to a goal.');
      }
    }

    return (errors: errors, warnings: warnings);
  }

  /// Account-aware validation: adds [AccountView]-based warnings on top of
  /// [validate]. Warnings cover debt payments / savings deposits funded from a
  /// credit card, plus hard errors for `accountTo`/`linkedTo` misuse on types
  /// that must not carry them.
  TxnValidationResult validateWithAccounts({
    required TransactionType type,
    required int amountPaisa,
    required String accountFrom,
    String? accountTo,
    String? linkedTo,
    required Iterable<AccountView> accounts,
    required Iterable<String> loanNames,
    required Iterable<String> savingsGoalNames,
  }) {
    final accountNames = accounts.map((a) => a.name).toList();
    final result = validate(
      amount: amountPaisa,
      type: type,
      accountFrom: accountFrom,
      accountTo: accountTo,
      linkedTo: linkedTo,
      loanNames: loanNames,
      savingsGoalNames: savingsGoalNames,
      accountNames: accountNames,
    );
    final errors = [...result.errors];
    final warnings = [...result.warnings];

    AccountView? byName(String name) {
      for (final a in accounts) {
        if (a.name == name) return a;
      }
      return null;
    }

    final from = byName(accountFrom);
    if ((type == TransactionType.debtPayment ||
            type == TransactionType.savingsDeposit) &&
        from != null &&
        from.type.isCreditCard) {
      warnings.add(
        'Paying debt or saving from a credit card is unusual — double-check '
        'the source account.',
      );
    }

    if (type != TransactionType.transfer &&
        accountTo != null &&
        accountTo.isNotEmpty) {
      errors.add('Only transfers can have a destination account.');
    }
    final allowsLoanLink = type == TransactionType.debtPayment;
    final allowsSavingsLink = type == TransactionType.savingsDeposit ||
        type == TransactionType.savingsWithdrawal;
    if (!allowsLoanLink &&
        !allowsSavingsLink &&
        linkedTo != null &&
        linkedTo.isNotEmpty) {
      errors.add('This transaction type cannot be linked to a loan or goal.');
    }

    return (errors: errors, warnings: warnings);
  }
}
