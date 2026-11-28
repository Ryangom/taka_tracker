import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/recurring/recurring_screen.dart';

RecurringRuleView _dueRule() => RecurringRuleView(
      id: 'r-rent',
      title: 'Rent',
      type: TransactionType.expense,
      category: 'Rent & Utilities',
      accountFrom: 'Cash',
      amount: 1000000,
      frequency: RecurringFrequency.monthly,
      dayOfMonth: 1,
      nextDueDate: DateTime.now().toUtc(),
    );

RecurringRuleView _upcomingRule() => RecurringRuleView(
      id: 'r-internet',
      title: 'Internet',
      type: TransactionType.expense,
      category: 'Mobile & Internet',
      accountFrom: 'Cash',
      amount: 150000,
      frequency: RecurringFrequency.monthly,
      dayOfMonth: 15,
      nextDueDate: DateTime.now().toUtc().add(const Duration(days: 20)),
    );

void main() {
  testWidgets('shows a due rule with a Log button', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recurringViewsProvider
              .overrideWith((ref) => Stream.value([_dueRule()])),
        ],
        child: const MaterialApp(home: RecurringScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rent'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Log'), findsOneWidget);
    expect(find.text('Due now'), findsOneWidget);
    expect(find.text('Upcoming'), findsNothing);
  });

  testWidgets('renders due rule once under Due now and non-due under Upcoming',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recurringViewsProvider.overrideWith(
            (ref) => Stream.value([_dueRule(), _upcomingRule()]),
          ),
        ],
        child: const MaterialApp(home: RecurringScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Due now'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('Internet'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Log'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Skip'), findsOneWidget);
  });

  test('markPosted advances the next due date (day-31 clamp)', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final id = await db.recurringDao.upsert(
      title: 'Rent',
      type: 'expense',
      category: 'Rent & Utilities',
      accountFrom: 'Cash',
      amount: 1000000,
      frequency: 'monthly',
      dayOfMonth: 31,
      nextDueDate: DateTime.utc(2027, 1, 31),
    );
    final next = await db.recurringDao.markPosted(
      id,
      from: DateTime.utc(2027, 1, 31),
    );
    expect(next, DateTime.utc(2027, 2, 28));
  });
}