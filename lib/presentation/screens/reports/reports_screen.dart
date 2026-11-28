import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../data/export/pdf_report_service.dart';
import '../../../domain/calculators/monthly_calculator.dart';
import '../../../domain/calculators/report_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../providers.dart';
import '../../widgets/money_text.dart';
import '../../widgets/month_selector_bar.dart';
import '../../widgets/state_views.dart';
import 'widgets/cash_flow_bar_chart.dart';
import 'widgets/expense_donut_chart.dart';
import 'widgets/net_worth_line_chart.dart';

/// Monthly statement and interactive trend charts (cash flow, expense
/// breakdown, and net worth over 6M or 12M).
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  static const ReportCalculator _reportCalc = ReportCalculator();
  static const MonthlyCalculator _monthlyCalc = MonthlyCalculator();
  static const PdfReportService _pdfService = PdfReportService();
  static final DateFormat _pdfMonthFmt = DateFormat('yyyy-MM');

  int _monthsRange = 6;
  bool _exportingPdf = false;

  Future<void> _exportMonthlyPdf() async {
    if (_exportingPdf) return;
    setState(() => _exportingPdf = true);
    try {
      final month = ref.read(selectedMonthProvider);
      final snapshot = await ref.read(dashboardSnapshotProvider.future);
      final safeToSpend = await ref.read(safeToSpendProvider.future);
      final summary = await ref.read(monthlySummaryProvider.future);
      final txns = await ref.read(txnViewsProvider.future);
      final loans = await ref.read(upcomingLoansProvider.future);
      final accounts = await ref.read(accountBalancesProvider.future);
      final budgets = await ref.read(budgetWatchProvider.future);
      final settings = await ref.read(appSettingsProvider.future);

      final monthTxns = _reportCalc.txnsInMonth(txns, month);
      final expenses = _reportCalc.categoryBreakdown(monthTxns);

      final bytes = await _pdfService.buildMonthlyReportPdf(
        month: month,
        snapshot: snapshot,
        safeToSpend: safeToSpend,
        summary: summary,
        expenses: expenses,
        loans: loans,
        accounts: accounts,
        budgets: budgets,
        grouping: settings.numberGrouping,
      );

      final filename =
          'TakaTracker_Statement_${_pdfMonthFmt.format(month)}.pdf';
      await _pdfService.sharePdf(bytes, filename);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export monthly PDF: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _exportingPdf = false);
      }
    }
  }

  void _retry() {
    ref
      ..invalidate(txnViewsProvider)
      ..invalidate(accountViewsProvider)
      ..invalidate(loanViewsProvider)
      ..invalidate(savingsViewsProvider)
      ..invalidate(categoryViewsProvider)
      ..invalidate(appSettingsProvider);
  }

  Object? _firstError(List<AsyncValue<Object?>> states) {
    for (final s in states) {
      if (s.hasError) return s.error;
    }
    return null;
  }

  bool _anyLoadingWithoutData(List<AsyncValue<Object?>> states) {
    for (final s in states) {
      if (s.asData == null) return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final month = ref.watch(selectedMonthProvider);
    final txnsAsync = ref.watch(txnViewsProvider);
    final accountsAsync = ref.watch(accountViewsProvider);
    final loansAsync = ref.watch(loanViewsProvider);
    final savingsAsync = ref.watch(savingsViewsProvider);
    final categoriesAsync = ref.watch(categoryViewsProvider);
    final settingsAsync = ref.watch(appSettingsProvider);

    final allAsync = <AsyncValue<Object?>>[
      txnsAsync,
      accountsAsync,
      loansAsync,
      savingsAsync,
      categoriesAsync,
      settingsAsync,
    ];

    final error = _firstError(allAsync);
    final isLoading = error == null && _anyLoadingWithoutData(allAsync);

    Widget body;
    if (error != null) {
      body = ErrorStateView(
        message: 'Could not load reports: $error',
        onRetry: _retry,
      );
    } else if (isLoading) {
      body = ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: const [
          SkeletonCard(height: 220),
          SkeletonCard(height: 240),
          SkeletonCard(height: 240),
          SkeletonCard(height: 220),
        ],
      );
    } else {
      final txns = txnsAsync.asData!.value;
      final accounts = accountsAsync.asData!.value;
      final loans = loansAsync.asData!.value;
      final savings = savingsAsync.asData!.value;
      final categories = categoriesAsync.asData!.value;
      final settings = settingsAsync.asData!.value;

      final monthTxns = _reportCalc.txnsInMonth(txns, month);
      final income = _monthlyCalc.income(monthTxns);
      final expenses = _monthlyCalc.expenses(monthTxns);
      final debtPaid = _monthlyCalc.debtPaid(monthTxns);
      final netCashFlow = _monthlyCalc.netCashFlow(monthTxns);
      final savedNet = _monthlyCalc.savedNet(monthTxns);
      final leftAfterSavings = _monthlyCalc.leftAfterSavings(monthTxns);
      final savingsRatePerMille = _monthlyCalc.savingsRatePerMille(monthTxns);

      final trendPoints = _reportCalc.monthlyTrend(
        txns,
        month,
        months: _monthsRange,
      );
      final expenseSlices = _reportCalc.categoryBreakdown(monthTxns);
      final categoryMap = <String, CategoryView>{
        for (final c in categories) c.name: c,
      };
      final netWorthPoints = _reportCalc.netWorthTrend(
        accounts: accounts,
        goals: savings,
        loans: loans,
        txns: txns,
        trackingStart: settings.trackingStartDate,
        endMonth: month,
        months: _monthsRange,
      );

      body = ListView(
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 24),
        children: [
          _MonthlyStatementCard(
            monthLabelText: monthLabel(month),
            income: income,
            expenses: expenses,
            debtPaid: debtPaid,
            netCashFlow: netCashFlow,
            savedNet: savedNet,
            leftAfterSavings: leftAfterSavings,
            savingsRatePerMille: savingsRatePerMille,
          ),
          _ReportChartCard(
            title: 'Cash Flow Trend',
            subtitle: 'Last $_monthsRange months',
            child: CashFlowBarChart(points: trendPoints),
          ),
          _ReportChartCard(
            title: 'Expense Breakdown',
            subtitle: monthLabel(month),
            child: ExpenseDonutChart(
              slices: expenseSlices,
              categoryMap: categoryMap,
            ),
          ),
          _ReportChartCard(
            title: 'Net Worth Trend',
            subtitle: 'Last $_monthsRange months',
            child: NetWorthLineChart(points: netWorthPoints),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            icon: _exportingPdf
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
            tooltip: 'Export Monthly PDF',
            onPressed: _exportingPdf ? null : _exportMonthlyPdf,
          ),
        ],
      ),
      body: Column(
        children: [
          MonthSelectorBar(
            month: month,
            onChanged: (m) => ref.read(selectedMonthProvider.notifier).set(m),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Trend range',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment<int>(value: 6, label: Text('6M')),
                    ButtonSegment<int>(value: 12, label: Text('12M')),
                  ],
                  selected: {_monthsRange},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      setState(() => _monthsRange = selection.first);
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _MonthlyStatementCard extends StatelessWidget {
  const _MonthlyStatementCard({
    required this.monthLabelText,
    required this.income,
    required this.expenses,
    required this.debtPaid,
    required this.netCashFlow,
    required this.savedNet,
    required this.leftAfterSavings,
    required this.savingsRatePerMille,
  });

  final String monthLabelText;
  final int income;
  final int expenses;
  final int debtPaid;
  final int netCashFlow;
  final int savedNet;
  final int leftAfterSavings;
  final int savingsRatePerMille;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rateText = '${(savingsRatePerMille / 10).toStringAsFixed(1)}%';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Monthly Statement',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  monthLabelText,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _StatementMoneyRow(
              label: 'Income',
              paisa: income,
              valueColor: AppColors.income,
            ),
            _StatementMoneyRow(
              label: 'Expenses',
              paisa: expenses,
              valueColor: AppColors.expense,
            ),
            _StatementMoneyRow(
              label: 'Debt Paid',
              paisa: debtPaid,
              valueColor: AppColors.debt,
            ),
            const Divider(height: 20),
            _StatementMoneyRow(
              label: 'Net Cash Flow',
              paisa: netCashFlow,
              showSign: true,
              colorizeBySign: true,
              emphasized: true,
            ),
            _StatementMoneyRow(
              label: 'Saved Net',
              paisa: savedNet,
              valueColor: AppColors.savings,
            ),
            _StatementMoneyRow(
              label: 'Left After Savings',
              paisa: leftAfterSavings,
              showSign: true,
              colorizeBySign: true,
              emphasized: true,
            ),
            const Divider(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Savings Rate',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    rateText,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatementMoneyRow extends StatelessWidget {
  const _StatementMoneyRow({
    required this.label,
    required this.paisa,
    this.valueColor,
    this.showSign = false,
    this.colorizeBySign = false,
    this.emphasized = false,
  });

  final String label;
  final int paisa;
  final Color? valueColor;
  final bool showSign;
  final bool colorizeBySign;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = emphasized
        ? theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)
        : theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          );
    final valueStyle = TextStyle(
      fontWeight: emphasized ? FontWeight.w800 : FontWeight.w700,
      color: colorizeBySign ? null : valueColor,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
          const SizedBox(width: 12),
          MoneyText(
            paisa: paisa,
            showSign: showSign,
            colorizeBySign: colorizeBySign,
            style: valueStyle,
          ),
        ],
      ),
    );
  }
}

class _ReportChartCard extends StatelessWidget {
  const _ReportChartCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  subtitle,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
