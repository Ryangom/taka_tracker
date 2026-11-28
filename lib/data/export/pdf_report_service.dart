import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../domain/calculators/budget_calculator.dart';
import '../../domain/calculators/loan_calculator.dart';
import '../../domain/calculators/report_calculator.dart';
import '../../presentation/providers.dart';

/// Builds, previews, and shares branded A4 monthly financial statements as PDF.
///
/// Built-in PDF Helvetica lacks the Unicode `৳` (U+09F3) glyph, so all monetary
/// values use an ASCII `BDT ` prefix with locale number grouping (`en_IN` or
/// `en_US`) to guarantee crisp rendering across every PDF viewer.
class PdfReportService {
  const PdfReportService();

  static const PdfColor _navy = PdfColor.fromInt(0xFF12263F);
  static const PdfColor _teal = PdfColor.fromInt(0xFF0F8B8D);
  static const PdfColor _green = PdfColor.fromInt(0xFF1E8E5A);
  static const PdfColor _red = PdfColor.fromInt(0xFFC0392B);
  static const PdfColor _amber = PdfColor.fromInt(0xFFD98E04);
  static const PdfColor _lightGrey = PdfColor.fromInt(0xFFF4F6F8);
  static const PdfColor _mint = PdfColor.fromInt(0xFFE6F4F1);
  static const PdfColor _borderGrey = PdfColor.fromInt(0xFFD8E0E8);
  static const PdfColor _mutedText = PdfColor.fromInt(0xFF5A6B7C);
  static const PdfColor _darkText = PdfColor.fromInt(0xFF1B2A3A);

  static const String _indianPattern = '#,##,##0.##';
  static const String _westernPattern = '#,##0.##';

  /// Generates a branded A4 monthly financial statement PDF as raw bytes.
  Future<Uint8List> buildMonthlyReportPdf({
    required DateTime month,
    required DashboardSnapshot snapshot,
    required int safeToSpend,
    required MonthlySummary summary,
    required List<CategorySlice> expenses,
    required List<LoanProgress> loans,
    required List<AccountBalance> accounts,
    required List<BudgetWatchItem> budgets,
    String grouping = 'en_IN',
  }) async {
    final doc = pw.Document(
      title: 'Taka Tracker - Monthly Financial Statement',
      author: 'Taka Tracker',
    );

    final monthLabel = DateFormat('MMMM yyyy').format(month);
    final generatedLabel = DateFormat('dd MMM yyyy').format(DateTime.now());
    final creditCards =
        accounts.where((a) => a.account.type.isCreditCard).toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 32),
        footer: (context) => _buildFooter(context),
        build: (context) => [
          _buildHeaderBand(
            monthLabel: monthLabel,
            generatedLabel: generatedLabel,
          ),
          pw.SizedBox(height: 16),
          _buildSectionTitle('Financial Snapshot'),
          pw.SizedBox(height: 8),
          _buildKpiGrid(
            snapshot: snapshot,
            safeToSpend: safeToSpend,
            grouping: grouping,
          ),
          pw.SizedBox(height: 18),
          _buildSectionTitle('Monthly Cash Flow'),
          pw.SizedBox(height: 8),
          _buildCashFlowTable(summary: summary, grouping: grouping),
          pw.SizedBox(height: 18),
          _buildSectionTitle('Top Expense Categories'),
          pw.SizedBox(height: 8),
          _buildExpensesSection(expenses: expenses, grouping: grouping),
          if (loans.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            _buildSectionTitle('Loans & EMI Status'),
            pw.SizedBox(height: 8),
            _buildLoansTable(loans: loans, grouping: grouping),
          ],
          if (creditCards.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            _buildSectionTitle('Credit Card Utilization'),
            pw.SizedBox(height: 8),
            _buildCreditCardsTable(
              creditCards: creditCards,
              grouping: grouping,
            ),
          ],
          if (budgets.isNotEmpty) ...[
            pw.SizedBox(height: 18),
            _buildSectionTitle('Budget Performance'),
            pw.SizedBox(height: 8),
            _buildBudgetsTable(budgets: budgets, grouping: grouping),
          ],
        ],
      ),
    );

    return doc.save();
  }

  /// Opens the platform share sheet with the generated PDF.
  Future<void> sharePdf(Uint8List bytes, String filename) async {
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  /// Opens the native print / preview sheet for the generated PDF.
  Future<void> previewPdf(Uint8List bytes, String filename) async {
    await Printing.layoutPdf(
      name: filename,
      onLayout: (_) async => bytes,
    );
  }

  pw.Widget _buildHeaderBand({
    required String monthLabel,
    required String generatedLabel,
  }) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: const pw.BoxDecoration(
        color: _navy,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Taka Tracker - Monthly Financial Statement',
            style: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 16,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Statement Period: $monthLabel',
                style: const pw.TextStyle(
                  color: _mint,
                  fontSize: 10,
                ),
              ),
              pw.Text(
                'Generated: $generatedLabel',
                style: const pw.TextStyle(
                  color: PdfColors.grey300,
                  fontSize: 9,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _buildSectionTitle(String title) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: _teal, width: 1.2),
        ),
      ),
      child: pw.Text(
        title,
        style: pw.TextStyle(
          color: _navy,
          fontSize: 12,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  pw.Widget _buildKpiGrid({
    required DashboardSnapshot snapshot,
    required int safeToSpend,
    required String grouping,
  }) {
    return pw.Column(
      children: [
        pw.Row(
          children: [
            pw.Expanded(
              child: _buildKpiCard(
                label: 'Net Position',
                value: _formatBdt(snapshot.netPosition, grouping),
                accent: snapshot.netPosition >= 0 ? _green : _red,
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: _buildKpiCard(
                label: 'Safe to Spend',
                value: _formatBdt(safeToSpend, grouping),
                accent: safeToSpend >= 0 ? _teal : _red,
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: _buildKpiCard(
                label: 'Cash & Bank',
                value: _formatBdt(snapshot.cashAndBank, grouping),
                accent: _navy,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          children: [
            pw.Expanded(
              child: _buildKpiCard(
                label: 'Credit Card Owed',
                value: _formatBdt(snapshot.cardOwed, grouping),
                accent: snapshot.cardOwed > 0 ? _red : _mutedText,
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: _buildKpiCard(
                label: 'EMI Outstanding',
                value: _formatBdt(snapshot.emiOutstanding, grouping),
                accent: snapshot.emiOutstanding > 0 ? _amber : _mutedText,
              ),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: _buildKpiCard(
                label: 'Total Savings',
                value: _formatBdt(snapshot.totalSavings, grouping),
                accent: _teal,
              ),
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildKpiCard({
    required String label,
    required String value,
    required PdfColor accent,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: pw.BoxDecoration(
        color: _lightGrey,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: _borderGrey, width: 0.6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: const pw.TextStyle(
              color: _mutedText,
              fontSize: 8.5,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            value,
            style: pw.TextStyle(
              color: accent,
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildCashFlowTable({
    required MonthlySummary summary,
    required String grouping,
  }) {
    final savingsRate =
        '${(summary.savingsRatePerMille / 10).toStringAsFixed(1)}%';
    final rows = <(String, String, PdfColor)>[
      ('Income', _formatBdt(summary.income, grouping), _green),
      ('Expenses', _formatBdt(summary.expenses, grouping), _red),
      ('Debt Paid', _formatBdt(summary.debtPaid, grouping), _amber),
      (
        'Net Cash Flow',
        _formatBdt(summary.netCashFlow, grouping),
        summary.netCashFlow >= 0 ? _green : _red,
      ),
      (
        'Net Saved',
        _formatBdt(summary.savedNet, grouping),
        summary.savedNet >= 0 ? _teal : _red,
      ),
      ('Savings Rate', savingsRate, _navy),
    ];

    return pw.Table(
      border: pw.TableBorder.all(color: _borderGrey, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.4),
        1: pw.FlexColumnWidth(1.6),
      },
      children: [
        _buildTableHeaderRow(
          const ['Metric', 'Amount'],
          alignments: const [pw.Alignment.centerLeft, pw.Alignment.centerRight],
        ),
        for (var i = 0; i < rows.length; i++)
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? _lightGrey : PdfColors.white,
            ),
            children: [
              _cell(
                rows[i].$1,
                bold: i == 3,
              ),
              _cell(
                rows[i].$2,
                align: pw.Alignment.centerRight,
                color: rows[i].$3,
                bold: true,
              ),
            ],
          ),
      ],
    );
  }

  pw.Widget _buildExpensesSection({
    required List<CategorySlice> expenses,
    required String grouping,
  }) {
    if (expenses.isEmpty) {
      return pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: pw.BoxDecoration(
          color: _lightGrey,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
          border: pw.Border.all(color: _borderGrey, width: 0.5),
        ),
        child: pw.Text(
          'No expenses recorded this month.',
          style: const pw.TextStyle(
            color: _mutedText,
            fontSize: 9.5,
          ),
        ),
      );
    }

    final totalAmount = expenses.fold<int>(0, (sum, e) => sum + e.amount);

    return pw.Table(
      border: pw.TableBorder.all(color: _borderGrey, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.6),
        1: pw.FlexColumnWidth(1.5),
        2: pw.FlexColumnWidth(1.0),
      },
      children: [
        _buildTableHeaderRow(
          const ['Category', 'Amount', 'Share'],
          alignments: const [
            pw.Alignment.centerLeft,
            pw.Alignment.centerRight,
            pw.Alignment.centerRight,
          ],
        ),
        for (var i = 0; i < expenses.length; i++)
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? _lightGrey : PdfColors.white,
            ),
            children: [
              _cell(_sanitizeAscii(expenses[i].category)),
              _cell(
                _formatBdt(expenses[i].amount, grouping),
                align: pw.Alignment.centerRight,
              ),
              _cell(
                '${(expenses[i].share * 100).toStringAsFixed(1)}%',
                align: pw.Alignment.centerRight,
                color: _mutedText,
              ),
            ],
          ),
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _mint),
          children: [
            _cell('Total', bold: true, color: _navy),
            _cell(
              _formatBdt(totalAmount, grouping),
              align: pw.Alignment.centerRight,
              bold: true,
              color: _navy,
            ),
            _cell(
              '100.0%',
              align: pw.Alignment.centerRight,
              bold: true,
              color: _navy,
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildLoansTable({
    required List<LoanProgress> loans,
    required String grouping,
  }) {
    return pw.Table(
      border: pw.TableBorder.all(color: _borderGrey, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.2),
        1: pw.FlexColumnWidth(1.3),
        2: pw.FlexColumnWidth(0.9),
        3: pw.FlexColumnWidth(1.4),
        4: pw.FlexColumnWidth(1.0),
      },
      children: [
        _buildTableHeaderRow(
          const ['Name', 'Monthly EMI', 'Paid/Total', 'Outstanding', 'Status'],
          alignments: const [
            pw.Alignment.centerLeft,
            pw.Alignment.centerRight,
            pw.Alignment.center,
            pw.Alignment.centerRight,
            pw.Alignment.center,
          ],
        ),
        for (var i = 0; i < loans.length; i++)
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? _lightGrey : PdfColors.white,
            ),
            children: [
              _cell(_sanitizeAscii(loans[i].loan.name)),
              _cell(
                _formatBdt(loans[i].loan.monthlyEmi, grouping),
                align: pw.Alignment.centerRight,
              ),
              _cell(
                '${loans[i].paid}/${loans[i].loan.installmentsRemainingAtStart}',
                align: pw.Alignment.center,
              ),
              _cell(
                _formatBdt(loans[i].outstanding, grouping),
                align: pw.Alignment.centerRight,
                bold: true,
              ),
              _cell(
                loans[i].status.label,
                align: pw.Alignment.center,
                color: _loanStatusColor(loans[i].status),
                bold: true,
              ),
            ],
          ),
      ],
    );
  }

  pw.Widget _buildCreditCardsTable({
    required List<AccountBalance> creditCards,
    required String grouping,
  }) {
    return pw.Table(
      border: pw.TableBorder.all(color: _borderGrey, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.2),
        1: pw.FlexColumnWidth(1.4),
        2: pw.FlexColumnWidth(1.4),
        3: pw.FlexColumnWidth(1.1),
      },
      children: [
        _buildTableHeaderRow(
          const ['Card', 'Owed', 'Limit', 'Utilization'],
          alignments: const [
            pw.Alignment.centerLeft,
            pw.Alignment.centerRight,
            pw.Alignment.centerRight,
            pw.Alignment.centerRight,
          ],
        ),
        for (var i = 0; i < creditCards.length; i++)
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? _lightGrey : PdfColors.white,
            ),
            children: [
              _cell(_sanitizeAscii(creditCards[i].account.name)),
              _cell(
                _formatBdt(creditCards[i].cardOwed, grouping),
                align: pw.Alignment.centerRight,
                color: creditCards[i].cardOwed > 0 ? _red : _darkText,
              ),
              _cell(
                creditCards[i].account.creditLimit != null
                    ? _formatBdt(creditCards[i].account.creditLimit!, grouping)
                    : '-',
                align: pw.Alignment.centerRight,
              ),
              _cell(
                creditCards[i].utilization != null
                    ? '${(creditCards[i].utilization! * 100).toStringAsFixed(1)}%'
                    : '-',
                align: pw.Alignment.centerRight,
                color: _utilizationColor(creditCards[i].utilization),
                bold: true,
              ),
            ],
          ),
      ],
    );
  }

  pw.Widget _buildBudgetsTable({
    required List<BudgetWatchItem> budgets,
    required String grouping,
  }) {
    return pw.Table(
      border: pw.TableBorder.all(color: _borderGrey, width: 0.5),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.4),
        1: pw.FlexColumnWidth(1.4),
        2: pw.FlexColumnWidth(1.4),
        3: pw.FlexColumnWidth(1.0),
      },
      children: [
        _buildTableHeaderRow(
          const ['Category', 'Budget', 'Spent', 'Status'],
          alignments: const [
            pw.Alignment.centerLeft,
            pw.Alignment.centerRight,
            pw.Alignment.centerRight,
            pw.Alignment.center,
          ],
        ),
        for (var i = 0; i < budgets.length; i++)
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? _lightGrey : PdfColors.white,
            ),
            children: [
              _cell(_sanitizeAscii(budgets[i].line.category)),
              _cell(
                _formatBdt(budgets[i].line.monthlyBudget, grouping),
                align: pw.Alignment.centerRight,
              ),
              _cell(
                _formatBdt(budgets[i].spent, grouping),
                align: pw.Alignment.centerRight,
              ),
              _cell(
                budgets[i].status.label,
                align: pw.Alignment.center,
                color: _budgetStatusColor(budgets[i].status),
                bold: true,
              ),
            ],
          ),
      ],
    );
  }

  pw.TableRow _buildTableHeaderRow(
    List<String> headers, {
    required List<pw.Alignment> alignments,
  }) {
    return pw.TableRow(
      decoration: const pw.BoxDecoration(color: _navy),
      children: [
        for (var i = 0; i < headers.length; i++)
          pw.Container(
            alignment: alignments[i],
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: pw.Text(
              headers[i],
              style: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
      ],
    );
  }

  pw.Widget _cell(
    String text, {
    pw.Alignment align = pw.Alignment.centerLeft,
    PdfColor color = _darkText,
    bool bold = false,
  }) {
    return pw.Container(
      alignment: align,
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5.5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  pw.Widget _buildFooter(pw.Context context) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 12),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: _borderGrey, width: 0.6),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Generated by Taka Tracker',
            style: const pw.TextStyle(
              color: _mutedText,
              fontSize: 8,
            ),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(
              color: _mutedText,
              fontSize: 8,
            ),
          ),
        ],
      ),
    );
  }

  String _formatBdt(int paisa, String grouping) {
    final sign = paisa < 0 ? '-' : '';
    final absTaka = paisa.abs() / 100;
    final pattern = grouping == 'en_US' ? _westernPattern : _indianPattern;
    final locale = grouping == 'en_US' ? 'en_US' : 'en_IN';
    final formatted = NumberFormat(pattern, locale).format(absTaka);
    return '${sign}BDT $formatted';
  }

  /// Replaces characters outside Latin-1 (such as `৳` or em-dash) so built-in
  /// Helvetica renders cleanly without missing-glyph boxes.
  String _sanitizeAscii(String input) {
    final replaced = input
        .replaceAll('\u09F3', 'BDT ')
        .replaceAll('\u2014', '-')
        .replaceAll('\u2013', '-');
    final buffer = StringBuffer();
    for (final unit in replaced.codeUnits) {
      if (unit >= 32 && unit <= 255) {
        buffer.writeCharCode(unit);
      }
    }
    return buffer.toString();
  }

  PdfColor _loanStatusColor(LoanStatus status) {
    switch (status) {
      case LoanStatus.cleared:
        return _green;
      case LoanStatus.overdue:
        return _red;
      case LoanStatus.dueSoon:
        return _amber;
      case LoanStatus.onTrack:
        return _teal;
    }
  }

  PdfColor _budgetStatusColor(BudgetStatus status) {
    switch (status) {
      case BudgetStatus.none:
        return _mutedText;
      case BudgetStatus.ok:
        return _green;
      case BudgetStatus.watch:
        return _amber;
      case BudgetStatus.over:
        return _red;
    }
  }

  PdfColor _utilizationColor(double? utilization) {
    if (utilization == null) return _mutedText;
    if (utilization >= 0.80) return _red;
    if (utilization >= 0.50) return _amber;
    return _green;
  }
}
