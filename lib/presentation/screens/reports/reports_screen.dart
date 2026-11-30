import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../data/export/pdf_report_service.dart';
import '../../../domain/calculators/monthly_calculator.dart';
import '../../../domain/calculators/report_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/app_icons.dart';
import '../../widgets/money_text.dart';
import '../../widgets/month_selector_bar.dart';
import '../../widgets/responsive_layout.dart';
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
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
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
      final prevMonth = DateTime(month.year, month.month - 1, 1);
      final prevMonthExpenses =
          _monthlyCalc.expenses(_reportCalc.txnsInMonth(txns, prevMonth));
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

      void openCategoryTransactions(String category) {
        final router = GoRouter.maybeOf(context);
        if (router == null) return;
        ref.read(transactionFilterProvider.notifier).set(
              TransactionFilter(
                month: DateTime(month.year, month.month, 1),
                types: const {TransactionType.expense},
                category: category,
              ),
            );
        router.go('/transactions');
      }

      body = ListView(
        padding: EdgeInsets.zero,
        children: [
          ResponsiveGrid(
            phoneColumns: 1,
            tabletColumns: 2,
            desktopColumns: 2,
            spacing: 12,
            runSpacing: 12,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            children: [
              _MonthlyStatementCard(
                monthLabelText: monthLabel(month),
                income: income,
                expenses: expenses,
                prevMonthExpenses: prevMonthExpenses,
                debtPaid: debtPaid,
                netCashFlow: netCashFlow,
                savedNet: savedNet,
                leftAfterSavings: leftAfterSavings,
                savingsRatePerMille: savingsRatePerMille,
              ),
              _ReportChartCard(
                title: l10n?.reportsCashFlowTrend ?? 'Cash Flow Trend',
                subtitle: 'Last $_monthsRange months',
                icon: Icons.bar_chart_rounded,
                accent: AppColors.teal,
                child: CashFlowBarChart(points: trendPoints),
              ),
              _ReportChartCard(
                title: l10n?.reportsExpenseBreakdown ?? 'Expense Breakdown',
                subtitle: monthLabel(month),
                icon: Icons.donut_large_rounded,
                accent: AppColors.amber,
                child: ExpenseDonutChart(
                  slices: expenseSlices,
                  categoryMap: categoryMap,
                  onCategoryTap: openCategoryTransactions,
                ),
              ),
              _ReportChartCard(
                title: l10n?.reportsNetWorthTrend ?? 'Net Worth Trend',
                subtitle: 'Last $_monthsRange months',
                icon: Icons.show_chart_rounded,
                accent: AppColors.green,
                child: NetWorthLineChart(points: netWorthPoints),
              ),
            ],
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.reportsTitle ?? 'Reports'),
        actions: [
          IconButton(
            icon: _exportingPdf
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
            tooltip: l10n?.reportsExportPdf ?? 'Export Monthly PDF',
            onPressed: _exportingPdf ? null : _exportMonthlyPdf,
          ),
        ],
      ),
      body: ResponsiveCenter(
        maxWidth: 1080,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MonthSelectorBar(
              month: month,
              onChanged: (m) =>
                  ref.read(selectedMonthProvider.notifier).set(m),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n?.reportsTrendRange ?? 'Trend range',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
      ),
    );
  }
}

class _MonthlyStatementCard extends StatelessWidget {
  const _MonthlyStatementCard({
    required this.monthLabelText,
    required this.income,
    required this.expenses,
    this.prevMonthExpenses = 0,
    required this.debtPaid,
    required this.netCashFlow,
    required this.savedNet,
    required this.leftAfterSavings,
    required this.savingsRatePerMille,
  });

  final String monthLabelText;
  final int income;
  final int expenses;
  final int prevMonthExpenses;
  final int debtPaid;
  final int netCashFlow;
  final int savedNet;
  final int leftAfterSavings;
  final int savingsRatePerMille;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final rateText = '${(savingsRatePerMille / 10).toStringAsFixed(1)}%';

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TintedIconBadge(
                  icon: Icons.receipt_long_outlined,
                  color: theme.colorScheme.primary,
                  size: 32,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n?.reportsMonthlyStatement ?? 'Monthly Statement',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
              icon: Icons.south_west_rounded,
              iconColor: AppColors.income,
              label: l10n?.typeIncome ?? 'Income',
              paisa: income,
              valueColor: AppColors.income,
            ),
            _StatementMoneyRow(
              icon: Icons.north_east_rounded,
              iconColor: AppColors.expense,
              label: l10n?.homeExpenses ?? 'Expenses',
              paisa: expenses,
              valueColor: AppColors.expense,
            ),
            if (prevMonthExpenses > 0) ...[
              Padding(
                padding: const EdgeInsets.only(left: 25, bottom: 4),
                child: Builder(
                  builder: (context) {
                    final diff = expenses - prevMonthExpenses;
                    final pct = ((diff.abs() / prevMonthExpenses) * 100).round();
                    final isHigher = diff > 0;
                    final color = isHigher ? AppColors.red : AppColors.green;
                    final arrow = diff == 0 ? '•' : (isHigher ? '↑' : '↓');
                    final label = diff == 0
                        ? 'Same as last month'
                        : '$arrow $pct% vs last month';
                    return Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: diff == 0
                            ? theme.colorScheme.onSurfaceVariant
                            : color,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
              ),
            ],
            _StatementMoneyRow(
              icon: Icons.event_repeat_rounded,
              iconColor: AppColors.debt,
              label: l10n?.reportsDebtPaid ?? 'Debt Paid',
              paisa: debtPaid,
              valueColor: AppColors.debt,
            ),
            const Divider(height: 20),
            _StatementMoneyRow(
              icon: Icons.account_balance_wallet_outlined,
              iconColor:
                  netCashFlow >= 0 ? AppColors.income : AppColors.expense,
              label: l10n?.reportsNetCashFlow ?? 'Net Cash Flow',
              paisa: netCashFlow,
              showSign: true,
              colorizeBySign: true,
              emphasized: true,
            ),
            _StatementMoneyRow(
              icon: Icons.savings_outlined,
              iconColor: AppColors.savings,
              label: l10n?.reportsSavedNet ?? 'Saved Net',
              paisa: savedNet,
              valueColor: AppColors.savings,
            ),
            _StatementMoneyRow(
              icon: Icons.bolt_rounded,
              iconColor:
                  leftAfterSavings >= 0 ? AppColors.income : AppColors.expense,
              label: l10n?.reportsLeftAfterSavings ?? 'Left After Savings',
              paisa: leftAfterSavings,
              showSign: true,
              colorizeBySign: true,
              emphasized: true,
            ),
            const Divider(height: 20),
            Row(
              children: [
                const Icon(
                  Icons.percent_rounded,
                  size: 17,
                  color: AppColors.teal,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n?.reportsSavingsRate ?? 'Savings Rate',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
    required this.icon,
    required this.label,
    required this.paisa,
    this.iconColor,
    this.valueColor,
    this.showSign = false,
    this.colorizeBySign = false,
    this.emphasized = false,
  });

  final IconData icon;
  final Color? iconColor;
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
          Icon(
            icon,
            size: 17,
            color: iconColor ?? valueColor ?? theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
          const SizedBox(width: 8),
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
    required this.icon,
    required this.child,
    this.accent,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color? accent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TintedIconBadge(
                  icon: icon,
                  color: accent ?? theme.colorScheme.primary,
                  size: 32,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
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
