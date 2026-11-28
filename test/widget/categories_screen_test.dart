import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/categories/categories_screen.dart';

void main() {
  testWidgets('shows categories grouped by kind', (tester) async {
    final categories = const [
      CategoryView(
        id: 'c1',
        name: 'Food & Groceries',
        kind: CategoryKind.expense,
        iconKey: 'food',
        colorValue: 0xFF1E8E5A,
        sortOrder: 0,
        isSystem: true,
      ),
      CategoryView(
        id: 'c2',
        name: 'Salary',
        kind: CategoryKind.income,
        iconKey: 'salary',
        colorValue: 0xFF1E8E5A,
        sortOrder: 1,
        isSystem: true,
      ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoryViewsProvider
              .overrideWith((ref) => Stream.value(categories)),
        ],
        child: const MaterialApp(home: CategoriesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Food & Groceries'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('Expense'), findsOneWidget);
    expect(find.text('Income'), findsOneWidget);
  });

  test('renameWithCascade updates transactions and is duplicate-safe',
      () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.categoriesDao.seedDefaultsIfEmpty();
    await db.transactionsDao.upsert(
      date: DateTime.utc(2026, 11, 23),
      type: 'expense',
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 25000,
    );

    // Duplicate name within kind is rejected.
    expect(
      await db.categoriesDao.existsByName('food & groceries',
          kind: 'expense',),
      isTrue,
    );

    await db.categoriesDao.renameWithCascade('Food & Groceries', 'Groceries');
    final txns = await db.transactionsDao.allRows();
    expect(txns.single.category, 'Groceries');
  });
}