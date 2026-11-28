import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme.dart';
import '../../../data/export/excel_backup_service.dart';
import '../../../data/export/pdf_report_service.dart';
import '../../../domain/calculators/report_calculator.dart';
import '../../providers.dart';
import '../../widgets/month_selector_bar.dart';
import '../../widgets/responsive_layout.dart';

/// Resolves the directory where local `.xlsx` backups are stored.
typedef BackupsDirectoryResolver = Future<Directory> Function();

/// Excel (`.xlsx`) backup/restore and Monthly Financial Statement (PDF) export
/// screen.
class BackupExportScreen extends ConsumerStatefulWidget {
  const BackupExportScreen({
    super.key,
    this.backupsDirectoryResolver,
  });

  /// Optional override for the local backups directory (useful in tests).
  final BackupsDirectoryResolver? backupsDirectoryResolver;

  @override
  ConsumerState<BackupExportScreen> createState() => _BackupExportScreenState();
}

class _BackupExportScreenState extends ConsumerState<BackupExportScreen> {
  static const ExcelBackupService _excelService = ExcelBackupService();
  static const PdfReportService _pdfService = PdfReportService();
  static const ReportCalculator _reportCalc = ReportCalculator();
  static final DateFormat _backupDateFmt = DateFormat('yyyy-MM-dd');
  static final DateFormat _pdfMonthFmt = DateFormat('yyyy-MM');
  static final DateFormat _modifiedFmt = DateFormat('d MMM yyyy, h:mm a');

  static const List<String> _sheetNames = <String>[
    ExcelBackupService.transactionsSheet,
    ExcelBackupService.accountsSheet,
    ExcelBackupService.loansSheet,
    ExcelBackupService.savingsGoalsSheet,
    ExcelBackupService.budgetLinesSheet,
    ExcelBackupService.categoriesSheet,
    ExcelBackupService.recurringRulesSheet,
    ExcelBackupService.settingsSheet,
  ];

  List<_SavedBackupEntry> _savedBackups = const <_SavedBackupEntry>[];
  bool _loadingBackups = true;
  bool _busyExcel = false;
  bool _busyPdf = false;
  bool _busyImport = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSavedBackups());
  }

  Future<Directory> _resolveBackupsDir() async {
    final custom = widget.backupsDirectoryResolver;
    if (custom != null) {
      return custom();
    }
    final docs = await getApplicationDocumentsDirectory();
    return Directory(p.join(docs.path, 'backups'));
  }

  Future<void> _loadSavedBackups() async {
    if (mounted) {
      setState(() => _loadingBackups = true);
    }
    try {
      final dir = await _resolveBackupsDir();
      if (!dir.existsSync()) {
        if (!mounted) return;
        setState(() {
          _savedBackups = const <_SavedBackupEntry>[];
          _loadingBackups = false;
        });
        return;
      }

      final entries = <_SavedBackupEntry>[];
      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.toLowerCase().endsWith('.xlsx')) {
          final stat = entity.statSync();
          entries.add(
            _SavedBackupEntry(
              file: entity,
              name: p.basename(entity.path),
              modified: stat.modified,
              sizeBytes: stat.size,
            ),
          );
        }
      }
      entries.sort((a, b) {
        final cmp = b.modified.compareTo(a.modified);
        if (cmp != 0) return cmp;
        return b.name.compareTo(a.name);
      });

      if (!mounted) return;
      setState(() {
        _savedBackups = entries;
        _loadingBackups = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _savedBackups = const <_SavedBackupEntry>[];
        _loadingBackups = false;
      });
    }
  }

  Future<File> _writeBackupFile() async {
    final db = ref.read(databaseProvider);
    final bytes = await _excelService.exportWorkbookBytes(db);
    final dir = await _resolveBackupsDir();
    await dir.create(recursive: true);
    final stamp = _backupDateFmt.format(DateTime.now());
    final filename = 'TakaTracker_Backup_$stamp.xlsx';
    final file = File(p.join(dir.path, filename));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> _exportAndShareExcel() async {
    if (_busyExcel) return;
    setState(() => _busyExcel = true);
    try {
      final file = await _writeBackupFile();
      await _loadSavedBackups();
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path)],
          subject: 'Taka Tracker Backup',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Could not export Excel backup: $e');
    } finally {
      if (mounted) {
        setState(() => _busyExcel = false);
      }
    }
  }

  Future<void> _saveLocalBackup() async {
    if (_busyExcel) return;
    setState(() => _busyExcel = true);
    try {
      final file = await _writeBackupFile();
      await _loadSavedBackups();
      if (!mounted) return;
      _showSnackBar('Saved local backup: ${p.basename(file.path)}');
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Could not save local backup: $e');
    } finally {
      if (mounted) {
        setState(() => _busyExcel = false);
      }
    }
  }

  Future<void> _previewAndImport(_SavedBackupEntry entry) async {
    if (_busyImport) return;
    setState(() => _busyImport = true);
    try {
      final bytes = await entry.file.readAsBytes();
      final preview = _excelService.parseWorkbook(bytes);
      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => _ImportPreviewDialog(
          filename: entry.name,
          preview: preview,
        ),
      );
      if (confirmed != true || !mounted) return;

      final db = ref.read(databaseProvider);
      final result = await _excelService.importWorkbook(db, bytes);
      if (!mounted) return;
      _showSnackBar(
        'Imported ${result.rowsApplied} rows (${result.conflicts} conflicts resolved)',
      );
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Could not import backup: $e');
    } finally {
      if (mounted) {
        setState(() => _busyImport = false);
      }
    }
  }

  Future<void> _exportMonthlyPdf({required bool share}) async {
    if (_busyPdf) return;
    setState(() => _busyPdf = true);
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
      if (share) {
        await _pdfService.sharePdf(bytes, filename);
      } else {
        await _pdfService.previewPdf(bytes, filename);
      }
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Could not generate PDF statement: $e');
    } finally {
      if (mounted) {
        setState(() => _busyPdf = false);
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selectedMonth = ref.watch(selectedMonthProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Export')),
      body: ResponsiveCenter(
        maxWidth: 840,
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 32),
          children: [
            // Card 1: Excel Workbook Backup (.xlsx)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.green.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.table_view_rounded,
                            color: AppColors.green,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Excel Workbook Backup (.xlsx)',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '8-sheet portable backup with lossless paisa precision',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Exports all 8 sheets in one .xlsx workbook: '
                      'Transactions, Accounts, Loans, SavingsGoals, BudgetLines, '
                      'Categories, RecurringRules, and Settings.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final sheet in _sheetNames)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              sheet,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _busyExcel ? null : _exportAndShareExcel,
                      icon: _busyExcel
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.share_outlined, size: 18),
                      label: const Text('Export & Share .xlsx'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busyExcel ? null : _saveLocalBackup,
                      icon: const Icon(Icons.save_alt_rounded, size: 18),
                      label: const Text('Save Local Backup'),
                    ),
                  ],
                ),
              ),
            ),

            // Card 2: Restore / Merge from .xlsx Backup
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.teal.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.restore_page_outlined,
                            color: AppColors.teal,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Restore / Merge from .xlsx Backup',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Preview row counts and safely merge newer records',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh backups',
                          onPressed: _loadingBackups ? null : _loadSavedBackups,
                          icon: const Icon(Icons.refresh_rounded, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_loadingBackups)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          ),
                        ),
                      )
                    else if (_savedBackups.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'No local .xlsx backups found yet. Save a backup above '
                          'to preview and merge it here.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isNarrow =
                              MediaQuery.sizeOf(context).width < 420 ||
                                  constraints.maxWidth < 360;
                          return Column(
                            children: [
                              for (var i = 0; i < _savedBackups.length; i++) ...[
                                if (i > 0) const Divider(height: 16),
                                _SavedBackupRow(
                                  entry: _savedBackups[i],
                                  modifiedLabel: _modifiedFmt
                                      .format(_savedBackups[i].modified),
                                  sizeLabel: _formatFileSize(
                                    _savedBackups[i].sizeBytes,
                                  ),
                                  isNarrow: isNarrow,
                                  busyImport: _busyImport,
                                  onImport: () =>
                                      _previewAndImport(_savedBackups[i]),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),

            // Card 3: Monthly Financial Statement (PDF)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.red.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.picture_as_pdf_outlined,
                            color: AppColors.red,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Monthly Financial Statement (PDF)',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Branded A4 report with snapshot, cash flow, expenses, loans & budgets',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    MonthSelectorBar(
                      month: selectedMonth,
                      onChanged: (m) =>
                          ref.read(selectedMonthProvider.notifier).set(m),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: _busyPdf
                          ? null
                          : () => _exportMonthlyPdf(share: false),
                      icon: _busyPdf
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.print_outlined, size: 18),
                      label: const Text('Preview / Print PDF'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busyPdf
                          ? null
                          : () => _exportMonthlyPdf(share: true),
                      icon: const Icon(Icons.ios_share_rounded, size: 18),
                      label: const Text('Share PDF'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedBackupRow extends StatelessWidget {
  const _SavedBackupRow({
    required this.entry,
    required this.modifiedLabel,
    required this.sizeLabel,
    required this.isNarrow,
    required this.busyImport,
    required this.onImport,
  });

  final _SavedBackupEntry entry;
  final String modifiedLabel;
  final String sizeLabel;
  final bool isNarrow;
  final bool busyImport;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final infoRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            Icons.description_outlined,
            size: 20,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                entry.name,
                maxLines: isNarrow ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '$modifiedLabel • $sizeLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final importButton = OutlinedButton(
      onPressed: busyImport ? null : onImport,
      child: const Text('Preview & Import'),
    );

    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          infoRow,
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: importButton,
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: infoRow),
        const SizedBox(width: 8),
        importButton,
      ],
    );
  }
}

class _SavedBackupEntry {
  const _SavedBackupEntry({
    required this.file,
    required this.name,
    required this.modified,
    required this.sizeBytes,
  });

  final File file;
  final String name;
  final DateTime modified;
  final int sizeBytes;
}

class _ImportPreviewDialog extends StatelessWidget {
  const _ImportPreviewDialog({
    required this.filename,
    required this.preview,
  });

  final String filename;
  final ExcelImportPreview preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = <(String, int)>[
      ('Transactions', preview.transactionsCount),
      ('Accounts', preview.accountsCount),
      ('Loans', preview.loansCount),
      ('Savings Goals', preview.goalsCount),
      ('Budget Lines', preview.budgetsCount),
      ('Categories', preview.categoriesCount),
      ('Recurring Rules', preview.recurringCount),
      ('Settings', preview.settingsCount),
    ];

    return AlertDialog(
      title: const Text('Preview & Merge Backup'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              filename,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            for (final item in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.$1,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Text(
                      '${item.$2}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            if (preview.hasErrors) ...[
              const Divider(height: 20),
              Text(
                'Row warnings (${preview.errors.length})',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.red,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              for (final err in preview.errors.take(10))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• $err',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.red,
                    ),
                  ),
                ),
              if (preview.errors.length > 10)
                Text(
                  '+ ${preview.errors.length - 10} more warnings',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Merge into App'),
        ),
      ],
    );
  }
}
