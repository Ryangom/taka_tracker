import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../domain/calculators/report_calculator.dart';
import '../../../../domain/entities/entities.dart';
import '../../../widgets/category_badge.dart';
import '../../../widgets/money_text.dart';

/// Interactive donut chart breaking down monthly expenses by category,
/// paired with a ranked legend below.
class ExpenseDonutChart extends StatefulWidget {
  const ExpenseDonutChart({
    super.key,
    required this.slices,
    this.categoryMap = const {},
    this.onCategoryTap,
  });

  final List<CategorySlice> slices;
  final Map<String, CategoryView> categoryMap;
  final ValueChanged<String>? onCategoryTap;

  @override
  State<ExpenseDonutChart> createState() => _ExpenseDonutChartState();
}

class _ExpenseDonutChartState extends State<ExpenseDonutChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant ExpenseDonutChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = _selectedIndex;
    if (selected != null && selected >= widget.slices.length) {
      _selectedIndex = null;
    }
  }

  Color _colorForSlice(CategorySlice slice) {
    final cat = widget.categoryMap[slice.category];
    if (cat != null) {
      return CategoryIconCatalog.colorFor(cat.colorValue);
    }
    return CategoryIconCatalog.colorForName(slice.category);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (widget.slices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.pie_chart_outline_rounded,
                size: 36,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 8),
              Text(
                'No expenses this month',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final totalPaisa = widget.slices.fold<int>(0, (sum, s) => sum + s.amount);
    final selectedSlice =
        _selectedIndex != null && _selectedIndex! < widget.slices.length
            ? widget.slices[_selectedIndex!]
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 210,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 62,
                  startDegreeOffset: -90,
                  pieTouchData: PieTouchData(
                    touchCallback: (
                      FlTouchEvent event,
                      PieTouchResponse? response,
                    ) {
                      if (!event.isInterestedForInteractions) return;
                      if (event is FlTapUpEvent) {
                        final idx = response?.touchedSection?.touchedSectionIndex;
                        setState(() {
                          if (idx == null ||
                              idx < 0 ||
                              idx >= widget.slices.length) {
                            _selectedIndex = null;
                          } else {
                            _selectedIndex = _selectedIndex == idx ? null : idx;
                          }
                        });
                      }
                    },
                  ),
                  sections: [
                    for (var i = 0; i < widget.slices.length; i++)
                      _buildSection(
                        widget.slices[i],
                        isSelected: _selectedIndex == i,
                      ),
                  ],
                ),
              ),
              IgnorePointer(
                child: SizedBox(
                  width: 112,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        selectedSlice?.category ?? 'Total',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: MoneyText(
                          paisa: selectedSlice?.amount ?? totalPaisa,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      if (selectedSlice != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${(selectedSlice.share * 100).round()}%',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _colorForSlice(selectedSlice),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < widget.slices.length; i++)
          _LegendRow(
            slice: widget.slices[i],
            color: _colorForSlice(widget.slices[i]),
            isSelected: _selectedIndex == i,
            showChevron: widget.onCategoryTap != null,
            onTap: () {
              final wasSelected = _selectedIndex == i;
              setState(() {
                _selectedIndex = wasSelected ? null : i;
              });
              if (widget.onCategoryTap != null) {
                widget.onCategoryTap!(widget.slices[i].category);
              }
            },
          ),
      ],
    );
  }

  PieChartSectionData _buildSection(
    CategorySlice slice, {
    required bool isSelected,
  }) {
    final color = _colorForSlice(slice);
    return PieChartSectionData(
      value: slice.amount.toDouble(),
      color: color,
      radius: isSelected ? 34 : 26,
      showTitle: false,
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.slice,
    required this.color,
    required this.isSelected,
    required this.onTap,
    this.showChevron = false,
  });

  final CategorySlice slice;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pct = (slice.share * 100).round();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                slice.category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$pct%',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 12),
            MoneyText(
              paisa: slice.amount,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (showChevron) ...[
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
