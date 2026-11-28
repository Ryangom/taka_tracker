import 'package:flutter_test/flutter_test.dart';

import 'package:taka_tracker/data/export/pdf_report_service.dart';
import 'package:taka_tracker/domain/calculators/budget_calculator.dart';
import 'package:taka_tracker/domain/calculators/loan_calculator.dart';
import 'package:taka_tracker/domain/calculators/report_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';

void main() {
  const service = PdfReportService();

  group('PdfReportService.buildMonthlyReportPdf', () {
    test('returns valid %PDF bytes for populated seed data', () async {
      const snapshot = DashboardSnapshot(
        cashAndBank: 2900000, // BDT 29,000
        cardOwed: 1821200, // BDT 18,212
        emiOutstanding: 11076000, // BDT 1,10,760
        totalSavings: 5000000, // BDT 50,000
        netPosition: -9997200, // -BDT 99,972
      );

      const summary = MonthlySummary(
        income: 10000000, // BDT 1,00,000
        expenses: 4250000, // BDT 42,500
        debtPaid: 1492000, // BDT 14,920
        savedNet: 2000000, // BDT 20,000
        netCashFlow: 4258000, // BDT 42,580
        savingsRatePerMille: 200, // 20.0%
      );

      const expenses = <CategorySlice>[
        CategorySlice(category: 'Rent', amount: 2200000, share: 0.5176),
        CategorySlice(category: 'Groceries', amount: 1250000, share: 0.2941),
        CategorySlice(category: 'Utilities', amount: 800000, share: 0.1882),
      ];

      final loans = <LoanProgress>[
        LoanProgress(
          loan: LoanView(
            id: 'loan-meghna',
            name: 'Meghna Bank Loan',
            monthlyEmi: 1200000,
            firstDueDate: DateTime.utc(2026, 4, 15),
            installmentsRemainingAtStart: 8,
          ),
          paid: 2,
          left: 6,
          outstanding: 7200000,
          nextDue: DateTime.utc(2026, 6, 15),
          finalDue: DateTime.utc(2026, 11, 15),
          status: LoanStatus.onTrack,
        ),
        LoanProgress(
          loan: LoanView(
            id: 'loan-bkash',
            name: 'bKash EMI',
            monthlyEmi: 292000,
            firstDueDate: DateTime.utc(2026, 4, 5),
            installmentsRemainingAtStart: 5,
          ),
          paid: 5,
          left: 0,
          outstanding: 0,
          nextDue: null,
          finalDue: DateTime.utc(2026, 8, 5),
          status: LoanStatus.cleared,
        ),
      ];

      const accounts = <AccountBalance>[
        AccountBalance(
          account: AccountView(
            id: 'acc-bank',
            name: 'City Bank',
            type: AccountType.bank,
            openingBalance: 2900000,
          ),
          balance: 2900000,
          cardOwed: 0,
          utilization: null,
          availableCredit: null,
        ),
        AccountBalance(
          account: AccountView(
            id: 'acc-card',
            name: 'EBL Visa Platinum',
            type: AccountType.creditCard,
            openingBalance: -1821200,
            creditLimit: 10000000,
            billingDay: 12,
            dueDay: 28,
          ),
          balance: -1821200,
          cardOwed: 1821200,
          utilization: 0.18212,
          availableCredit: 8178800,
        ),
      ];

      const budgets = <BudgetWatchItem>[
        BudgetWatchItem(
          line: BudgetLineView(
            id: 'b-groceries',
            category: 'Groceries',
            monthlyBudget: 1500000,
          ),
          spent: 1250000,
          status: BudgetStatus.watch,
          pctUsed: 0.8333,
        ),
        BudgetWatchItem(
          line: BudgetLineView(
            id: 'b-utilities',
            category: 'Utilities',
            monthlyBudget: 700000,
          ),
          spent: 800000,
          status: BudgetStatus.over,
          pctUsed: 1.1429,
        ),
      ];

      final bytes = await service.buildMonthlyReportPdf(
        month: DateTime.utc(2026, 5, 1),
        snapshot: snapshot,
        safeToSpend: 1078800,
        summary: summary,
        expenses: expenses,
        loans: loans,
        accounts: accounts,
        budgets: budgets,
      );

      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(100));
      expect(bytes.sublist(0, 4), equals([0x25, 0x50, 0x44, 0x46])); // %PDF
    });

    test('returns valid %PDF bytes for an empty month', () async {
      const snapshot = DashboardSnapshot(
        cashAndBank: 0,
        cardOwed: 0,
        emiOutstanding: 0,
        totalSavings: 0,
        netPosition: 0,
      );

      const summary = MonthlySummary(
        income: 0,
        expenses: 0,
        debtPaid: 0,
        savedNet: 0,
        netCashFlow: 0,
        savingsRatePerMille: 0,
      );

      final bytes = await service.buildMonthlyReportPdf(
        month: DateTime.utc(2026, 5, 1),
        snapshot: snapshot,
        safeToSpend: 0,
        summary: summary,
        expenses: const [],
        loans: const [],
        accounts: const [],
        budgets: const [],
        grouping: 'en_US',
      );

      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(100));
      expect(bytes.sublist(0, 4), equals([0x25, 0x50, 0x44, 0x46])); // %PDF
    });
  });
}
