import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/entities/entities.dart';
import '../../../domain/calculators/todo_calculator.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/responsive_layout.dart';
import '../../../app/theme.dart';
import '../../widgets/state_views.dart';
import 'todo_form_sheet.dart';

/// Personal task list / time-based planner.
class TodosScreen extends ConsumerStatefulWidget {
  const TodosScreen({super.key});

  @override
  ConsumerState<TodosScreen> createState() => _TodosScreenState();
}

class _TodosScreenState extends ConsumerState<TodosScreen> {
  final calc = TodoCalculator();
  TodoBucket? _bucketFilter;
  String? _query;

  @override
  Widget build(BuildContext context) {
    final tasksAsync = ref.watch(todoViewsProvider);
    final now = DateTime.now().toUtc();

    return ResponsiveCenter(
      maxWidth: 960,
      child: tasksAsync.when(
        loading: () => const ListView(
          children: [
            SkeletonCard(height: 150),
            SkeletonCard(),
            SkeletonCard(),
          ],
        ),
        error: (e, _) => ErrorStateView(message: 'Error: $e'),
        data: (tasks) {
          final active = tasks.where((t) => !t.isDone).toList();
          final done = tasks.where((t) => t.isDone).toList();
          final summary = calc.summarize(active, now);

          final filteredActive = active.where((t) {
            if (_query != null && _query!.trim().isNotEmpty) {
              final q = _query!.trim().toLowerCase();
              final inTitle = t.title.toLowerCase().contains(q);
              final inNotes = t.notes?.toLowerCase().contains(q) ?? false;
              if (!inTitle && !inNotes) return false;
            }
            if (_bucketFilter != null) {
              return calc.bucketFor(t, now) == _bucketFilter;
            }
            return true;
          }).toList();

          if (tasks.isEmpty) {
            return ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                _SummaryCard(summary: summary, now: now),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 20,
                  ),
                  child: EmptyStateView(
                    icon: Icons.checklist_rounded,
                    title: 'No tasks yet',
                    message: 'Plan your day and track to-dos by due date and time.',
                    action: FilledButton.icon(
                      onPressed: () => showAppBottomSheet<void>(
                        context: context,
                        builder: (_) => const TodoFormSheet(),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: Text('Add Task'),
                    ),
                  ),
                ),
              ],
            );
          }

          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              _SummaryCard(summary: summary, now: now),
              _FilterStrip(
                query: _query,
                bucket: _bucketFilter,
                onQueryChanged: (value) => setState(() => _query = value),
                onBucketChanged: (value) => setState(() => _bucketFilter = value),
                onReset: () => setState(() {
                  _query = null;
                  _bucketFilter = null;
                }),
              ),
              if (filteredActive.isEmpty) ...[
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
                      onPressed: () => setState(() {
                        _query = null;
                        _bucketFilter = null;
                      }),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text('Reset Filters'),
                    ),
                  ),
                ),
              ] else
                ..._buildSection(
                  context,
                  l10n,
                  TodoBucket.overdue,
                  filteredActive,
                  'todoSectionOverdue',
                  'Overdue Tasks',
                  Icons.warning_amber_rounded,
                  Colors.red,
                ),
                ..._buildSection(
                  context,
                  l10n,
                  TodoBucket.today,
                  filteredActive,
                  'todoSectionToday',
                  'Due Today',
                  Icons.today_rounded,
                  Colors.orange,
                ),
                ..._buildSection(
                  context,
                  l10n,
                  TodoBucket.tomorrow,
                  filteredActive,
                  'todoSectionTomorrow',
                  'Due Tomorrow',
                  Icons.today_rounded,
                  AppColors.amber,
                ),
                ..._buildSection(
                  context,
                  l10n,
                  TodoBucket.thisWeek,
                  filteredActive,
                  'todoSectionThisWeek',
                  'Due This Week',
                  Icons.schedule_rounded,
                  AppColors.teal,
                ),
                ..._buildSection(
                  context,
                  l10n,
                  TodoBucket.later,
                  filteredActive,
                  'todoSectionLater',
                  'Due Later',
                  Icons.calendar_month_rounded,
                  Colors.blueGrey,
                ),
                ..._buildSection(
                  context,
                  l10n,
                  TodoBucket.noDate,
                  filteredActive,
                  'todoSectionNoDate',
                  'No Due Date',
                  Icons.access_time_rounded,
                  Colors.grey,
                ),
              if (done.isNotEmpty) ...[
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.green,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Completed Tasks (${done.length})',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ...done
                    .map(
                      (t) => _TodoCard(
                        task: t,
                        calc: calc,
                        now: now,
                        onToggleDone: (v) =>
                            ref.read(databaseProvider).todosDao.setDone(t.id, v),
                        onEdit: () => _editTask(context, t),
                        onDelete: () => _deleteTask(context, t),
                      ),
                    )
                    .toList(),
              ],
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buildSection(
    BuildContext context,
    AppLocalizations? l10n,
    TodoBucket bucket,
    List<TodoTaskView> active,
    String key,
    String title,
    IconData icon,
    Color color,
  ) {
    final now = DateTime.now().toUtc();
    final section = active
        .where((t) => calc.bucketFor(t, now) == bucket)
        .toList();
    if (section.isEmpty) return <Widget>[];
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
      ...section.map((t) => _TodoCard(
        task: t,
        calc: calc,
        now: now,
        onToggleDone: (v) => ref.read(databaseProvider).todosDao.setDone(t.id, v),
        onEdit: () => _editTask(context, t),
        onDelete: () => _deleteTask(context, t),
      )),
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
            title: Text('Delete Task?'),
            content: Text(
              'Delete “${task.title}”?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor:
                      Theme.of(context).colorScheme.onError,
                ),
                child: Text('Delete'),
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
  const _SummaryCard({required this.summary, required this.now});

  final TodoSummary summary;
  final DateTime now;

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
                    color: Colors.red,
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
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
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

    final dueText = task.dueAt == null
        ? null
        : _formatDue(task, now);

    return Card(
      child: ListTile(
        leading: Checkbox(
          value: task.isDone,
          onChanged: onToggleDone,
          activeColor: AppColors.green,
        ),
        title: Text(
          task.title,
          style: theme.textTheme.bodyMedium?.copyWith(
            decoration: task.isDone ? TextDecoration.lineThrough : null,
            color: task.isDone
                ? theme.colorScheme.onSurfaceVariant
                : null,
          ),
        ),
        subtitle: _SubtitleText(
          task: task,
          dueText: dueText,
          bucket: bucket,
        ),
        trailing: _TrailingActions(
          task: task,
          color: color,
          onDelete: onDelete,
          onEdit: onEdit,
        ),
      ),
    );
  }

  String _formatDue(TodoTaskView task, DateTime now) {
    final due = task.dueAt!;
    final today = DateTime.utc(now.year, now.month, now.day);
    final dueDay = DateTime.utc(due.year, due.month, due.day);
    if (dueDay.isAtSameMomentAs(today)) {
      final h = due.hour;
      final m = due.minute.toString().padLeft(2, '0');
      final ampm = h >= 12 ? 'PM' : 'AM';
      final displayH = h == 0 ? 12 : (h > 12 ? h - 12 : h);
      return 'Today $displayH:$m $ampm';
    }
    if (dueDay.isAtSameMomentAs(today.add(const Duration(days: 1)))) {
      return 'Tomorrow';
    }
    return '${_monthShort(due.month)} ${due.day}';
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
    required this.l10n,
  });

  final TodoTaskView task;
  final String? dueText;
  final TodoBucket bucket;
  final AppLocalizations? l10n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = <String>[];
    if (task.notes?.isNotEmpty == true) {
      parts.add(task.notes!);
    }
    if (dueText != null) {
      final when = switch (bucket) {
        TodoBucket.overdue => 'Overdue',
        TodoBucket.today => 'Today',
        TodoBucket.tomorrow => 'Tomorrow',
        TodoBucket.thisWeek => 'This week',
        TodoBucket.later => 'Later',
        _ => null,
      };
      parts.add('$when: $dueText');
    }
    final color = task.isDone
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.onSurfaceVariant;
    return Text(
      parts.isNotEmpty ? parts.join('  •  ') : '',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(color: color),
    );
  }
}

class _TrailingActions extends StatelessWidget {
  const _TrailingActions({
    required this.task,
    required this.color,
    required this.onDelete,
    required this.onEdit,
  });

  final TodoTaskView task;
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
          icon: Icon(Icons.delete_outline_rounded,
              color: theme.colorScheme.error, size: 18),
          tooltip: 'Delete task',
          onPressed: onDelete,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
        ),
      ],
    );
  }
}

class _FilterStrip extends StatelessWidget {
  const _FilterStrip({
    required this.query,
    required this.bucket,
    required this.onQueryChanged,
    required this.onBucketChanged,
    required this.onReset,
  });

  final String? query;
  final TodoBucket? bucket;
  final ValueChanged<String?> onQueryChanged;
  final ValueChanged<TodoBucket?> onBucketChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasFilter = (query != null && query!.trim().isNotEmpty) ||
        bucket != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasFilter)
            Row(
              children: [
                Expanded(
                  child: Text(
                    query ?? '',
                    style: theme.textTheme.bodyMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Spacer(),
                OutlinedButton(
                  onPressed: onReset,
                  child: Text('Reset'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
