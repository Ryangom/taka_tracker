import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/seed/seed_data_builder.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/budget/budget_form_sheet.dart';
import 'package:taka_tracker/presentation/screens/budget/budget_screen.dart';

Widget _wrap() {
  final lines = const [
    BudgetLineView(
        id: 'b-food', category: 'Food & Groceries', monthlyBudget: 800000,),
    BudgetLineView(
        id: 'b-transport', category: 'Transport', monthlyBudget: 300000,),
  ];
  final now = DateTime.now().toUtc();
  final txns = [
    TxnView(
      id: 't1',
      date: now,
      type: TransactionType.expense,
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 400000, // ৳4,000 of ৳8,000 = 50%
      description: 'Lunch',
    ),
  ];
  return ProviderScope(
    overrides: [
      budgetViewsProvider.overrideWith((ref) => Stream.value(lines)),
      txnViewsProvider.overrideWith((ref) => Stream.value(txns)),
    ],
    child: const MaterialApp(home: BudgetScreen()),
  );
}

void main() {
  testWidgets('shows budget vs spent with status', (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();

    expect(find.text('Food & Groceries'), findsOneWidget);
    expect(find.text('৳4,000'), findsWidgets); // spent (row + summary)
    expect(find.text('৳8,000'), findsOneWidget); // budget
    expect(find.text('OK'), findsOneWidget); // 50% status
  });

  testWidgets(
    'empty state shows Load Standard BDT Categories button and seeds budgets',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            txnViewsProvider.overrideWith((ref) => Stream.value(<TxnView>[])),
          ],
          child: const MaterialApp(home: BudgetScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final cta = find.widgetWithText(
        FilledButton,
        'Load Standard BDT Categories',
      );
      expect(cta, findsOneWidget);

      await tester.tap(cta);
      await tester.pumpAndSettle();

      final seeded = await db.budgetDao.activeLines();
      expect(seeded.length, SeedData.budgetLines().length);
      expect(find.text('Food & Groceries'), findsOneWidget);
    },
  );

  testWidgets(
    'BudgetFormSheet guards initialValue when categories have not loaded yet',
    (tester) async {
      const editing = BudgetLineView(
        id: 'b-food',
        category: 'Food & Groceries',
        monthlyBudget: 800000,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            categoryViewsProvider.overrideWith(
              (ref) => Stream.value(<CategoryView>[]),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: BudgetFormSheet(editing: editing)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit Budget Line'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tapping a budget row drills down to filtered /transactions and edit button opens form',
    (tester) async {
      final lines = const [
        BudgetLineView(
          id: 'b-food',
          category: 'Food & Groceries',
          monthlyBudget: 800000,
        ),
      ];
      final now = DateTime.now().toUtc();
      final txns = [
        TxnView(
          id: 't1',
          date: now,
          type: TransactionType.expense,
          category: 'Food & Groceries',
          accountFrom: 'Cash',
          amount: 400000,
          description: 'Lunch',
        ),
      ];

      late ProviderContainer container;
      final router = GoRouter(
        initialLocation: '/budget',
        routes: [
          GoRoute(
            path: '/budget',
            builder: (context, state) => const BudgetScreen(),
          ),
          GoRoute(
            path: '/transactions',
            builder: (context, state) => const Scaffold(
              body: Center(child: Text('Filtered Activity Target')),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            budgetViewsProvider.overrideWith((ref) => Stream.value(lines)),
            txnViewsProvider.overrideWith((ref) => Stream.value(txns)),
          ],
          child: Builder(
            builder: (context) {
              container = ProviderScope.containerOf(context);
              return MaterialApp.router(routerConfig: router);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Edit button opens BudgetFormSheet.
      await tester.tap(find.byTooltip('Edit budget'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Budget Line'), findsOneWidget);
      Navigator.of(tester.element(find.text('Edit Budget Line'))).pop();
      await tester.pumpAndSettle();

      // Tapping the card drills down to /transactions with category + month filter.
      await tester.tap(find.text('Food & Groceries'));
      await tester.pumpAndSettle();

      expect(find.text('Filtered Activity Target'), findsOneWidget);
      final filter = container.read(transactionFilterProvider);
      expect(filter.category, 'Food & Groceries');
      expect(filter.types, const {TransactionType.expense});
      expect(filter.month, isNotNull);
    },
  );
}