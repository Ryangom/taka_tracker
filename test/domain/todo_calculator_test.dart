import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/domain/calculators/todo_calculator.dart';

void main() {
  const calc = TodoCalculator();
  final now = DateTime(2026, 12, 8, 14, 30); // 14:30 = 870 minutes

  TodoTaskView task({
    required String id,
    String title = 'Task',
    DateTime? dueDate,
    int? dueTimeMinutes,
    TodoPriority priority = TodoPriority.medium,
    bool isDone = false,
    int sortOrder = 0,
  }) {
    return TodoTaskView(
      id: id,
      title: title,
      dueDate: dueDate,
      dueTimeMinutes: dueTimeMinutes,
      priority: priority,
      isDone: isDone,
      sortOrder: sortOrder,
    );
  }

  group('TodoCalculator.bucketFor', () {
    test('returns overdue for past dueDate', () {
      final t = task(id: '1', dueDate: DateTime(2026, 12, 7));
      expect(calc.bucketFor(t, now), TodoBucket.overdue);
    });

    test('returns overdue for today timed task at or before current minute', () {
      final pastMinute = task(
        id: '1',
        dueDate: DateTime(2026, 12, 8),
        dueTimeMinutes: 869, // 14:29
      );
      final exactMinute = task(
        id: '2',
        dueDate: DateTime(2026, 12, 8),
        dueTimeMinutes: 870, // 14:30
      );
      expect(calc.bucketFor(pastMinute, now), TodoBucket.overdue);
      expect(calc.bucketFor(exactMinute, now), TodoBucket.overdue);
    });

    test('returns today for today timed task in the future', () {
      final t = task(
        id: '1',
        dueDate: DateTime(2026, 12, 8),
        dueTimeMinutes: 871, // 14:31
      );
      expect(calc.bucketFor(t, now), TodoBucket.today);
    });

    test('returns today for today time-less task regardless of clock', () {
      final lateNow = DateTime(2026, 12, 8, 23, 59);
      final t = task(id: '1', dueDate: DateTime(2026, 12, 8));
      expect(calc.bucketFor(t, lateNow), TodoBucket.today);
    });

    test('returns tomorrow for day +1', () {
      final t = task(
        id: '1',
        dueDate: DateTime(2026, 12, 9),
        dueTimeMinutes: 0,
      );
      expect(calc.bucketFor(t, now), TodoBucket.tomorrow);
    });

    test('returns thisWeek for day +2 through day +7', () {
      final day2 = task(id: '1', dueDate: DateTime(2026, 12, 10));
      final day7 = task(id: '2', dueDate: DateTime(2026, 12, 15));
      expect(calc.bucketFor(day2, now), TodoBucket.thisWeek);
      expect(calc.bucketFor(day7, now), TodoBucket.thisWeek);
    });

    test('returns later for day +8 and beyond', () {
      final day8 = task(id: '1', dueDate: DateTime(2026, 12, 16));
      expect(calc.bucketFor(day8, now), TodoBucket.later);
    });

    test('returns noDate when dueDate is null', () {
      final t = task(id: '1');
      expect(calc.bucketFor(t, now), TodoBucket.noDate);
    });
  });

  group('TodoCalculator.sortForDisplay', () {
    test('always preserves bucket order even when ascending is false', () {
      final input = [
        task(id: 'noDate', title: 'No date'),
        task(id: 'later', title: 'Later', dueDate: DateTime(2026, 12, 20)),
        task(id: 'week', title: 'This week', dueDate: DateTime(2026, 12, 12)),
        task(id: 'tomorrow', title: 'Tomorrow', dueDate: DateTime(2026, 12, 9)),
        task(id: 'today', title: 'Today', dueDate: DateTime(2026, 12, 8)),
        task(id: 'overdue', title: 'Overdue', dueDate: DateTime(2026, 12, 7)),
      ];

      final asc = calc.sortForDisplay(input, now, ascending: true);
      final desc = calc.sortForDisplay(input, now, ascending: false);

      const expectedOrder = [
        'overdue',
        'today',
        'tomorrow',
        'week',
        'later',
        'noDate',
      ];
      expect(asc.map((t) => t.id).toList(), expectedOrder);
      expect(desc.map((t) => t.id).toList(), expectedOrder);
    });

    test('sorts by priority first within a bucket, then dueDate and time', () {
      final input = [
        task(
          id: 'low-early',
          title: 'Low early',
          dueDate: DateTime(2026, 12, 10),
          priority: TodoPriority.low,
        ),
        task(
          id: 'high-late',
          title: 'High late',
          dueDate: DateTime(2026, 12, 14),
          priority: TodoPriority.high,
        ),
        task(
          id: 'med-untimed',
          title: 'Med untimed',
          dueDate: DateTime(2026, 12, 11),
          priority: TodoPriority.medium,
        ),
        task(
          id: 'med-10am',
          title: 'Med 10am',
          dueDate: DateTime(2026, 12, 11),
          dueTimeMinutes: 600,
          priority: TodoPriority.medium,
        ),
        task(
          id: 'med-9am',
          title: 'Med 9am',
          dueDate: DateTime(2026, 12, 11),
          dueTimeMinutes: 540,
          priority: TodoPriority.medium,
        ),
        task(
          id: 'med-day12',
          title: 'Med day 12',
          dueDate: DateTime(2026, 12, 12),
          priority: TodoPriority.medium,
        ),
      ];

      final asc = calc.sortForDisplay(input, now, ascending: true);
      expect(asc.map((t) => t.id).toList(), [
        'high-late',
        'med-9am',
        'med-10am',
        'med-untimed',
        'med-day12',
        'low-early',
      ]);

      // ascending: false reverses date comparison within same priority,
      // while keeping priority order (high -> medium -> low) and time order.
      final desc = calc.sortForDisplay(input, now, ascending: false);
      expect(desc.map((t) => t.id).toList(), [
        'high-late',
        'med-day12',
        'med-9am',
        'med-10am',
        'med-untimed',
        'low-early',
      ]);
    });

    test('sorts noDate tasks by priority, then sortOrder, then title', () {
      final input = [
        task(
          id: 'med-b',
          title: 'Beta',
          priority: TodoPriority.medium,
          sortOrder: 1,
        ),
        task(
          id: 'med-a',
          title: 'alpha',
          priority: TodoPriority.medium,
          sortOrder: 1,
        ),
        task(
          id: 'med-first',
          title: 'Zebra',
          priority: TodoPriority.medium,
          sortOrder: 0,
        ),
        task(
          id: 'high-1',
          title: 'Urgent',
          priority: TodoPriority.high,
          sortOrder: 5,
        ),
        task(
          id: 'low-1',
          title: 'Whenever',
          priority: TodoPriority.low,
          sortOrder: 0,
        ),
      ];

      final sorted = calc.sortForDisplay(input, now);
      expect(sorted.map((t) => t.id).toList(), [
        'high-1',
        'med-first',
        'med-a',
        'med-b',
        'low-1',
      ]);
    });
  });

  group('TodoCalculator.summarize', () {
    test('counts open, done, overdue, and dueToday accurately', () {
      final tasks = [
        // Overdue open (past date)
        task(id: '1', dueDate: DateTime(2026, 12, 7)),
        // Overdue open (today past time)
        task(
          id: '2',
          dueDate: DateTime(2026, 12, 8),
          dueTimeMinutes: 600,
        ),
        // Due today open (untimed)
        task(id: '3', dueDate: DateTime(2026, 12, 8)),
        // Due today open (future time)
        task(
          id: '4',
          dueDate: DateTime(2026, 12, 8),
          dueTimeMinutes: 1000,
        ),
        // Tomorrow open (openCount only)
        task(id: '5', dueDate: DateTime(2026, 12, 9)),
        // No date open (openCount only)
        task(id: '6'),
        // Done overdue/today must count only in doneCount
        task(id: '7', dueDate: DateTime(2026, 12, 7), isDone: true),
        task(id: '8', dueDate: DateTime(2026, 12, 8), isDone: true),
      ];

      final summary = calc.summarize(tasks, now);
      expect(summary.openCount, 6);
      expect(summary.doneCount, 2);
      expect(summary.completedCount, 2);
      expect(summary.overdueCount, 2);
      expect(summary.dueTodayCount, 2);
    });
  });
}
