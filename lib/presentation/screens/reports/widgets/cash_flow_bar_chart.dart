import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme.dart';
import '../../../../domain/calculators/money_format.dart';
import '../../../../domain/calculators/report_calculator.dart';

/// Grouped bar chart showing monthly Income, Expenses, and Debt Paid.
class CashFlowBarChart extends StatelessWidget {
  const CashFlowBarChart({super.key, required this.points});

  final List<MonthlyTrendPoint> points;

  static final DateFormat _monthFormat = DateFormat('MMM');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasData = points.any(
      (p) => p.income > 0 || p.expenses > 0 || p.debtPaid > 0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _LegendPill(label: 'Income', color: AppColors.green),
            _LegendPill(label: 'Expenses', color: AppColors.red),
            _LegendPill(label: 'Debt Paid', color: AppColors.amber),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 220,
          child: !hasData
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bar_chart_rounded,
                        size: 36,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No cash-flow activity in this period',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              : _buildChart(context),
        ),
      ],
    );
  }

  Widget _buildChart(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    var rawMaxTaka = 0.0;
    for (final p in points) {
      rawMaxTaka = math.max(rawMaxTaka, p.income / 100.0);
      rawMaxTaka = math.max(rawMaxTaka, p.expenses / 100.0);
      rawMaxTaka = math.max(rawMaxTaka, p.debtPaid / 100.0);
    }

    final interval = _niceInterval(rawMaxTaka);
    final maxY = math.max(
      interval,
      (rawMaxTaka / interval).ceilToDouble() * interval,
    );
    final rodWidth = points.length <= 6 ? 8.0 : 5.0;
    final barsSpace = points.length <= 6 ? 3.0 : 2.0;

    final groups = <BarChartGroupData>[
      for (var i = 0; i < points.length; i++)
        BarChartGroupData(
          x: i,
          barsSpace: barsSpace,
          barRods: [
            BarChartRodData(
              toY: points[i].income / 100.0,
              color: AppColors.green,
              width: rodWidth,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(3),
              ),
            ),
            BarChartRodData(
              toY: points[i].expenses / 100.0,
              color: AppColors.red,
              width: rodWidth,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(3),
              ),
            ),
            BarChartRodData(
              toY: points[i].debtPaid / 100.0,
              color: AppColors.amber,
              width: rodWidth,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(3),
              ),
            ),
          ],
        ),
    ];

    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        barGroups: groups,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: interval,
          getDrawingHorizontalLine: (double value) => FlLine(
            color: scheme.outlineVariant.withValues(alpha: 0.45),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: interval,
              getTitlesWidget: (double value, TitleMeta meta) {
                if (value > maxY + 0.001) return const SizedBox.shrink();
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  space: 6,
                  child: Text(
                    _formatCompactTaka(value),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (double value, TitleMeta meta) {
                final idx = value.round();
                if (idx < 0 || idx >= points.length) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  space: 6,
                  child: Text(
                    _monthFormat.format(points[idx].month),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          enabled: true,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (BarChartGroupData group) =>
                scheme.inverseSurface,
            tooltipRoundedRadius: 8,
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            getTooltipItem: (
              BarChartGroupData group,
              int groupIndex,
              BarChartRodData rod,
              int rodIndex,
            ) {
              if (groupIndex < 0 || groupIndex >= points.length) return null;
              final point = points[groupIndex];
              final label = switch (rodIndex) {
                0 => 'Income',
                1 => 'Expenses',
                _ => 'Debt Paid',
              };
              final paisa = switch (rodIndex) {
                0 => point.income,
                1 => point.expenses,
                _ => point.debtPaid,
              };
              return BarTooltipItem(
                '${_monthFormat.format(point.month)} · $label\n',
                TextStyle(
                  color: scheme.onInverseSurface.withValues(alpha: 0.8),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
                children: [
                  TextSpan(
                    text: MoneyFormat.takaWhole(paisa),
                    style: TextStyle(
                      color: scheme.onInverseSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  static double _niceInterval(double maxVal) {
    if (maxVal <= 0) return 1000;
    final rawStep = maxVal / 4;
    final magnitude = math.pow(10, (math.log(rawStep) / math.ln10).floor());
    final normalized = rawStep / magnitude;
    final double factor;
    if (normalized <= 1) {
      factor = 1;
    } else if (normalized <= 2) {
      factor = 2;
    } else if (normalized <= 2.5) {
      factor = 2.5;
    } else if (normalized <= 5) {
      factor = 5;
    } else {
      factor = 10;
    }
    return factor * magnitude.toDouble();
  }

  static String _formatCompactTaka(double taka) {
    final abs = taka.abs();
    final sign = taka < 0 ? '-' : '';
    if (abs == 0) return '0';
    if (abs >= 10000000) {
      return '$sign${_trimDecimal(abs / 10000000)}Cr';
    }
    if (abs >= 100000) {
      return '$sign${_trimDecimal(abs / 100000)}L';
    }
    if (abs >= 1000) {
      return '$sign${_trimDecimal(abs / 1000)}k';
    }
    return '$sign${abs.round()}';
  }

  static String _trimDecimal(double value) {
    if (value >= 10 || (value - value.roundToDouble()).abs() < 0.05) {
      return value.round().toString();
    }
    return value.toStringAsFixed(1);
  }
}

class _LegendPill extends StatelessWidget {
  const _LegendPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
