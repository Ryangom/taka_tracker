import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/seed/seed_data.dart';
import 'package:taka_tracker/data/seed/seed_data_builder.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/home/dashboard_breakdown_sheet.dart';
import 'package:taka_tracker/presentation/screens/home/home_screen.dart';

Future<AppDatabase> _seededDb({DateTime? meghnaDue, DateTime? bkashDue}) async {
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  for (final a in SeedData.accounts()) {
    await db.accountsDao.upsert(
      id: a.id,
      name: a.name,
      type: a.type.name,
      openingBalance: a.openingBalance,
      creditLimit: a.creditLimit,
      billingDay: a.billingDay,
      dueDay: a.dueDay,
    );
  }
  for (final l in SeedData.loans()) {
    final override = switch (l.id) {
      'seed-meghna' => meghnaDue,
      'seed-bkash' => bkashDue,
      _ => null,
    };
    await db.loansDao.upsert(
      id: l.id,
      name: l.name,
      type: 'EMI',
      monthlyEmi: l.monthlyEmi,
      firstDueDate: override ?? l.firstDueDate,
      installmentsRemainingAtStart: l.installmentsRemainingAtStart,
    );
  }
  for (final g in SeedData.savingsGoals()) {
    await db.savingsDao.upsert(
      id: g.id,
      name: g.name,
      target: g.target,
      openingSaved: g.openingSaved,
      targetDate: g.targetDate,
    );
  }
  for (final b in SeedData.budgetLines()) {
    await db.budgetDao
        .upsert(id: b.id, category: b.category, monthlyBudget: b.monthlyBudget);
  }
  await db.categoriesDao.seedDefaultsIfEmpty();
  await db.settingsDao.putDate('trackingStartDate', SeedData.trackingStart);
  await db.settingsDao.put('numberGrouping', 'en_IN');
  return db;
}

Widget _wrap(AppDatabase db) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      currentUserProvider.overrideWithValue(null),
    ],
    child: const MaterialApp(home: HomeScreen()),
  );
}

void main() {
  testWidgets('shows Net Position and Safe to Spend from seed data',
      (tester) async {
    // Pin both first EMIs inside the 30-day window so the expected totals do
    // not drift as the real clock advances past the fixed seed dates.
    final today = DateTime.now().toUtc();
    final db = await _seededDb(
      meghnaDue: DateTime.utc(today.year, today.month, today.day)
          .add(const Duration(days: 5)),
      bkashDue: DateTime.utc(today.year, today.month, today.day)
          .add(const Duration(days: 10)),
    );
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    expect(find.text('Net Position'), findsOneWidget);
    expect(find.text('-৳99,972'), findsOneWidget);
    expect(find.text('-৳2,132'), findsOneWidget);
  });

  testWidgets('privacy eye masks all figures', (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();

    expect(find.text('৳ ••••••'), findsWidgets);
    expect(find.text('-৳99,972'), findsNothing);
  });

  testWidgets(
      'recent expense displays with -৳ and action strip formats due dates',
      (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);

    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 25),
      type: TransactionType.expense.name,
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 50000, // ৳500
      description: 'Lunch',
    );
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 24),
      type: TransactionType.income.name,
      category: 'Salary',
      accountFrom: 'Cash',
      amount: 120000, // ৳1,200
      description: 'Bonus',
    );
    await db.recurringDao.upsert(
      title: 'House Rent',
      type: TransactionType.expense.name,
      category: 'Rent & Utilities',
      accountFrom: 'Cash',
      amount: 1000000,
      frequency: RecurringFrequency.monthly.name,
      dayOfMonth: 1,
      nextDueDate: DateTime.utc(2026, 11, 1),
    );

    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    final outerScrollable = find.byType(Scrollable).first;

    // Scroll to Action Required and check formatted due dates (no raw ISO timestamp).
    await tester.scrollUntilVisible(
      find.text('Action Required'),
      200,
      scrollable: outerScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.text('Next 8 Dec 2026'), findsOneWidget);
    expect(find.text('Due 1 Nov 2026'), findsOneWidget);
    expect(find.textContaining(':00.000'), findsNothing);

    // Scroll to Recent Activity and verify Expense shows -৳ (not +৳) and Income shows +৳.
    await tester.scrollUntilVisible(
      find.text('Lunch'),
      200,
      scrollable: outerScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.text('-৳500'), findsOneWidget);
    expect(find.text('+৳500'), findsNothing);
    expect(find.text('+৳1,200'), findsOneWidget);
  });

  test('seedIfEmpty seeds default categories even when accounts already exist',
      () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    // Simulate an existing v1 user upgrading to v2 (has accounts, no categories).
    await db.accountsDao.upsert(
      name: 'Existing Cash',
      type: 'cash',
      openingBalance: 100000,
    );
    expect(await db.categoriesDao.activeCategories(), isEmpty);

    await seedIfEmpty(db);

    final categories = await db.categoriesDao.activeCategories();
    final accounts = await db.accountsDao.activeAccounts();
    expect(categories.length, 20);
    expect(accounts.length, 1);
  });

  testWidgets(
      'tapping hero breakdown button and Safe to Spend pill opens DashboardBreakdownSheet',
      (tester) async {
    final db = await _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('hero_breakdown_button')));
    await tester.pumpAndSettle();

    expect(find.byType(DashboardBreakdownSheet), findsOneWidget);
    expect(find.text('How this is calculated'), findsOneWidget);
    expect(find.text('+ Cash & Bank'), findsNWidgets(2));
    expect(find.text('+ Earmarked Savings'), findsOneWidget);
    expect(find.text('− EMI Commitments'), findsOneWidget);
    expect(find.text('= Net Position'), findsOneWidget);
    expect(find.text('= Safe to Spend'), findsOneWidget);

    // Dismiss sheet, then tap the Safe to Spend pill directly.
    Navigator.of(tester.element(find.byType(DashboardBreakdownSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(DashboardBreakdownSheet), findsNothing);

    await tester.tap(find.byKey(const Key('safe_to_spend_pill')));
    await tester.pumpAndSettle();

    expect(find.byType(DashboardBreakdownSheet), findsOneWidget);
    expect(find.text('Safe to Spend (30 days)'), findsOneWidget);
    expect(
      find.text('Earmarked savings goals are excluded from Safe to Spend.'),
      findsOneWidget,
    );
  });
}
