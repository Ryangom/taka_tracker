import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/more/more_screen.dart';
import 'package:taka_tracker/presentation/screens/plan/plan_screen.dart';
import 'package:taka_tracker/presentation/screens/todos/todo_form_sheet.dart';
import 'package:taka_tracker/presentation/screens/todos/todos_screen.dart';

Widget _wrapTodos(AppDatabase db) {
  return ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: const MaterialApp(home: TodosScreen()),
  );
}

void main() {
  testWidgets('renders empty state when no tasks exist', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(_wrapTodos(db));
    await tester.pumpAndSettle();

    expect(find.text('To-Do'), findsOneWidget);
    expect(find.text('Your Tasks'), findsOneWidget);
    expect(find.text('0% done (0 of 0)'), findsOneWidget);
    expect(find.text('No tasks yet'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Add Task'), findsOneWidget);
  });

  testWidgets(
    'summary Done count and % done are accurate for mixed active and done tasks, without 12:00 AM or redundant Today prefix',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final now = DateTime.now();
      final todayUtc = DateTime.utc(now.year, now.month, now.day);

      await db.todosDao.upsert(
        title: 'Pay electricity bill',
        notes: 'DESCO prepaid',
        dueDate: todayUtc,
        dueTimeMinutes: null,
        priority: 'high',
      );
      await db.todosDao.upsert(
        title: 'Buy milk',
        dueDate: todayUtc,
        isDone: true,
        completedAt: now.toUtc(),
      );

      await tester.pumpWidget(_wrapTodos(db));
      await tester.pumpAndSettle();

      expect(find.text('50% done (1 of 2)'), findsOneWidget);
      // Summary mini-stat label + section header both say "Due Today".
      expect(find.text('Due Today'), findsNWidgets(2));
      expect(find.text('Completed Tasks (1)'), findsOneWidget);
      expect(find.text('Pay electricity bill'), findsOneWidget);
      expect(find.text('Buy milk'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);

      // Time-less task must never display 12:00 AM or redundant "Today: Today"
      expect(find.textContaining('12:00 AM'), findsNothing);
      expect(find.textContaining('Today: Today'), findsNothing);
      expect(find.text('Today'), findsWidgets);
    },
  );

  testWidgets('toggling checkbox updates DB and UI immediately', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final now = DateTime.now();
    final taskId = await db.todosDao.upsert(
      title: 'Call bank',
      dueDate: DateTime.utc(now.year, now.month, now.day),
    );

    await tester.pumpWidget(_wrapTodos(db));
    await tester.pumpAndSettle();

    expect(find.text('0% done (0 of 1)'), findsOneWidget);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();

    final row = await db.todosDao.byId(taskId);
    expect(row, isNotNull);
    expect(row!.isDone, isTrue);
    expect(row.completedAt, isNotNull);

    expect(find.text('100% done (1 of 1)'), findsOneWidget);
    expect(find.text('Completed Tasks (1)'), findsOneWidget);
  });

  testWidgets(
    'search filters both active and done tasks and bucket FilterChips filter active tasks',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final now = DateTime.now();
      final yesterday = now.subtract(const Duration(days: 1));
      final tomorrow = now.add(const Duration(days: 1));

      await db.todosDao.upsert(
        title: 'Overdue rent',
        dueDate: DateTime.utc(yesterday.year, yesterday.month, yesterday.day),
      );
      await db.todosDao.upsert(
        title: 'Today standup',
        dueDate: DateTime.utc(now.year, now.month, now.day),
        dueTimeMinutes: 23 * 60 + 59,
      );
      await db.todosDao.upsert(
        title: 'Tomorrow groceries',
        notes: 'Milk and eggs',
        dueDate: DateTime.utc(tomorrow.year, tomorrow.month, tomorrow.day),
      );
      await db.todosDao.upsert(
        title: 'Someday organize desk',
        dueDate: null,
      );
      await db.todosDao.upsert(
        title: 'Done groceries run',
        notes: 'Supermarket',
        isDone: true,
        completedAt: now.toUtc(),
      );

      await tester.pumpWidget(_wrapTodos(db));
      await tester.pumpAndSettle();

      expect(find.text('Overdue rent'), findsOneWidget);
      expect(find.text('Today standup'), findsOneWidget);

      // Tap Today FilterChip -> only today's active task remains; done hidden.
      await tester.tap(find.widgetWithText(FilterChip, 'Today'));
      await tester.pumpAndSettle();

      expect(find.text('Today standup'), findsOneWidget);
      expect(find.text('Overdue rent'), findsNothing);
      expect(find.text('Tomorrow groceries'), findsNothing);
      expect(find.text('Someday organize desk'), findsNothing);
      expect(find.text('Done groceries run'), findsNothing);

      // Tap Tomorrow FilterChip -> only tomorrow's active task remains.
      await tester.tap(find.widgetWithText(FilterChip, 'Tomorrow'));
      await tester.pumpAndSettle();

      expect(find.text('Tomorrow groceries'), findsOneWidget);
      expect(find.text('Today standup'), findsNothing);

      // Tap No Date FilterChip -> only no-date active task remains.
      final noDateChip = find.widgetWithText(FilterChip, 'No Date');
      await tester.ensureVisible(noDateChip);
      await tester.pumpAndSettle();
      await tester.tap(noDateChip);
      await tester.pumpAndSettle();

      expect(find.text('Someday organize desk'), findsOneWidget);
      expect(find.text('Today standup'), findsNothing);

      // Reset to All via FilterChip.
      final allChip = find.widgetWithText(FilterChip, 'All');
      await tester.ensureVisible(allChip);
      await tester.pumpAndSettle();
      await tester.tap(allChip);
      await tester.pumpAndSettle();

      // Search 'groceries' matches both active and done tasks.
      await tester.enterText(find.byType(TextField), 'groceries');
      await tester.pumpAndSettle();

      expect(find.text('Tomorrow groceries'), findsOneWidget);
      expect(find.text('Done groceries run'), findsOneWidget);
      expect(find.text('Overdue rent'), findsNothing);
      expect(find.text('Today standup'), findsNothing);

      // Clear search button restores all tasks.
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();

      expect(find.text('Overdue rent'), findsOneWidget);
      expect(find.text('Today standup'), findsOneWidget);
    },
  );

  testWidgets(
    'opening TodoFormSheet and clearing due date/time saves a noDate task',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(_wrapTodos(db));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FloatingActionButton, 'Add Task'));
      await tester.pumpAndSettle();

      expect(find.byType(TodoFormSheet), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Read Flutter docs',
      );
      await tester.tap(find.byTooltip('Clear due date'));
      await tester.pumpAndSettle();

      expect(find.text('No due date'), findsOneWidget);

      final saveBtn = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final rows = await db.todosDao.activeTasks();
      expect(rows, hasLength(1));
      expect(rows.first.title, 'Read Flutter docs');
      expect(rows.first.dueDate, isNull);
      expect(rows.first.dueTimeMinutes, isNull);

      expect(find.text('No Due Date'), findsOneWidget);
      expect(find.text('Read Flutter docs'), findsOneWidget);
    },
  );

  testWidgets(
    'editing a completed task preserves isDone, completedAt, and sortOrder',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final completedAt = DateTime.utc(2026, 12, 1, 10, 30);
      final id = await db.todosDao.upsert(
        title: 'Submit tax form',
        isDone: true,
        completedAt: completedAt,
        sortOrder: 7,
      );

      await tester.pumpWidget(_wrapTodos(db));
      await tester.pumpAndSettle();

      expect(find.text('Completed Tasks (1)'), findsOneWidget);

      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();

      expect(find.byType(TodoFormSheet), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'Submit annual tax form',
      );

      final saveBtn = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final updated = await db.todosDao.byId(id);
      expect(updated, isNotNull);
      expect(updated!.title, 'Submit annual tax form');
      expect(updated.isDone, isTrue);
      expect(updated.completedAt, isNotNull);
      expect(updated.sortOrder, 7);
    },
  );

  testWidgets(
    'PlanScreen includes To-Do as 5th tab',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            accountViewsProvider.overrideWith((ref) => Stream.value([])),
            loanViewsProvider.overrideWith((ref) => Stream.value([])),
            savingsViewsProvider.overrideWith((ref) => Stream.value([])),
            budgetViewsProvider.overrideWith((ref) => Stream.value([])),
            txnViewsProvider.overrideWith((ref) => Stream.value(<TxnView>[])),
            todoViewsProvider.overrideWith(
              (ref) => Stream.value(const [
                TodoTaskView(id: 't1', title: 'Plan tab task'),
              ]),
            ),
          ],
          child: const MaterialApp(home: PlanScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('To-Do'));
      await tester.pumpAndSettle();

      expect(find.text('Plan tab task'), findsOneWidget);
      expect(find.byTooltip('Add Task'), findsOneWidget);
    },
  );

  testWidgets(
    'MoreScreen includes To-Do service item and navigates to /todos',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      String? navigatedTo;
      final router = GoRouter(
        initialLocation: '/more',
        routes: [
          GoRoute(
            path: '/more',
            builder: (context, state) => const ServicesScreen(),
          ),
          GoRoute(
            path: '/todos',
            builder: (context, state) {
              navigatedTo = '/todos';
              return const TodosScreen();
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            currentUserProvider.overrideWithValue(null),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'todo');
      await tester.pumpAndSettle();
      await tester.tap(find.text('To-Do'));
      await tester.pumpAndSettle();

      expect(navigatedTo, '/todos');
      expect(find.text('No tasks yet'), findsOneWidget);
    },
  );
}
