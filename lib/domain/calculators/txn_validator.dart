import '../entities/entities.dart';

/// Pure validation rules from section 4. Returns a list of issues
/// (empty list = valid). Warnings are returned separately so the UI can
/// show them without blocking save.
class TxnValidator {
  const TxnValidator();

  /// Returns hard errors (block save) and warnings (show but allow).
  ({List<String> errors, List<String> warnings}) validate({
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
}
