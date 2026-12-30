import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/domain/calculators/account_calculator.dart';
import 'package:taka_tracker/domain/calculators/dashboard_calculator.dart';
import 'package:taka_tracker/domain/calculators/iou_calculator.dart';
import 'package:taka_tracker/domain/calculators/money_format.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

void main() {
  group('IouCalculator', () {
    const calc = IouCalculator();
    final baseDate = DateTime.utc(2026, 11, 1);

    final sampleIous = [
      IouView(
        id: 'iou-1',
        direction: IouDirection.pabo,
        personName: 'Rahim',
        amount: 500000, // ৳5,000
        givenDate: baseDate,
        dueDate: DateTime.utc(2026, 11, 10),
      ),
      IouView(
        id: 'iou-2',
        direction: IouDirection.pabo,
        personName: '  rahim  ',
        amount: 200000, // ৳2,000
        givenDate: baseDate,
        dueDate: DateTime.utc(2026, 11, 25),
        isPaid: true,
        paidDate: DateTime.utc(2026, 11, 12),
      ),
      IouView(
        id: 'iou-3',
        direction: IouDirection.dibo,
        personName: 'Rahim',
        amount: 150000, // ৳1,500
        givenDate: baseDate,
        dueDate: DateTime.utc(2026, 11, 20),
      ),
      IouView(
        id: 'iou-4',
        direction: IouDirection.dibo,
        personName: 'Karim',
        amount: 800000, // ৳8,000
        givenDate: baseDate,
        dueDate: DateTime.utc(2026, 11, 15),
      ),
      IouView(
        id: 'iou-5',
        direction: IouDirection.dibo,
        personName: 'Karim',
        amount: 300000, // ৳3,000
        givenDate: baseDate,
        isPaid: true,
        paidDate: DateTime.utc(2026, 11, 5),
      ),
      IouView(
        id: 'iou-6',
        direction: IouDirection.pabo,
        personName: 'Anika',
        amount: 100000, // ৳1,000
        givenDate: baseDate,
      ),
    ];

    test('computes totalPabo, totalDibo, netPaboDibo, paidPabo, paidDibo', () {
      expect(calc.totalPabo(sampleIous), 600000); // 5000 + 1000
      expect(calc.totalDibo(sampleIous), 950000); // 1500 + 8000
      expect(calc.netPaboDibo(sampleIous), -350000);
      expect(calc.paidPabo(sampleIous), 200000);
      expect(calc.paidDibo(sampleIous), 300000);
      expect(calc.openCount(sampleIous), 4);
      expect(calc.paidCount(sampleIous), 2);
    });

    test('overdue returns only unpaid entries strictly before today', () {
      final today = DateTime.utc(2026, 11, 15);
      final overdue = calc.overdue(sampleIous, today);
      expect(overdue.map((e) => e.id).toList(), ['iou-1']);

      final laterToday = DateTime.utc(2026, 11, 21);
      final laterOverdue = calc.overdue(sampleIous, laterToday);
      expect(
        laterOverdue.map((e) => e.id).toList(),
        ['iou-1', 'iou-3', 'iou-4'],
      );
    });

    test('knownPeople deduplicates case-insensitively and sorts', () {
      final withBlank = [
        ...sampleIous,
        IouView(
          id: 'iou-blank',
          direction: IouDirection.pabo,
          personName: '   ',
          amount: 10000,
          givenDate: baseDate,
        ),
      ];
      expect(calc.knownPeople(withBlank), ['Anika', 'Karim', 'Rahim']);
    });

    test('personSummaries aggregates case-insensitively and sorts by open total', () {
      final summaries = calc.personSummaries(sampleIous);
      expect(summaries, hasLength(3));

      // Karim: openDibo = 800000 (total 800000)
      expect(summaries[0].personName, 'Karim');
      expect(summaries[0].openPabo, 0);
      expect(summaries[0].openDibo, 800000);
      expect(summaries[0].net, -800000);
      expect(summaries[0].openCount, 1);
      expect(summaries[0].paidCount, 1);

      // Rahim: openPabo = 500000, openDibo = 150000 (total 650000)
      expect(summaries[1].personName, 'Rahim');
      expect(summaries[1].openPabo, 500000);
      expect(summaries[1].openDibo, 150000);
      expect(summaries[1].net, 350000);
      expect(summaries[1].openCount, 2);
      expect(summaries[1].paidCount, 1);

      // Anika: openPabo = 100000 (total 100000)
      expect(summaries[2].personName, 'Anika');
      expect(summaries[2].openPabo, 100000);
      expect(summaries[2].openDibo, 0);
      expect(summaries[2].net, 100000);
      expect(summaries[2].openCount, 1);
      expect(summaries[2].paidCount, 0);
    });

    test('computes partial payment getters and remaining-based totals accurately', () {
      final partialIous = [
        IouView(
          id: 'p-1',
          direction: IouDirection.pabo,
          personName: 'Rahim',
          amount: 1000000, // ৳10,000
          givenDate: baseDate,
          payments: [
            IouPaymentView(
              id: 'pay-1',
              iouId: 'p-1',
              amount: 200000, // ৳2,000
              paidDate: DateTime.utc(2026, 11, 5),
              notes: '1st installment',
            ),
            IouPaymentView(
              id: 'pay-2',
              iouId: 'p-1',
              amount: 300000, // ৳3,000
              paidDate: DateTime.utc(2026, 11, 10),
            ),
          ],
        ),
        IouView(
          id: 'd-1',
          direction: IouDirection.dibo,
          personName: 'Karim',
          amount: 600000, // ৳6,000
          givenDate: baseDate,
          payments: [
            IouPaymentView(
              id: 'pay-3',
              iouId: 'd-1',
              amount: 200000, // ৳2,000
              paidDate: DateTime.utc(2026, 11, 8),
            ),
          ],
        ),
        IouView(
          id: 'p-2',
          direction: IouDirection.pabo,
          personName: 'Anika',
          amount: 400000, // ৳4,000 fully paid
          givenDate: baseDate,
          isPaid: true,
          paidDate: DateTime.utc(2026, 11, 12),
        ),
      ];

      expect(partialIous[0].isPartiallyPaid, isTrue);
      expect(partialIous[0].paidAmount, 500000);
      expect(partialIous[0].remainingAmount, 500000);
      expect(partialIous[0].paidProgress, 0.5);

      expect(partialIous[1].isPartiallyPaid, isTrue);
      expect(partialIous[1].paidAmount, 200000);
      expect(partialIous[1].remainingAmount, 400000);
      expect(partialIous[1].paidProgress, closeTo(1 / 3, 0.0001));

      expect(partialIous[2].isPartiallyPaid, isFalse);
      expect(partialIous[2].paidAmount, 400000);
      expect(partialIous[2].remainingAmount, 0);
      expect(partialIous[2].paidProgress, 1.0);

      expect(calc.totalPabo(partialIous), 500000);
      expect(calc.totalDibo(partialIous), 400000);
      expect(calc.netPaboDibo(partialIous), 100000);
      expect(calc.paidPabo(partialIous), 900000); // 5000 + 4000
      expect(calc.paidDibo(partialIous), 200000);
      expect(calc.openCount(partialIous), 2);
      expect(calc.partialCount(partialIous), 2);
      expect(calc.paidCount(partialIous), 1);

      final summaries = calc.personSummaries(partialIous);
      final rahim = summaries.firstWhere((s) => s.personName == 'Rahim');
      expect(rahim.openPabo, 500000);
      expect(rahim.net, 500000);
    });
  });

  group('AccountCalculator UUID-first matching', () {
    const calc = AccountCalculator();
    final date = DateTime.utc(2026, 11, 10);

    test('matches renamed accounts via UUID and falls back to name when ID is null', () {
      const renamedBank = AccountView(
        id: 'acc-uuid-1',
        name: 'Primary City Bank', // renamed from "Old Bank"
        type: AccountType.bank,
        openingBalance: 100000,
      );
      const reusingOldName = AccountView(
        id: 'acc-uuid-2',
        name: 'Old Bank', // new account reusing the old name
        type: AccountType.cash,
        openingBalance: 50000,
      );

      final txns = [
        // Income tagged with acc-uuid-1 under old name -> should credit renamedBank only
        TxnView(
          id: 't1',
          date: date,
          type: TransactionType.income,
          category: 'Salary',
          accountFrom: 'Old Bank',
          accountFromId: 'acc-uuid-1',
          amount: 400000,
        ),
        // Expense tagged with acc-uuid-1 under old name -> should debit renamedBank only
        TxnView(
          id: 't2',
          date: date,
          type: TransactionType.expense,
          category: 'Food',
          accountFrom: 'Old Bank',
          accountFromId: 'acc-uuid-1',
          amount: 50000,
        ),
        // Transfer from reusingOldName (by UUID) to renamedBank (by UUID with stale name)
        TxnView(
          id: 't3',
          date: date,
          type: TransactionType.transfer,
          category: 'Transfer',
          accountFrom: 'Old Bank',
          accountFromId: 'acc-uuid-2',
          accountTo: 'Old Bank',
          accountToId: 'acc-uuid-1',
          amount: 20000,
        ),
        // Legacy txn without accountFromId -> falls back to name match ("Old Bank" -> reusingOldName)
        TxnView(
          id: 't4',
          date: date,
          type: TransactionType.income,
          category: 'Bonus',
          accountFrom: 'Old Bank',
          amount: 10000,
        ),
      ];

      // renamedBank: 100000 + (400000 + 20000) - 50000 = 470000
      expect(
        calc.moneyIn(renamedBank.name, txns, accountId: renamedBank.id),
        420000,
      );
      expect(
        calc.moneyOut(renamedBank.name, txns, accountId: renamedBank.id),
        50000,
      );
      expect(calc.currentBalance(renamedBank, txns), 470000);

      // reusingOldName: 50000 + 10000 - 20000 = 40000
      expect(
        calc.moneyIn(reusingOldName.name, txns, accountId: reusingOldName.id),
        10000,
      );
      expect(
        calc.moneyOut(reusingOldName.name, txns, accountId: reusingOldName.id),
        20000,
      );
      expect(calc.currentBalance(reusingOldName, txns), 40000);

      // computeAll matches currentBalance identically
      final all = calc.computeAll([renamedBank, reusingOldName], txns);
      expect(all[renamedBank.id]!.moneyIn, 420000);
      expect(all[renamedBank.id]!.moneyOut, 50000);
      expect(all[renamedBank.id]!.balance, 470000);
      expect(all[reusingOldName.id]!.moneyIn, 10000);
      expect(all[reusingOldName.id]!.moneyOut, 20000);
      expect(all[reusingOldName.id]!.balance, 40000);
    });
  });

  group('AccountCalculator includeInNetWorth & isArchived', () {
    const calc = AccountCalculator();

    test('excludes accounts with includeInNetWorth == false from cashAndBank and totalCardOwed', () {
      const accounts = [
        AccountView(
          id: 'a1',
          name: 'Salary Bank',
          type: AccountType.bank,
          openingBalance: 1000000,
        ),
        AccountView(
          id: 'a2',
          name: 'Office Petty Cash',
          type: AccountType.cash,
          openingBalance: 500000,
          includeInNetWorth: false,
        ),
        AccountView(
          id: 'c1',
          name: 'Personal Visa',
          type: AccountType.creditCard,
          openingBalance: -200000,
        ),
        AccountView(
          id: 'c2',
          name: 'Corporate Card',
          type: AccountType.creditCard,
          openingBalance: -900000,
          includeInNetWorth: false,
        ),
      ];

      expect(calc.cashAndBank(accounts, const []), 1000000);
      expect(calc.totalCardOwed(accounts, const []), 200000);
    });

    test('ignores archived accounts in mainBankAccount, resolveMainBankOrFallback, and defaultAccountFor', () {
      const archivedMain = AccountView(
        id: 'b-archived',
        name: 'Old Primary Bank',
        type: AccountType.bank,
        openingBalance: 100000,
        isPrimary: true,
        isArchived: true,
      );
      const activeBank = AccountView(
        id: 'b-active',
        name: 'DBBL',
        type: AccountType.bank,
        openingBalance: 200000,
      );
      const archivedCash = AccountView(
        id: 'cash-archived',
        name: 'Old Wallet',
        type: AccountType.cash,
        openingBalance: 50000,
        isArchived: true,
      );
      const activeWallet = AccountView(
        id: 'wallet-active',
        name: 'bKash',
        type: AccountType.mobileWallet,
        openingBalance: 30000,
      );

      final accounts = [archivedMain, activeBank, archivedCash, activeWallet];

      expect(calc.mainBankAccount(accounts), isNull);
      expect(calc.resolveMainBankOrFallback(accounts), same(activeBank));
      expect(
        calc.defaultAccountFor(TransactionType.income, accounts),
        same(activeBank),
      );
      expect(
        calc.defaultAccountFor(TransactionType.expense, accounts),
        same(activeWallet),
      );

      // When all accounts are archived, returns null
      expect(
        calc.defaultAccountFor(
          TransactionType.expense,
          const [archivedMain, archivedCash],
        ),
        isNull,
      );
    });
  });

  group('DashboardCalculator includeInNetWorth', () {
    const dash = DashboardCalculator();

    test('excludes accounts with includeInNetWorth == false from netPosition, totalCardPositiveCredit, and safeToSpend', () {
      const accounts = [
        AccountView(
          id: 'bank-1',
          name: 'Main Bank',
          type: AccountType.bank,
          openingBalance: 1000000, // ৳10,000
        ),
        AccountView(
          id: 'bank-excluded',
          name: 'Business Escrow',
          type: AccountType.bank,
          openingBalance: 5000000, // ৳50,000 (excluded)
          includeInNetWorth: false,
        ),
        AccountView(
          id: 'card-pos-included',
          name: 'Refund Card',
          type: AccountType.creditCard,
          openingBalance: 100000, // +৳1,000 positive credit
        ),
        AccountView(
          id: 'card-pos-excluded',
          name: 'Corp Refund Card',
          type: AccountType.creditCard,
          openingBalance: 400000, // +৳4,000 (excluded)
          includeInNetWorth: false,
        ),
        AccountView(
          id: 'card-owed-excluded',
          name: 'Corp Expense Card',
          type: AccountType.creditCard,
          openingBalance: -700000, // -৳7,000 (excluded)
          includeInNetWorth: false,
        ),
      ];

      expect(dash.cashAndBank(accounts, const []), 1000000);
      expect(dash.totalCardOwed(accounts, const []), 0);
      expect(dash.totalCardPositiveCredit(accounts, const []), 100000);

      final net = dash.netPosition(
        accounts: accounts,
        goals: const [],
        loans: const [],
        txns: const [],
        trackingStart: DateTime.utc(2026, 11, 1),
      );
      expect(net, 1100000);

      final safe = dash.safeToSpend(
        accounts: accounts,
        loans: const [],
        recurringRules: const [],
        txns: const [],
        trackingStart: DateTime.utc(2026, 11, 1),
        today: DateTime.utc(2026, 11, 10),
      );
      expect(safe, 1100000);
    });
  });

  group('MoneyFormat.toBanglaDigits', () {
    test('converts all ASCII digits 0-9 to Bengali numerals and preserves symbols', () {
      expect(MoneyFormat.toBanglaDigits('0123456789'), '০১২৩৪৫৬৭৮৯');
      expect(MoneyFormat.toBanglaDigits('৳10,00,000.50'), '৳১০,০০,০০০.৫০');
      expect(MoneyFormat.toBanglaDigits('-৳42'), '-৳৪২');
      expect(MoneyFormat.toBanglaDigits('BDT'), 'BDT');
    });

    test('integrates with MoneyFormat.taka and takaWhole', () {
      expect(
        MoneyFormat.takaWhole(1250000, banglaDigits: true),
        '৳১২,৫০০',
      );
      expect(
        MoneyFormat.taka(-123456, banglaDigits: true),
        '-৳১,২৩৪.৫৬',
      );
    });
  });
}
