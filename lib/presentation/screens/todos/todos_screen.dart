import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../domain/calculators/todo_calculator.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/responsive_layout.dart';
import '../../widgets/state_views.dart';
import 'todo_form_sheet.dart';

/// Standalone personal To-Do screen.
class TodosScreen extends StatelessWidget {
  const TodosScreen({super.key});

  Future<void> _openAddSheet(BuildContext context) {
    return showAppBottomSheet<void>(
      context: context,
      builder: (_) => const TodoFormSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('To-Do'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add Task',
            onPressed: () => unawaited(_openAddSheet(context)),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => unawaited(_openAddSheet(context)),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Task'),
      ),
      body: const TodosTabBody(),
    );
  }
}

/// Reusable personal task list body hosted in [TodosScreen] and [PlanScreen].
class TodosTabBody extends ConsumerStatefulWidget {
  const TodosTabBody({super.key});

  @override
  ConsumerState<TodosTabBody> createState() => _TodosTabBodyState();
}

class _TodosTabBodyState extends ConsumerState<TodosTabBody> {
  static const TodoCalculator _calc = TodoCalculator();

  final TextEditingController _searchController = TextEditingController();
  TodoBucket? _bucketFilter;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _bucketFilter = null;
    });
  }

  bool _matchesQuery(TodoTaskView task, String normalizedQuery) {
    if (normalizedQuery.isEmpty) return true;
    final inTitle = task.title.toLowerCase().contains(normalizedQuery);
    final inNotes =
        task.notes?.toLowerCase().contains(normalizedQuery) ?? false;
    return inTitle || inNotes;
  }

  @override
  Widget build(BuildContext context) {
    final tasksAsync = ref.watch(todoViewsProvider);
    final now = DateTime.now();

    return ResponsiveCenter(
      maxWidth: 960,
      child: tasksAsync.when(
        loading: () => ListView(
          children: const [
            SkeletonCard(height: 150),
            SkeletonCard(),
            SkeletonCard(),
          ],
        ),
        error: (e, _) => ErrorStateView(message: 'Error: $e'),
        data: (tasks) {
          final summary = _calc.summarize(tasks, now);
          final active = tasks.where((t) => !t.isDone).toList();
          final done = tasks.where((t) => t.isDone).toList();

          if (tasks.isEmpty) {
            return ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                _SummaryCard(summary: summary),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 20,
                  ),
                  child: EmptyStateView(
                    icon: Icons.checklist_rounded,
                    title: 'No tasks yet',
                    message:
                        'Plan your day and track to-dos by due date and time.',
                    action: FilledButton.icon(
                      onPressed: () => unawaited(
                        showAppBottomSheet<void>(
                          context: context,
                          builder: (_) => const TodoFormSheet(),
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Add Task'),
                    ),
                  ),
                ),
              ],
            );
          }

          final normalizedQuery = _query.trim().toLowerCase();
          final filteredActive = active.where((t) {
            if (!_matchesQuery(t, normalizedQuery)) return false;
            if (_bucketFilter != null) {
              return _calc.bucketFor(t, now) == _bucketFilter;
            }
            return true;
          }).toList();
          final sortedActive = _calc.sortForDisplay(filteredActive, now);

          final visibleDone = _bucketFilter == null
              ? done.where((t) => _matchesQuery(t, normalizedQuery)).toList()
              : const <TodoTaskView>[];

          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              _SummaryCard(summary: summary),
              _FilterStrip(
                searchController: _searchController,
                query: _query,
                bucket: _bucketFilter,
                onQueryChanged: (value) => setState(() => _query = value),
                onClearSearch: () {
                  _searchController.clear();
                  setState(() => _query = '');
                },
                onBucketChanged: (value) =>
                    setState(() => _bucketFilter = value),
              ),
              if (sortedActive.isEmpty && visibleDone.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 20,
                  ),
                  child: EmptyStateView(
                    icon: Icons.filter_list_off_rounded,
                    title: 'No matching tasks',
                    message: 'Try switching your task or due-date filter.',
                    action: OutlinedButton.icon(
                      onPressed: _resetFilters,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Reset Filters'),
                    ),
                  ),
                )
              else ...[
                ..._buildSection(
                  context: context,
                  now: now,
                  bucket: TodoBucket.overdue,
                  active: sortedActive,
                  title: 'Overdue Tasks',
                  icon: Icons.warning_amber_rounded,
                  color: AppColors.red,
                ),
                ..._buildSection(
                  context: context,
                  now: now,
                  bucket: TodoBucket.today,
                  active: sortedActive,
                  title: 'Due Today',
                  icon: Icons.today_rounded,
                  color: Colors.orange,
                ),
                ..._buildSection(
                  context: context,
                  now: now,
                  bucket: TodoBucket.tomorrow,
                  active: sortedActive,
                  title: 'Due Tomorrow',
                  icon: Icons.event_rounded,
                  color: AppColors.amber,
                ),
                ..._buildSection(
                  context: context,
                  now: now,
                  bucket: TodoBucket.thisWeek,
                  active: sortedActive,
                  title: 'Due This Week',
                  icon: Icons.date_range_rounded,
                  color: AppColors.teal,
                ),
                ..._buildSection(
                  context: context,
                  now: now,
                  bucket: TodoBucket.later,
                  active: sortedActive,
                  title: 'Due Later',
                  icon: Icons.calendar_month_rounded,
                  color: Colors.blueGrey,
                ),
                ..._buildSection(
                  context: context,
                  now: now,
                  bucket: TodoBucket.noDate,
                  active: sortedActive,
                  title: 'No Due Date',
                  icon: Icons.access_time_rounded,
                  color: Colors.grey,
                ),
                if (visibleDone.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.green,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Completed Tasks (${visibleDone.length})',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...visibleDone.map(
                    (t) => _TodoCard(
                      task: t,
                      calc: _calc,
                      now: now,
                      onToggleDone: (v) => unawaited(
                        ref.read(databaseProvider).todosDao.setDone(t.id, v),
                      ),
                      onEdit: () => unawaited(_editTask(context, t)),
                      onDelete: () => unawaited(_deleteTask(context, t)),
                    ),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buildSection({
    required BuildContext context,
    required DateTime now,
    required TodoBucket bucket,
    required List<TodoTaskView> active,
    required String title,
    required IconData icon,
    required Color color,
  }) {
    final section =
        active.where((t) => _calc.bucketFor(t, now) == bucket).toList();
    if (section.isEmpty) return const <Widget>[];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
            ),
            const Spacer(),
            Text(
              '${section.length}',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      ...section.map(
        (t) => _TodoCard(
          task: t,
          calc: _calc,
          now: now,
          onToggleDone: (v) => unawaited(
            ref.read(databaseProvider).todosDao.setDone(t.id, v),
          ),
          onEdit: () => unawaited(_editTask(context, t)),
          onDelete: () => unawaited(_deleteTask(context, t)),
        ),
      ),
      const SizedBox(height: 10),
    ];
  }

  Future<void> _editTask(BuildContext context, TodoTaskView task) async {
    await showAppBottomSheet<void>(
      context: context,
      builder: (_) => TodoFormSheet(editing: task),
    );
  }

  Future<void> _deleteTask(BuildContext context, TodoTaskView task) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Delete Task?'),
            content: Text('Delete “${task.title}”?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok || !context.mounted) return;
    await ref.read(databaseProvider).todosDao.softDelete(task.id);
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});

  final TodoSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final open = summary.openCount;
    final done = summary.doneCount;
    final total = open + done;
    final pct = total == 0 ? 0 : (done / total * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.checklist_rounded),
                const SizedBox(width: 8),
                Text(
                  'Your Tasks',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    icon: Icons.event_busy_rounded,
                    color: AppColors.red,
                    label: 'Overdue',
                    value: '${summary.overdueCount}',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    icon: Icons.today_rounded,
                    color: Colors.orange,
                    label: 'Due Today',
                    value: '${summary.dueTodayCount}',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    icon: Icons.check_circle_rounded,
                    color: AppColors.green,
                    label: 'Done',
                    value: '$done',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: pct / 100.0,
              minHeight: 6,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              color: AppColors.teal,
            ),
            const SizedBox(height: 4),
            Text(
              '$pct% done ($done of $total)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _FilterStrip extends StatelessWidget {
  const _FilterStrip({
    required this.searchController,
    required this.query,
    required this.bucket,
    required this.onQueryChanged,
    required this.onClearSearch,
    required this.onBucketChanged,
  });

  final TextEditingController searchController;
  final String query;
  final TodoBucket? bucket;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<TodoBucket?> onBucketChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: searchController,
            onChanged: onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search tasks…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear search',
                      onPressed: onClearSearch,
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: bucket == null,
                  onSelected: (_) => onBucketChanged(null),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Overdue'),
                  selected: bucket == TodoBucket.overdue,
                  onSelected: (selected) =>
                      onBucketChanged(selected ? TodoBucket.overdue : null),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Today'),
                  selected: bucket == TodoBucket.today,
                  onSelected: (selected) =>
                      onBucketChanged(selected ? TodoBucket.today : null),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Tomorrow'),
                  selected: bucket == TodoBucket.tomorrow,
                  onSelected: (selected) =>
                      onBucketChanged(selected ? TodoBucket.tomorrow : null),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('This Week'),
                  selected: bucket == TodoBucket.thisWeek,
                  onSelected: (selected) =>
                      onBucketChanged(selected ? TodoBucket.thisWeek : null),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Later'),
                  selected: bucket == TodoBucket.later,
                  onSelected: (selected) =>
                      onBucketChanged(selected ? TodoBucket.later : null),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('No Date'),
                  selected: bucket == TodoBucket.noDate,
                  onSelected: (selected) =>
                      onBucketChanged(selected ? TodoBucket.noDate : null),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TodoCard extends StatelessWidget {
  const _TodoCard({
    required this.task,
    required this.calc,
    required this.now,
    required this.onToggleDone,
    required this.onEdit,
    required this.onDelete,
  });

  final TodoTaskView task;
  final TodoCalculator calc;
  final DateTime now;
  final ValueChanged<bool> onToggleDone;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bucket = calc.bucketFor(task, now);
    final color = task.priority == TodoPriority.high
        ? AppColors.red
        : task.priority == TodoPriority.low
            ? Colors.grey
            : theme.colorScheme.primary;

    final dueText = task.dueDate == null ? null : _formatDue(task, now);
    final hasNotes = task.notes?.trim().isNotEmpty == true;
    final hasSubtitle =
        hasNotes || dueText != null || task.priority != TodoPriority.medium;

    return Card(
      child: ListTile(
        leading: Checkbox(
          value: task.isDone,
          onChanged: (v) => onToggleDone(v ?? false),
          activeColor: AppColors.green,
        ),
        title: Text(
          task.title,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            decoration: task.isDone ? TextDecoration.lineThrough : null,
            color: task.isDone ? theme.colorScheme.onSurfaceVariant : null,
          ),
        ),
        subtitle: hasSubtitle
            ? _SubtitleText(
                task: task,
                dueText: dueText,
                bucket: bucket,
              )
            : null,
        trailing: _TrailingActions(
          color: color,
          onDelete: onDelete,
          onEdit: onEdit,
        ),
      ),
    );
  }

  String _formatDue(TodoTaskView task, DateTime now) {
    final due = task.dueDate!;
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(due.year, due.month, due.day);

    final String dayLabel;
    if (dueDay.isAtSameMomentAs(today)) {
      dayLabel = 'Today';
    } else if (dueDay.isAtSameMomentAs(today.add(const Duration(days: 1)))) {
      dayLabel = 'Tomorrow';
    } else {
      dayLabel = '${_monthShort(due.month)} ${due.day}';
    }

    final minutes = task.dueTimeMinutes;
    if (minutes == null) return dayLabel;

    final h = minutes ~/ 60;
    final m = (minutes % 60).toString().padLeft(2, '0');
    final ampm = h >= 12 ? 'PM' : 'AM';
    final displayH = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '$dayLabel $displayH:$m $ampm';
  }

  String _monthShort(int m) {
    switch (m) {
      case 1:
        return 'Jan';
      case 2:
        return 'Feb';
      case 3:
        return 'Mar';
      case 4:
        return 'Apr';
      case 5:
        return 'May';
      case 6:
        return 'Jun';
      case 7:
        return 'Jul';
      case 8:
        return 'Aug';
      case 9:
        return 'Sep';
      case 10:
        return 'Oct';
      case 11:
        return 'Nov';
      default:
        return 'Dec';
    }
  }
}

class _SubtitleText extends StatelessWidget {
  const _SubtitleText({
    required this.task,
    required this.dueText,
    required this.bucket,
  });

  final TodoTaskView task;
  final String? dueText;
  final TodoBucket bucket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOverdue = !task.isDone && bucket == TodoBucket.overdue;
    final overdueColor = theme.colorScheme.error;
    final notes = task.notes?.trim() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (notes.isNotEmpty)
          Text(
            notes,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        if (dueText != null || task.priority != TodoPriority.medium)
          Padding(
            padding: EdgeInsets.only(top: notes.isNotEmpty ? 4 : 2),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (dueText != null)
                  Text(
                    isOverdue ? 'Overdue • $dueText' : dueText!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isOverdue
                          ? overdueColor
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: isOverdue ? FontWeight.w700 : null,
                    ),
                  ),
                if (task.priority != TodoPriority.medium)
                  _PriorityBadge(priority: task.priority),
              ],
            ),
          ),
      ],
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.priority});

  final TodoPriority priority;

  @override
  Widget build(BuildContext context) {
    final isHigh = priority == TodoPriority.high;
    final color = isHigh ? AppColors.red : Colors.grey;
    final label = isHigh ? 'High' : 'Low';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.flag_rounded, size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrailingActions extends StatelessWidget {
  const _TrailingActions({
    required this.color,
    required this.onDelete,
    required this.onEdit,
  });

  final Color color;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(Icons.edit_rounded, color: color, size: 18),
          tooltip: 'Edit task',
          onPressed: onEdit,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
        ),
        IconButton(
          icon: Icon(
            Icons.delete_outline_rounded,
            color: theme.colorScheme.error,
            size: 18,
          ),
          tooltip: 'Delete task',
          onPressed: onDelete,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }
}
