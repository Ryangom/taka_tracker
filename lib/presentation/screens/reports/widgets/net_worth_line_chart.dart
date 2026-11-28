import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme.dart';
import '../../../../domain/calculators/money_format.dart';
import '../../../../domain/calculators/report_calculator.dart';

/// Smooth line chart showing estimated end-of-month net worth over time.
class NetWorthLineChart extends StatelessWidget {
  const NetWorthLineChart({super.key, required this.points});

  final List<NetWorthPoint> points;

  static final DateFormat _monthFormat = DateFormat('MMM');
  static final DateFormat _tooltipMonthFormat = DateFormat('MMM yyyy');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SizedBox(
      height: 200,
      child: points.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.show_chart_rounded,
                    size: 36,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No net worth data available',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          : _buildChart(context),
    );
  }

  Widget _buildChart(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final values = points.map((p) => p.netWorth / 100.0).toList();
    var minVal = values.first;
    var maxVal = values.first;
    for (final v in values) {
      if (v < minVal) minVal = v;
      if (v > maxVal) maxVal = v;
    }

    final showZeroLine = minVal < 0 || (minVal <= 0 && maxVal >= 0);

    double minY;
    double maxY;
    if ((maxVal - minVal).abs() < 0.001) {
      if (minVal == 0) {
        minY = -1000;
        maxY = 1000;
      } else if (minVal > 0) {
        final pad = math.max(minVal * 0.2, 100.0);
        minY = math.max(0.0, minVal - pad);
        maxY = minVal + pad;
      } else {
        final pad = math.max(minVal.abs() * 0.2, 100.0);
        minY = minVal - pad;
        maxY = 0.0;
      }
    } else {
      final span = maxVal - minVal;
      final pad = span * 0.15;
      minY = minVal - pad;
      maxY = maxVal + pad;
      if (minVal >= 0 && minY < 0) {
        minY = 0;
      }
      if (showZeroLine && maxY < 0) {
        maxY = 0;
      }
    }

    final interval = _niceInterval(maxY - minY);
    minY = (minY / interval).floorToDouble() * interval;
    maxY = (maxY / interval).ceilToDouble() * interval;
    if ((maxY - minY).abs() < 0.001) {
      maxY = minY + interval;
    }

    final spots = <FlSpot>[
      for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i]),
    ];

    final minX = points.length == 1 ? -0.5 : 0.0;
    final maxX = points.length == 1 ? 0.5 : (points.length - 1).toDouble();

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
        clipData: const FlClipData.all(),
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
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            if (showZeroLine)
              HorizontalLine(
                y: 0,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.55),
                strokeWidth: 1.2,
                dashArray: const [6, 4],
              ),
          ],
        ),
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
              reservedSize: 48,
              interval: interval,
              getTitlesWidget: (double value, TitleMeta meta) {
                if (value < minY - 0.001 || value > maxY + 0.001) {
                  return const SizedBox.shrink();
                }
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
              interval: 1,
              getTitlesWidget: (double value, TitleMeta meta) {
                final idx = value.round();
                if ((value - idx).abs() > 0.01 ||
                    idx < 0 ||
                    idx >= points.length) {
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
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: points.length > 1,
            preventCurveOverShooting: true,
            color: AppColors.teal,
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (
                FlSpot spot,
                double percent,
                LineChartBarData barData,
                int index,
              ) =>
                  FlDotCirclePainter(
                radius: 3.5,
                color: AppColors.teal,
                strokeWidth: 2,
                strokeColor: theme.cardColor,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.teal.withValues(alpha: 0.24),
                  AppColors.teal.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (LineBarSpot touchedSpot) =>
                scheme.inverseSurface,
            tooltipRoundedRadius: 8,
            tooltipPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            getTooltipItems: (List<LineBarSpot> touchedSpots) {
              return touchedSpots.map((spot) {
                final idx = spot.x.round();
                if (idx < 0 || idx >= points.length) return null;
                final point = points[idx];
                return LineTooltipItem(
                  '${_tooltipMonthFormat.format(point.month)}\n',
                  TextStyle(
                    color: scheme.onInverseSurface.withValues(alpha: 0.8),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                  children: [
                    TextSpan(
                      text: MoneyFormat.takaWhole(point.netWorth),
                      style: TextStyle(
                        color: scheme.onInverseSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                );
              }).toList();
            },
          ),
        ),
      ),
    );
  }

  static double _niceInterval(double span) {
    if (span <= 0) return 1000;
    final rawStep = span / 4;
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
