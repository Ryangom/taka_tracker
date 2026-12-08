/// To-Do domain calculator: bucketing, sorting, and summarization.
///
/// All logic treats [TodoTaskView.dueDate] as a calendar date (year, month, day)
/// and [TodoTaskView.dueTimeMinutes] as local wall-clock minutes (0..1439).
/// [DateTime.now()] is used as the local "now" reference — no UTC conversions.
library;

export '../entities/entities.dart'
    show TodoCalculator, TodoTaskView, TodoPriority, TodoBucket, TodoSummary;

/// Groups tasks into display buckets and provides display-order sorting.
class TodoCalculator {
  const TodoCalculator();

  /// Bucket a task relative to [now] (local wall-clock).
  /// Returns [TodoBucket.noDate] when the task has no due date.
  TodoBucket bucketFor(TodoTaskView task, DateTime now) {
    if (task.dueDate == null) return TodoBucket.noDate;

    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(task.dueDate!.year, task.dueDate!.month, task.dueDate!.day);

    if (dueDay.isBefore(today)) return TodoBucket.overdue;

    if (dueDay.isAtSameMomentAs(today)) {
      // Time-less tasks due today count as today regardless of wall clock.
      if (task.dueTimeMinutes == null) return TodoBucket.today;
      final nowMinutes = now.hour * 60 + now.minute;
      return task.dueTimeMinutes! > nowMinutes ? TodoBucket.today : TodoBucket.overdue;
    }

    final tomorrow = today.add(const Duration(days: 1));
    if (dueDay.isAtSameMomentAs(tomorrow)) return TodoBucket.tomorrow;

    final weekEnd = today.add(const Duration(days: 7));
    if (!dueDay.isAfter(weekEnd)) return TodoBucket.thisWeek;

    return TodoBucket.later;
  }

  /// Sort tasks for display:
  /// - Bucket order is always: overdue → today → tomorrow → thisWeek → later → noDate
  ///   (NOT reversed when [ascending] is false)
  /// - Within each bucket, sort by:
  ///   1. priority (high → medium → low)
  ///   2. dueDate calendar day (earlier first; non-null before null; reversed if [ascending] is false)
  ///   3. dueTimeMinutes (timed tasks by minute ascending; null after timed)
  ///   4. sortOrder ascending
  ///   5. title.toLowerCase() ascending for deterministic order
  List<TodoTaskView> sortForDisplay(
    List<TodoTaskView> tasks,
    DateTime now, {
    bool ascending = true,
  }) {
    final bucketOrder = <TodoBucket, int>{
      TodoBucket.overdue: 0,
      TodoBucket.today: 1,
      TodoBucket.tomorrow: 2,
      TodoBucket.thisWeek: 3,
      TodoBucket.later: 4,
      TodoBucket.noDate: 5,
    };
    final priorityOrder = <TodoPriority, int>{
      TodoPriority.high: 0,
      TodoPriority.medium: 1,
      TodoPriority.low: 2,
    };
    final sorted = List<TodoTaskView>.from(tasks)
      ..sort((a, b) {
        final ba = bucketOrder[bucketFor(a, now)]!;
        final bb = bucketOrder[bucketFor(b, now)]!;
        var c = ba.compareTo(bb);
        if (c != 0) return c;

        // Within bucket: priority first
        c = priorityOrder[a.priority]!.compareTo(priorityOrder[b.priority]!);
        if (c != 0) return c;

        // Then dueDate calendar day
        final ad = a.dueDate;
        final bd = b.dueDate;
        if (ad == null && bd == null) {
          c = 0;
        } else if (ad == null) {
          c = 1; // nulls last
        } else if (bd == null) {
          c = -1;
        } else {
          final aday = DateTime(ad.year, ad.month, ad.day);
          final bday = DateTime(bd.year, bd.month, bd.day);
          c = aday.compareTo(bday);
        }
        if (c != 0) return ascending ? c : -c;

        // Then dueTimeMinutes (nulls after timed)
        final at = a.dueTimeMinutes;
        final bt = b.dueTimeMinutes;
        if (at == null && bt == null) {
          c = 0;
        } else if (at == null) {
          c = 1;
        } else if (bt == null) {
          c = -1;
        } else {
          c = at.compareTo(bt);
        }
        if (c != 0) return c;

        // Then sortOrder ascending
        c = a.sortOrder.compareTo(b.sortOrder);
        if (c != 0) return c;

        // Finally title for deterministic order
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    return sorted;
  }

  /// Summary counts for all tasks (active + done).
  TodoSummary summarize(List<TodoTaskView> tasks, DateTime now) {
    int overdue = 0;
    int dueToday = 0;
    int done = 0;
    for (final t in tasks) {
      if (t.isDone) {
        done++;
        continue;
      }
      final bucket = bucketFor(t, now);
      if (bucket == TodoBucket.overdue) overdue++;
      if (bucket == TodoBucket.today) dueToday++;
    }
    return TodoSummary(
      openCount: tasks.where((t) => !t.isDone).length,
      doneCount: done,
      overdueCount: overdue,
      dueTodayCount: dueToday,
    );
  }
}
