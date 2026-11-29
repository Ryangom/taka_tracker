import 'package:flutter_test/flutter_test.dart';

import 'package:taka_tracker/domain/calculators/account_calculator.dart';
import 'package:taka_tracker/domain/calculators/amount_parser.dart';
import 'package:taka_tracker/domain/calculators/dashboard_calculator.dart';
import 'package:taka_tracker/domain/calculators/txn_validator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

AccountView _acc(
  String name,
  AccountType type, {
  int openingBalance = 0,
  int? creditLimit,
  bool isPrimary = false,
  String? notes,
  String? id,
}) {
  return AccountView(
    id: id ?? 'id-$name',
    name: name,
    type: type,
    openingBalance: openingBalance,
    creditLimit: creditLimit,
    isPrimary: isPrimary,
    notes: notes,
  );
}

TxnView _txn(
  TransactionType type,
  String from,
  int amount, {
  String? to,
  DateTime? date,
}) {
  return TxnView(
    id: 'txn-$from-${to ?? ''}-${type.name}-$amount',
    date: date ?? DateTime.utc(2026, 11, 1),
    type: type,
    category: 'Test',
    accountFrom: from,
    amount: amount,
    accountTo: to,
  );
}

void main() {
  const calc = AccountCalculator();
  const dash = DashboardCalculator();

  group('AccountCalculator.sortCanonical', () {
    test('primary bank first, then bank, cash, wallet, credit card', () {
      final accounts = [
        _acc('AMEX', AccountType.creditCard),
        _acc('Cash', AccountType.cash),
        _acc('City', AccountType.bank),
        _acc('bKash', AccountType.mobileWallet),
        _acc('Main Bank', AccountType.bank, isPrimary: true),
      ];
      final sorted = calc.sortCanonical(accounts);
      expect(sorted.map((a) => a.name).toList(), [
        'Main Bank',
        'City',
        'Cash',
        'bKash',
        'AMEX',
      ]);
    });

    test('tie-breaks by lowercase name then id', () {
      const a = AccountView(
        id: 'b',
        name: 'Bank',
        type: AccountType.bank,
        openingBalance: 0,
      );
      const b = AccountView(
        id: 'a',
        name: 'bank',
        type: AccountType.bank,
        openingBalance: 0,
      );
      expect(calc.sortCanonical([a, b]).map((x) => x.id), ['a', 'b']);
    });
  });

  group('AccountCalculator.mainBankAccount', () {
    test('returns the active bank marked primary', () {
      final main = _acc('Main', AccountType.bank, isPrimary: true);
      final accounts = [
        _acc('Cash', AccountType.cash),
        main,
      ];
      expect(calc.mainBankAccount(accounts), same(main));
    });

    test('null when no bank is primary', () {
      final accounts = [
        _acc('Cash', AccountType.cash),
        _acc('Bank', AccountType.bank),
      ];
      expect(calc.mainBankAccount(accounts), isNull);
    });

    test('never a non-bank account even when marked primary', () {
      final accounts = [
        _acc('Wallet', AccountType.mobileWallet, isPrimary: true),
      ];
      expect(calc.mainBankAccount(accounts), isNull);
    });
  });

  group('AccountCalculator.resolveMainBankOrFallback', () {
    test('falls back to the first active bank in canonical order', () {
      final accounts = [
        _acc('Cash', AccountType.cash),
        _acc('City', AccountType.bank),
        _acc('ABank', AccountType.bank),
      ];
      expect(
        calc.resolveMainBankOrFallback(accounts)!.name,
        'ABank',
      );
    });
  });

  group('AccountCalculator.defaultAccountFor', () {
    final amex = _acc('AMEX', AccountType.creditCard, openingBalance: -100);
    final cash = _acc('Cash', AccountType.cash);
    final main = _acc('Main', AccountType.bank, isPrimary: true);
    final accounts = [amex, cash, main];

    test('debtPayment never picks a credit card', () {
      expect(calc.defaultAccountFor(TransactionType.debtPayment, accounts)!.name,
          'Main',);
    });

    test('savingsDeposit never picks a credit card', () {
      expect(
        calc.defaultAccountFor(TransactionType.savingsDeposit, accounts)!.name,
        'Main',
      );
    });

    test('income and transfer prefer the main bank', () {
      expect(
        calc.defaultAccountFor(TransactionType.income, accounts)!.name,
        'Main',
      );
      expect(
        calc.defaultAccountFor(TransactionType.transfer, accounts)!.name,
        'Main',
      );
    });

    test('expense prefers cash or wallet over bank/card', () {
      expect(
        calc.defaultAccountFor(TransactionType.expense, accounts)!.name,
        'Cash',
      );
    });

    test('expense falls back to main bank then bank when no cash/wallet',
        () {
      final banks = [amex, main];
      expect(
        calc.defaultAccountFor(TransactionType.expense, banks)!.name,
        'Main',
      );
    });

    test('credit-card AMEX sorting before Cash is never picked for safe types',
        () {
      final tricky = [amex, cash];
      for (final t in [
        TransactionType.debtPayment,
        TransactionType.savingsDeposit,
        TransactionType.income,
        TransactionType.transfer,
      ]) {
        expect(calc.defaultAccountFor(t, tricky)!.type.isCreditCard, isFalse,
            reason: t.name,);
      }
    });
  });

  group('AccountCalculator.availableCredit', () {
    test('null when creditLimit is zero', () {
      final card = _acc('Card', AccountType.creditCard, creditLimit: 0);
      expect(calc.availableCredit(card, const []), isNull);
    });

    test('null when creditLimit is negative', () {
      final card = _acc('Card', AccountType.creditCard, creditLimit: -5);
      expect(calc.availableCredit(card, const []), isNull);
    });

    test('computes remaining credit for a positive limit', () {
      final card = _acc('Card', AccountType.creditCard, creditLimit: 10000);
      final txns = [_txn(TransactionType.expense, 'Card', 4000)];
      expect(calc.availableCredit(card, txns), 6000);
    });
  });

  group('DashboardCalculator credit card overpayment', () {
    test('overpaid card (positive balance) keeps net position positive', () {
      final card = _acc('Card', AccountType.creditCard, openingBalance: 5000);
      final cash = _acc('Cash', AccountType.cash, openingBalance: 10000);
      final accounts = [card, cash];
      // Net position = cashAndBank(10000) + cardCredit(5000) - cardOwed(0)
      expect(dash.netPosition(
        accounts: accounts,
        goals: const [],
        loans: const [],
        txns: const [],
        trackingStart: DateTime.utc(2026, 11, 1),
      ), 15000,);
      // Card owed still displays 0.
      expect(dash.totalCardOwed(accounts, const []), 0);
    });

    test('safeToSpend includes positive card credit', () {
      final card = _acc('Card', AccountType.creditCard, openingBalance: 3000);
      final accounts = [card];
      expect(dash.safeToSpend(
        accounts: accounts,
        loans: const [],
        recurringRules: const [],
        txns: const [],
        trackingStart: DateTime.utc(2026, 11, 1),
        today: DateTime.utc(2026, 11, 15),
      ), 3000,);
    });

    test('mainBankBalance returns the primary bank balance', () {
      final main = _acc(
        'Main',
        AccountType.bank,
        openingBalance: 25000,
        isPrimary: true,
      );
      final txns = [_txn(TransactionType.income, 'Main', 1000)];
      expect(dash.mainBankBalance([main], txns), 26000);
      expect(
        dash.mainBankBalance([_acc('Cash', AccountType.cash)], const []),
        isNull,
      );
    });
  });

  group('AccountCalculator.computeAll', () {
    test('matches individual calculator outputs in one pass', () {
      final card = _acc('Card', AccountType.creditCard, creditLimit: 10000);
      final bank = _acc('Bank', AccountType.bank, openingBalance: 5000);
      final accounts = [card, bank];
      final txns = [
        _txn(TransactionType.income, 'Bank', 12000),
        _txn(TransactionType.expense, 'Card', 2500),
        _txn(TransactionType.transfer, 'Bank', 2000, to: 'Card'),
      ];

      final all = calc.computeAll(accounts, txns);

      expect(all[bank.id]!.balance, calc.currentBalance(bank, txns));
      expect(all[card.id]!.balance, calc.currentBalance(card, txns));
      expect(all[card.id]!.cardOwed, calc.cardOwed(card, txns));
      expect(
        all[card.id]!.utilization,
        calc.creditUtilization(card, txns),
      );
      expect(
        all[card.id]!.availableCredit,
        calc.availableCredit(card, txns),
      );
      expect(all[bank.id]!.moneyIn, 12000);
      expect(all[bank.id]!.moneyOut, 2000);
      expect(all[card.id]!.moneyIn, 2000);
      expect(all[card.id]!.moneyOut, 2500);
    });
  });

  group('TxnValidator.validateWithAccounts', () {
    const validator = TxnValidator();
    final card = _acc('AMEX', AccountType.creditCard);
    final bank = _acc('Bank', AccountType.bank);
    final cash = _acc('Cash', AccountType.cash);

    test('warns when debtPayment is funded from a credit card', () {
      final result = validator.validateWithAccounts(
        type: TransactionType.debtPayment,
        amountPaisa: 1000,
        accountFrom: 'AMEX',
        linkedTo: 'Loan',
        accounts: [card, bank],
        loanNames: const ['Loan'],
        savingsGoalNames: const [],
      );
      expect(result.errors, isEmpty);
      expect(result.warnings, isNotEmpty);
    });

    test('warns when savingsDeposit is funded from a credit card', () {
      final result = validator.validateWithAccounts(
        type: TransactionType.savingsDeposit,
        amountPaisa: 1000,
        accountFrom: 'AMEX',
        linkedTo: 'Goal',
        accounts: [card],
        loanNames: const [],
        savingsGoalNames: const ['Goal'],
      );
      expect(result.errors, isEmpty);
      expect(result.warnings, isNotEmpty);
    });

    test('does not warn when debtPayment is funded from a bank account', () {
      final result = validator.validateWithAccounts(
        type: TransactionType.debtPayment,
        amountPaisa: 1000,
        accountFrom: 'Bank',
        linkedTo: 'Loan',
        accounts: [card, bank],
        loanNames: const ['Loan'],
        savingsGoalNames: const [],
      );
      expect(result.errors, isEmpty);
      expect(result.warnings, isEmpty);
    });

    test('errors when accountTo is set on a non-transfer', () {
      final result = validator.validateWithAccounts(
        type: TransactionType.expense,
        amountPaisa: 1000,
        accountFrom: 'Bank',
        accountTo: 'Cash',
        accounts: [bank, cash],
        loanNames: const [],
        savingsGoalNames: const [],
      );
      expect(result.errors, isNotEmpty);
    });

    test('errors when linkedTo is set on a plain expense or transfer', () {
      final expenseResult = validator.validateWithAccounts(
        type: TransactionType.expense,
        amountPaisa: 1000,
        accountFrom: 'Bank',
        linkedTo: 'Loan',
        accounts: [bank],
        loanNames: const ['Loan'],
        savingsGoalNames: const [],
      );
      expect(expenseResult.errors, isNotEmpty);

      final transferResult = validator.validateWithAccounts(
        type: TransactionType.transfer,
        amountPaisa: 1000,
        accountFrom: 'Bank',
        accountTo: 'Cash',
        linkedTo: 'Goal',
        accounts: [bank, cash],
        loanNames: const [],
        savingsGoalNames: const ['Goal'],
      );
      expect(transferResult.errors, isNotEmpty);
    });
  });

  group('AmountParser.tryParseSignedOrZeroPaisa', () {
    test('accepts all valid zero formats', () {
      for (final raw in const [
        '0',
        '00',
        '0.',
        '.0',
        '.00',
        '0.0',
        '0.00',
        '0.000',
        '-0',
        '-0.00',
      ]) {
        expect(
          AmountParser.tryParseSignedOrZeroPaisa(raw),
          0,
          reason: 'Expected "$raw" to parse as 0',
        );
        expect(
          AmountParser.tryParsePaisa(raw),
          isNull,
          reason: 'Strict parser must still reject "$raw"',
        );
      }
    });

    test('accepts negatives for overdrafts', () {
      expect(AmountParser.tryParseSignedOrZeroPaisa('-250'), -25000);
      expect(AmountParser.tryParseSignedOrZeroPaisa('-500'), -50000);
      expect(AmountParser.tryParseSignedOrZeroPaisa('-৳ 1,250.50'), -125050);
    });

    test('accepts positive amounts like the strict parser', () {
      expect(AmountParser.tryParseSignedOrZeroPaisa('1,250.50'), 125050);
    });

    test('rejects empty and non-numeric input', () {
      for (final raw in const ['', 'abc', '.', '-', '-.', '--5', '+5']) {
        expect(
          AmountParser.tryParseSignedOrZeroPaisa(raw),
          isNull,
          reason: 'Expected "$raw" to be rejected',
        );
      }
    });
  });
}
