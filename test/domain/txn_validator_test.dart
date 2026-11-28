import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/domain/calculators/txn_validator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

void main() {
  const validator = TxnValidator();
  const accounts = ['Cash', 'Bank Account', 'bKash Wallet', 'DBBL Gold'];
  const loans = ['Meghna', 'bKash'];
  const goals = ['Emergency Fund'];

  test('amount <= 0 is a hard error', () {
    final r = validator.validate(
      amount: 0,
      type: TransactionType.expense,
      accountFrom: 'Cash',
      accountTo: null,
      linkedTo: null,
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors, contains('Amount must be greater than zero.'));
  });

  test('Transfer with same source/destination is a hard error', () {
    final r = validator.validate(
      amount: 1000,
      type: TransactionType.transfer,
      accountFrom: 'Cash',
      accountTo: 'Cash',
      linkedTo: null,
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors,
        contains('Transfer source and destination must differ.'),);
  });

  test('Transfer requires a destination account', () {
    final r = validator.validate(
      amount: 1000,
      type: TransactionType.transfer,
      accountFrom: 'Cash',
      accountTo: null,
      linkedTo: null,
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors, contains('Transfer requires a destination account.'));
  });

  test('DebtPayment requires a known loan', () {
    final r = validator.validate(
      amount: 800000,
      type: TransactionType.debtPayment,
      accountFrom: 'Cash',
      accountTo: null,
      linkedTo: 'Unknown Loan',
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors, contains('Debt payment must be linked to a loan.'));
  });

  test('DebtPayment with a valid loan passes', () {
    final r = validator.validate(
      amount: 800000,
      type: TransactionType.debtPayment,
      accountFrom: 'Cash',
      accountTo: null,
      linkedTo: 'Meghna',
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors, isEmpty);
  });

  test('SavingsDeposit requires a known goal', () {
    final r = validator.validate(
      amount: 50000,
      type: TransactionType.savingsDeposit,
      accountFrom: 'Cash',
      accountTo: null,
      linkedTo: 'Nonexistent Goal',
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors,
        contains('Savings transactions must be linked to a goal.'),);
  });

  test('SavingsDeposit with valid goal passes', () {
    final r = validator.validate(
      amount: 50000,
      type: TransactionType.savingsDeposit,
      accountFrom: 'Cash',
      accountTo: null,
      linkedTo: 'Emergency Fund',
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors, isEmpty);
  });

  test('Expense with valid inputs passes', () {
    final r = validator.validate(
      amount: 25000,
      type: TransactionType.expense,
      accountFrom: 'Cash',
      accountTo: null,
      linkedTo: null,
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors, isEmpty);
  });

  test('Unknown accountFrom is a hard error', () {
    final r = validator.validate(
      amount: 25000,
      type: TransactionType.expense,
      accountFrom: 'Nonexistent Account',
      accountTo: null,
      linkedTo: null,
      loanNames: loans,
      savingsGoalNames: goals,
      accountNames: accounts,
    );
    expect(r.errors, contains('From account does not exist.'));
  });
}
