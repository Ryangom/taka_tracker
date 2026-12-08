import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../domain/calculators/amount_parser.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/form_help.dart';

class TodoFormSheet extends ConsumerStatefulWidget {
  const TodoFormSheet({super.key, this.editing});

  final TodoTaskView? editing;

  @override
  ConsumerState<TodoFormSheet> createState() => _TodoFormSheetState();
}

class _TodoFormSheetState extends ConsumerState<TodoFormSheet> {
  final _title = TextEditingController();
  final _notes = TextEditingController();

  DateTime? _dueDate;
  int? _dueTimeMinutes;
  TodoPriority _priority = TodoPriority.medium;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _title.text = e.title;
      _notes.text = e.notes ?? '';
      _dueDate = e.dueDate;
      _dueTimeMinutes = e.dueTimeMinutes;
      _priority = e.priority;
    } else {
      _dueDate = DateTime.now().toUtc();
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (_dueDate ?? DateTime.now()).toLocal(),
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked == null) return;
    setState(() => _dueDate = DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _pickTime() async {
    final initial = _dueTimeMinutes == null
        ? TimeOfDay.now()
        : TimeOfDay(
            hour: _dueTimeMinutes! ~/ 60,
            minute: _dueTimeMinutes! % 60,
          );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    setState(() => _dueTimeMinutes = picked.hour * 60 + picked.minute);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a task title.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(databaseProvider).todosDao.upsert(
            title: _title.text,
            notes: _notes.text,
            dueDate: _dueDate,
            dueTimeMinutes: _dueTimeMinutes,
            priority: _priority.name,
            id: widget.editing?.id,
          );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateLabel = _dueDate == null
        ? 'No due date'
        : DateFormat('d MMM yyyy').format(_dueDate!.toLocal());
    final timeLabel = _dueTimeMinutes == null
        ? 'No time'
        : '${(_dueTimeMinutes! ~/ 60).toString().padLeft(2, '0')}:${(_dueTimeMinutes! % 60).toString().padLeft(2, '0')}';

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormSheetHeader(
              title: widget.editing == null
                  ? ('Add Task')
                  : ('Edit Task'),
              subtitle: 'Plan a to-do with a due date and time. Completing it never '
                      'touches your money.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Title',
                prefixIcon: const Icon(Icons.title_rounded),
                hintText: 'e.g. Pay rent, Buy groceries',
                helperText: 'Short description of what you need to do.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Notes (optional)',
                prefixIcon: const Icon(Icons.sticky_note_2_outlined),
                hintText: 'e.g. details, links, context',
              ),
            ),
            const SizedBox(height: 12),
            FormFieldCaption(
              label: 'Due date',
              helper: 'Drives Overdue / Today / Tomorrow / This Week buckets.',
              child: OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text(dateLabel),
              ),
            ),
            const SizedBox(height: 8),
            FormFieldCaption(
              label: 'Due time (optional)',
              helper: 'Adds an exact time-of-day reminder within the due day.',
              child: OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule_rounded, size: 18),
                label: Text(timeLabel),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TodoPriority>(
              initialValue: _priority,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Priority',
                prefixIcon: const Icon(Icons.flag_outlined),
                helperText: 'High tasks sort first within each bucket.',
              ),
              items: TodoPriority.values
                  .map(
                    (p) => DropdownMenuItem(
                      value: p,
                      child: Text(p.name[0].toUpperCase() + p.name.substring(1)),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _priority = v ?? _priority),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
