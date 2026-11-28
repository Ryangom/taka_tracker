import 'package:flutter/material.dart';

/// A `< Month Year >` pill bar for switching the active month.
///
/// Emits a normalized first-of-month [DateTime] via [onChanged]. When
/// [allowAllTime] is `true` a trailing "All time" chip is shown; tapping it
/// emits `null`-equivalent by calling [onAllTime] if provided.
class MonthSelectorBar extends StatelessWidget {
  const MonthSelectorBar({
    super.key,
    required this.month,
    required this.onChanged,
    this.allowAllTime = false,
    this.onAllTime,
  });

  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final bool allowAllTime;
  final VoidCallback? onAllTime;

  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String get _label => '${_months[month.month - 1]} ${month.year}';

  void _shift(int delta) {
    final newMonth = DateTime(month.year, month.month + delta, 1);
    onChanged(newMonth);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            tooltip: 'Previous month',
            onPressed: () => _shift(-1),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => onChanged(DateTime(month.year, month.month, 1)),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Center(
                  child: Text(
                    _label,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            tooltip: 'Next month',
            onPressed: () => _shift(1),
          ),
          if (allowAllTime && onAllTime != null)
            TextButton(onPressed: onAllTime, child: const Text('All time')),
        ],
      ),
    );
  }
}

/// Formats a month label the same way as [MonthSelectorBar] for reuse.
String monthLabel(DateTime month) =>
    '${MonthSelectorBar._months[month.month - 1]} ${month.year}';