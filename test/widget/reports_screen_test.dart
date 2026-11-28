import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/reports/reports_screen.dart';
import 'package:taka_tracker/presentation/screens/reports/widgets/cash_flow_bar_chart.dart';
import 'package:taka_tracker/presentation/screens/reports/widgets/expense_donut_chart.dart';
import 'package:taka_tracker/presentation/screens/reports/widgets/net_worth_line_chart.dart';

class _FixedMonthNotifier extends SelectedMonthNotifier {
  _FixedMonthNotifier(this._initial);

  final DateTime _initial;

  @override
  DateTime build() => DateTime(_initial.year, _initial.month, 1);
}

Widget _wrap({
  required DateTime initialMonth,
  List<TxnView> txns = const [],
  List<AccountView> accounts = const [],
  List<LoanView> loans = const [],
  List<SavingsGoalView> savings = const [],
  List<CategoryView> categories = const [],
  AppSettings? settings,
}) {
  final effectiveSettings = settings ??
      AppSettings(
        trackingStartDate: DateTime.utc(2026, 1, 1),
        firstMonthShown: DateTime.utc(2026, 1, 1),
      );
  return ProviderScope(
    overrides: [
      selectedMonthProvider.overrideWith(
        () => _FixedMonthNotifier(initialMonth),
      ),
      txnViewsProvider.overrideWith((ref) => Stream.value(txns)),
      accountViewsProvider.overrideWith((ref) => Stream.value(accounts)),
      loanViewsProvider.overrideWith((ref) => Stream.value(loans)),
      savingsViewsProvider.overrideWith((ref) => Stream.value(savings)),
      categoryViewsProvider.overrideWith((ref) => Stream.value(categories)),
      appSettingsProvider.overrideWith((ref) async => effectiveSettings),
    ],
    child: const MaterialApp(home: ReportsScreen()),
  );
}

void main() {
  testWidgets(
    'empty state renders zero statement and No expenses this month without overflow',
    (tester) async {
      await tester.pumpWidget(
        _wrap(initialMonth: DateTime(2026, 11, 1)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reports'), findsOneWidget);
      expect(find.text('Monthly Statement'), findsOneWidget);
      expect(find.text('Nov 2026'), findsWidgets);
      expect(find.text('৳0'), findsWidgets);
      expect(find.text('0.0%'), findsOneWidget);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('No expenses this month'),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('No expenses this month'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'populated data renders statement, 6M/12M toggle, charts, and month switching',
    (tester) async {
      final accounts = const [
        AccountView(
          id: 'a-cash',
          name: 'Cash',
          type: AccountType.cash,
          openingBalance: 5000000, // ৳50,000
        ),
      ];
      final loans = [
        LoanView(
          id: 'l-home',
          name: 'Home Loan',
          monthlyEmi: 1000000, // ৳10,000
          firstDueDate: DateTime.utc(2026, 11, 5),
          installmentsRemainingAtStart: 12,
        ),
      ];
      final savings = [
        SavingsGoalView(
          id: 's-ef',
          name: 'Emergency Fund',
          target: 10000000,
          openingSaved: 1000000, // ৳10,000
          targetDate: DateTime.utc(2027, 12, 31),
        ),
      ];
      final categories = const [
        CategoryView(
          id: 'c-food',
          name: 'Food & Groceries',
          kind: CategoryKind.expense,
          iconKey: 'restaurant',
          colorValue: 0xFF1E8E5A,
          sortOrder: 0,
          isSystem: true,
        ),
        CategoryView(
          id: 'c-transport',
          name: 'Transport',
          kind: CategoryKind.expense,
          iconKey: 'directions_bus',
          colorValue: 0xFF0F8B8D,
          sortOrder: 1,
          isSystem: true,
        ),
      ];
      final txns = [
        // November 2026
        TxnView(
          id: 't-nov-inc',
          date: DateTime.utc(2026, 11, 1),
          type: TransactionType.income,
          category: 'Salary',
          accountFrom: 'Cash',
          amount: 10000000, // ৳1,00,000
          description: 'Nov Salary',
        ),
        TxnView(
          id: 't-nov-food',
          date: DateTime.utc(2026, 11, 5),
          type: TransactionType.expense,
          category: 'Food & Groceries',
          accountFrom: 'Cash',
          amount: 2500000, // ৳25,000
          description: 'Groceries',
        ),
        TxnView(
          id: 't-nov-tr',
          date: DateTime.utc(2026, 11, 8),
          type: TransactionType.expense,
          category: 'Transport',
          accountFrom: 'Cash',
          amount: 500000, // ৳5,000
          description: 'Commute',
        ),
        TxnView(
          id: 't-nov-emi',
          date: DateTime.utc(2026, 11, 10),
          type: TransactionType.debtPayment,
          category: 'EMI',
          accountFrom: 'Cash',
          amount: 1000000, // ৳10,000
          linkedTo: 'Home Loan',
          description: 'Nov EMI',
        ),
        TxnView(
          id: 't-nov-save',
          date: DateTime.utc(2026, 11, 12),
          type: TransactionType.savingsDeposit,
          category: 'Savings',
          accountFrom: 'Cash',
          amount: 2000000, // ৳20,000
          linkedTo: 'Emergency Fund',
          description: 'Nov Savings',
        ),
        TxnView(
          id: 't-nov-xfer',
          date: DateTime.utc(2026, 11, 15),
          type: TransactionType.transfer,
          category: 'Transfer',
          accountFrom: 'Cash',
          accountTo: 'Cash',
          amount: 500000,
          description: 'Self transfer',
        ),
        // October 2026
        TxnView(
          id: 't-oct-inc',
          date: DateTime.utc(2026, 10, 1),
          type: TransactionType.income,
          category: 'Salary',
          accountFrom: 'Cash',
          amount: 8000000, // ৳80,000
          description: 'Oct Salary',
        ),
        TxnView(
          id: 't-oct-food',
          date: DateTime.utc(2026, 10, 12),
          type: TransactionType.expense,
          category: 'Food & Groceries',
          accountFrom: 'Cash',
          amount: 1500000, // ৳15,000
          description: 'Oct Groceries',
        ),
      ];

      await tester.pumpWidget(
        _wrap(
          initialMonth: DateTime(2026, 11, 1),
          txns: txns,
          accounts: accounts,
          loans: loans,
          savings: savings,
          categories: categories,
        ),
      );
      await tester.pumpAndSettle();

      // Monthly Statement figures for Nov 2026 (at 800px tablet width,
      // ExpenseDonutChart renders alongside the statement so expense totals
      // appear in both widgets).
      expect(find.text('৳1,00,000'), findsOneWidget); // Income
      expect(find.text('৳30,000'), findsWidgets); // Expenses
      expect(find.text('৳10,000'), findsWidgets); // Debt Paid / Transport slice
      expect(find.text('+৳60,000'), findsOneWidget); // Net Cash Flow
      expect(find.text('৳20,000'), findsWidgets); // Saved Net / Food slice
      expect(find.text('+৳40,000'), findsOneWidget); // Left After Savings
      expect(find.text('20.0%'), findsOneWidget); // Savings Rate

      // Default 6M range toggle and switch to 12M.
      expect(find.text('6M'), findsOneWidget);
      expect(find.text('12M'), findsOneWidget);
      expect(find.text('Last 6 months'), findsWidgets);

      await tester.tap(find.text('12M'));
      await tester.pumpAndSettle();
      expect(find.text('Last 12 months'), findsWidgets);

      // Verify all three chart widgets render as we scroll through the page.
      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byType(CashFlowBarChart),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(find.byType(CashFlowBarChart), findsOneWidget);
      expect(
        tester.widget<CashFlowBarChart>(find.byType(CashFlowBarChart)).points.length,
        12,
      );

      await tester.scrollUntilVisible(
        find.byType(ExpenseDonutChart),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ExpenseDonutChart), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byType(NetWorthLineChart),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(find.byType(NetWorthLineChart), findsOneWidget);
      expect(
        tester
            .widget<NetWorthLineChart>(find.byType(NetWorthLineChart))
            .points
            .length,
        12,
      );

      // Scroll back to top and switch to previous month (Oct 2026).
      await tester.scrollUntilVisible(
        find.text('Monthly Statement'),
        -300,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();

      expect(find.text('Oct 2026'), findsWidgets);
      expect(find.text('৳80,000'), findsOneWidget); // Oct Income
      expect(find.text('৳15,000'), findsWidgets); // Oct Expenses
      expect(find.text('+৳65,000'), findsWidgets); // Net Cash Flow & Left After Savings
      expect(tester.takeException(), isNull);
    },
  );
}
