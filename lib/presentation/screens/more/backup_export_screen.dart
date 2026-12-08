import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme.dart';
import '../../../data/export/csv_import_service.dart';
import '../../../data/export/excel_backup_service.dart';
import '../../../data/export/pdf_report_service.dart';
import '../../../domain/calculators/account_calculator.dart';
import '../../../domain/calculators/money_format.dart';
import '../../../domain/calculators/report_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../../../l10n/app_localizations.dart';
import '../../providers.dart';
import '../../widgets/form_help.dart';
import '../../widgets/month_selector_bar.dart';
import '../../widgets/responsive_layout.dart';

/// Resolves the directory where local `.xlsx` backups are stored.
typedef BackupsDirectoryResolver = Future<Directory> Function();

/// Picks a file matching one of [extensions] and returns its name and bytes,
/// or `null` when the user cancels.
typedef PickFileBytesCallback = Future<({String name, Uint8List bytes})?>
    Function(List<String> extensions);

/// Excel (`.xlsx`) backup/restore, Bank/bKash CSV statement import, and Monthly
/// Financial Statement (PDF) export screen.
class BackupExportScreen extends ConsumerStatefulWidget {
  const BackupExportScreen({
    super.key,
    this.backupsDirectoryResolver,
    this.pickFileBytes,
  });

  /// Optional override for the local backups directory (useful in tests).
  final BackupsDirectoryResolver? backupsDirectoryResolver;

  /// Optional override for picking files from device storage (useful in tests).
  final PickFileBytesCallback? pickFileBytes;

  @override
  ConsumerState<BackupExportScreen> createState() => _BackupExportScreenState();
}

class _BackupExportScreenState extends ConsumerState<BackupExportScreen> {
  static const ExcelBackupService _excelService = ExcelBackupService();
  static const CsvImportService _csvService = CsvImportService();
  static const PdfReportService _pdfService = PdfReportService();
  static const ReportCalculator _reportCalc = ReportCalculator();
  static const AccountCalculator _accountCalc = AccountCalculator();
  static final DateFormat _backupDateFmt = DateFormat('yyyy-MM-dd');
  static final DateFormat _pdfMonthFmt = DateFormat('yyyy-MM');
  static final DateFormat _modifiedFmt = DateFormat('d MMM yyyy, h:mm a');
  static final DateFormat _csvPreviewDateFmt = DateFormat('d MMM yyyy');

  static const List<String> _sheetNames = <String>[
    ExcelBackupService.transactionsSheet,
    ExcelBackupService.accountsSheet,
    ExcelBackupService.loansSheet,
    ExcelBackupService.savingsGoalsSheet,
    ExcelBackupService.budgetLinesSheet,
    ExcelBackupService.categoriesSheet,
    ExcelBackupService.recurringRulesSheet,
    ExcelBackupService.iousSheet,
    ExcelBackupService.settingsSheet,
  ];

  List<_SavedBackupEntry> _savedBackups = const <_SavedBackupEntry>[];
  bool _loadingBackups = true;
  bool _busyExcel = false;
  bool _busyPdf = false;
  bool _busyImport = false;
  bool _busyCsv = false;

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

  Future<({String name, Uint8List bytes})?> _pickFile(
    List<String> extensions,
  ) async {
    final custom = widget.pickFileBytes;
    if (custom != null) {
      return custom(extensions);
    }
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return (name: picked.name, bytes: bytes);
  }

  Future<void> _importExcelBytes({
    required String filename,
    required Uint8List bytes,
    bool triggerSync = false,
  }) async {
    final preview = _excelService.parseWorkbook(bytes);
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ImportPreviewDialog(
        filename: filename,
        preview: preview,
      ),
    );
    if (confirmed != true || !mounted) return;

    final db = ref.read(databaseProvider);
    final result = await _excelService.importWorkbook(db, bytes);
    if (!mounted) return;
    if (result.errors.isNotEmpty && result.rowsApplied == 0) {
      _showSnackBar(
        'Import aborted: ${result.errors.length} validation error(s) found.',
      );
      return;
    }
    if (triggerSync) {
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
    }
    _showSnackBar(
      'Imported ${result.rowsApplied} rows (${result.conflicts} conflicts resolved)',
    );
  }

  Future<void> _previewAndImport(_SavedBackupEntry entry) async {
    if (_busyImport) return;
    setState(() => _busyImport = true);
    try {
      final bytes = await entry.file.readAsBytes();
      await _importExcelBytes(filename: entry.name, bytes: bytes);
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Could not import backup: $e');
    } finally {
      if (mounted) {
        setState(() => _busyImport = false);
      }
    }
  }

  Future<void> _importExcelFromDevice() async {
    if (_busyImport) return;
    setState(() => _busyImport = true);
    try {
      final picked = await _pickFile(const <String>['xlsx']);
      if (picked == null || !mounted) return;
      await _importExcelBytes(
        filename: picked.name,
        bytes: picked.bytes,
        triggerSync: true,
      );
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Could not import .xlsx file: $e');
    } finally {
      if (mounted) {
        setState(() => _busyImport = false);
      }
    }
  }

  Future<void> _pickAndImportCsv() async {
    if (_busyCsv) return;
    setState(() => _busyCsv = true);
    try {
      final picked = await _pickFile(const <String>['csv']);
      if (picked == null || !mounted) return;

      final content = utf8.decode(picked.bytes, allowMalformed: true);
      final preview = _csvService.inspect(content);
      final accounts = await ref.read(accountViewsProvider.future);
      if (!mounted) return;

      if (accounts.isEmpty) {
        _showSnackBar(
          'Add at least one account before importing CSV transactions.',
        );
        return;
      }

      final defaultAccount =
          _accountCalc.defaultAccountFor(TransactionType.expense, accounts) ??
              accounts.first;
      final grouping = ref.read(numberGroupingProvider);
      final banglaDigits = ref.read(banglaDigitsProvider);

      final result = await showDialog<_CsvImportSelection>(
        context: context,
        builder: (ctx) => _CsvImportDialog(
          filename: picked.name,
          content: content,
          preview: preview,
          accounts: accounts,
          initialAccountName: defaultAccount.name,
          csvService: _csvService,
          dateFormat: _csvPreviewDateFmt,
          grouping: grouping,
          banglaDigits: banglaDigits,
        ),
      );
      if (result == null || result.rows.isEmpty || !mounted) return;

      final db = ref.read(databaseProvider);
      final importedCount = await _csvService.importRows(
        db,
        result.rows,
        accountName: result.accountName,
      );
      unawaited(ref.read(syncControllerProvider.notifier).syncNow());
      if (!mounted) return;
      _showSnackBar(
        'Imported $importedCount '
        '${importedCount == 1 ? 'transaction' : 'transactions'} '
        'into ${result.accountName}.',
      );
    } catch (e) {
      if (!mounted) return;
      _showSnackBar('Could not import CSV file: $e');
    } finally {
      if (mounted) {
        setState(() => _busyCsv = false);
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
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final selectedMonth = ref.watch(selectedMonthProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n?.backupExportTitle ?? 'Backup & Export')),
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
                                l10n?.backupExcelTitle ??
                                    'Excel Workbook Backup (.xlsx)',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l10n?.backupExcelSubtitle ??
                                    '9-sheet portable backup with lossless paisa precision',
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
                      'Exports all 9 sheets in one .xlsx workbook: '
                      'Transactions, Accounts, Loans, SavingsGoals, BudgetLines, '
                      'Categories, RecurringRules, Ious, and Settings.',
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
                      label: Text(
                        l10n?.backupExportShare ?? 'Export & Share .xlsx',
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busyExcel ? null : _saveLocalBackup,
                      icon: const Icon(Icons.save_alt_rounded, size: 18),
                      label: Text(
                        l10n?.backupSaveLocal ?? 'Save Local Backup',
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busyImport ? null : _importExcelFromDevice,
                      icon: const Icon(Icons.folder_open_outlined, size: 18),
                      label: Text(
                        l10n?.backupImportFromDevice ??
                            'Import .xlsx from Device',
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Card 1b: Import Bank / bKash CSV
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
                            color: AppColors.amber.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.upload_file_outlined,
                            color: AppColors.amber,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n?.backupImportCsv ??
                                    'Import Bank / bKash CSV',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Import bank, card, or mobile wallet statements with column mapping',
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
                      'Select any UTF-8 .csv statement exported from your '
                      'bank or bKash, map Date, Description, and Amount '
                      '(or Debit/Credit) columns, and preview before importing.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: _busyCsv ? null : _pickAndImportCsv,
                      icon: _busyCsv
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.file_upload_outlined, size: 18),
                      label: Text(l10n?.backupPickCsv ?? 'Pick CSV File'),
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
                                l10n?.backupRestoreTitle ??
                                    'Restore / Merge from .xlsx Backup',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l10n?.backupRestoreSubtitle ??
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
                              for (var i = 0;
                                  i < _savedBackups.length;
                                  i++) ...[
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
                                l10n?.backupPdfTitle ??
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
                      label: Text(
                        l10n?.backupPreviewPrintPdf ?? 'Preview / Print PDF',
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busyPdf
                          ? null
                          : () => _exportMonthlyPdf(share: true),
                      icon: const Icon(Icons.ios_share_rounded, size: 18),
                      label: Text(l10n?.backupSharePdf ?? 'Share PDF'),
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
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final rows = <(String, int)>[
      ('Transactions', preview.transactionsCount),
      ('Accounts', preview.accountsCount),
      ('Loans', preview.loansCount),
      ('Savings Goals', preview.goalsCount),
      ('Budget Lines', preview.budgetsCount),
      ('Categories', preview.categoriesCount),
      ('Recurring Rules', preview.recurringCount),
      ('IOUs', preview.iousCount),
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
          child: Text(l10n?.actionCancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed:
              preview.hasErrors ? null : () => Navigator.of(context).pop(true),
          child: const Text('Merge into App'),
        ),
      ],
    );
  }
}

class _CsvImportSelection {
  const _CsvImportSelection({
    required this.accountName,
    required this.rows,
  });

  final String accountName;
  final List<CsvParsedRow> rows;
}

class _CsvImportDialog extends StatefulWidget {
  const _CsvImportDialog({
    required this.filename,
    required this.content,
    required this.preview,
    required this.accounts,
    required this.initialAccountName,
    required this.csvService,
    required this.dateFormat,
    required this.grouping,
    required this.banglaDigits,
  });

  final String filename;
  final String content;
  final CsvPreview preview;
  final List<AccountView> accounts;
  final String initialAccountName;
  final CsvImportService csvService;
  final DateFormat dateFormat;
  final String grouping;
  final bool banglaDigits;

  @override
  State<_CsvImportDialog> createState() => _CsvImportDialogState();
}

class _CsvImportDialogState extends State<_CsvImportDialog> {
  late String _selectedAccount;
  late bool _hasHeader;
  late int _dateCol;
  late int _amountCol;
  late bool _splitDebitCredit;
  late int? _debitCol;
  late int? _creditCol;
  late int? _descriptionCol;
  late int? _typeCol;
  late int? _categoryCol;

  int get _columnCount {
    var maxCols = widget.preview.headers.length;
    for (final row in widget.preview.sampleRows) {
      if (row.length > maxCols) maxCols = row.length;
    }
    return maxCols < 1 ? 1 : maxCols;
  }

  @override
  void initState() {
    super.initState();
    final suggested = widget.preview.suggestedMapping;
    final colCount = _columnCount;
    int clampCol(int idx) => idx.clamp(0, colCount - 1);
    int? clampOptional(int? idx) =>
        idx == null || idx < 0 || idx >= colCount ? null : idx;

    _selectedAccount = widget.initialAccountName;
    _hasHeader = suggested.hasHeader;
    _dateCol = clampCol(suggested.dateCol);
    _amountCol = clampCol(suggested.amountCol);
    _debitCol = clampOptional(suggested.debitCol);
    _creditCol = clampOptional(suggested.creditCol);
    _splitDebitCredit = _debitCol != null || _creditCol != null;
    _descriptionCol = clampOptional(suggested.descriptionCol);
    _typeCol = clampOptional(suggested.typeCol);
    _categoryCol = clampOptional(suggested.categoryCol);
  }

  CsvColumnMapping _currentMapping() {
    return CsvColumnMapping(
      dateCol: _dateCol,
      amountCol: _amountCol,
      debitCol: _splitDebitCredit ? _debitCol : null,
      creditCol: _splitDebitCredit ? _creditCol : null,
      descriptionCol: _descriptionCol,
      typeCol: _typeCol,
      categoryCol: _categoryCol,
      hasHeader: _hasHeader,
    );
  }

  String _columnLabel(int index) {
    final header = index < widget.preview.headers.length
        ? widget.preview.headers[index].trim()
        : '';
    if (header.isEmpty) return 'Column ${index + 1}';
    return 'Col ${index + 1}: $header';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    final colCount = _columnCount;
    final parsed = widget.csvService.buildRows(
      widget.content,
      _currentMapping(),
    );
    final validCount = parsed.rows.length;
    final errors = parsed.errors;

    final requiredColItems = <DropdownMenuItem<int>>[
      for (var i = 0; i < colCount; i++)
        DropdownMenuItem<int>(
          value: i,
          child: Text(
            _columnLabel(i),
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    final optionalColItems = <DropdownMenuItem<int?>>[
      DropdownMenuItem<int?>(
        value: null,
        child: Text(l10n?.labelNone ?? 'None'),
      ),
      for (var i = 0; i < colCount; i++)
        DropdownMenuItem<int?>(
          value: i,
          child: Text(
            _columnLabel(i),
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    return AlertDialog(
      title: Text(l10n?.backupImportCsv ?? 'Import Bank / bKash CSV'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.filename} • ${widget.preview.totalDataRows} rows detected',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _selectedAccount,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Target Account',
                  prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
                  helperText: l10n?.csvImportTargetAccountHelper ??
                      'All imported rows will be added to this account.',
                  helperMaxLines: 2,
                ),
                items: [
                  for (final a in widget.accounts)
                    DropdownMenuItem<String>(
                      value: a.name,
                      child: Text(a.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedAccount = value);
                  }
                },
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('First row is header'),
                subtitle: Text(
                  l10n?.csvImportHeaderSubtitle ??
                      'Skip row 1 if it contains column names (e.g. Date, '
                          'Description, Amount).',
                ),
                value: _hasHeader,
                onChanged: (v) => setState(() => _hasHeader = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Row(
                  children: [
                    const Expanded(
                      child: Text('Separate Debit & Credit columns'),
                    ),
                    FieldInfoButton(
                      title: l10n?.csvImportSplitInfoTitle ??
                          'Signed Amount vs Debit/Credit',
                      body: l10n?.csvImportSplitInfoBody ??
                          'Single Amount: one signed column where negative is '
                              'an Expense and positive is Income. Split: two '
                              'columns where withdrawals and deposits appear '
                              'separately — turn this ON when your bank uses '
                              'Debit/Credit columns.',
                      example: l10n?.csvImportSplitInfoExample ??
                          'Split: Debit 500 (expense), Credit 1,200 (income).',
                    ),
                  ],
                ),
                subtitle: Text(
                  l10n?.csvImportSplitSubtitle ??
                      'Turn ON if your bank CSV has separate withdrawal and '
                          'deposit columns.',
                ),
                value: _splitDebitCredit,
                onChanged: (v) {
                  setState(() {
                    _splitDebitCredit = v;
                    if (v) {
                      _debitCol ??= _amountCol;
                      _creditCol ??=
                          (_amountCol + 1 < colCount) ? _amountCol + 1 : null;
                    }
                  });
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: _dateCol,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Date Column',
                  helperText: l10n?.csvImportDateHelper ??
                      'Transaction date (supports DD/MM/YYYY, YYYY-MM-DD, '
                          'etc.).',
                  helperMaxLines: 2,
                ),
                items: requiredColItems,
                onChanged: (v) {
                  if (v != null) setState(() => _dateCol = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                initialValue: _descriptionCol,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Description Column',
                  helperText: l10n?.csvImportDescriptionHelper ??
                      'Merchant or narration text (optional).',
                  helperMaxLines: 2,
                ),
                items: optionalColItems,
                onChanged: (v) => setState(() => _descriptionCol = v),
              ),
              const SizedBox(height: 10),
              if (!_splitDebitCredit)
                DropdownButtonFormField<int>(
                  initialValue: _amountCol,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Amount Column',
                    helperText: l10n?.csvImportAmountHelper ??
                        'Negative values import as Expense, positive as '
                            'Income (unless Type column is set).',
                    helperMaxLines: 2,
                  ),
                  items: requiredColItems,
                  onChanged: (v) {
                    if (v != null) setState(() => _amountCol = v);
                  },
                )
              else ...[
                DropdownButtonFormField<int?>(
                  initialValue: _debitCol,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Debit / Expense Column',
                    helperText: l10n?.csvImportDebitHelper ??
                        'Withdrawals or expenses taken out of the account.',
                    helperMaxLines: 2,
                  ),
                  items: optionalColItems,
                  onChanged: (v) => setState(() => _debitCol = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: _creditCol,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Credit / Income Column',
                    helperText: l10n?.csvImportCreditHelper ??
                        'Deposits or income paid into the account.',
                    helperMaxLines: 2,
                  ),
                  items: optionalColItems,
                  onChanged: (v) => setState(() => _creditCol = v),
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                initialValue: _typeCol,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Type Column (Optional)',
                  helperText: l10n?.csvImportTypeHelper ??
                      'Overrides amount sign when values say Debit/Expense or '
                          'Credit/Income.',
                  helperMaxLines: 2,
                ),
                items: optionalColItems,
                onChanged: (v) => setState(() => _typeCol = v),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                initialValue: _categoryCol,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Category Column (Optional)',
                  helperText: l10n?.csvImportCategoryHelper ??
                      'Leave as None to auto-assign default categories.',
                  helperMaxLines: 2,
                ),
                items: optionalColItems,
                onChanged: (v) => setState(() => _categoryCol = v),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          validCount > 0
                              ? Icons.check_circle_outline_rounded
                              : Icons.info_outline_rounded,
                          size: 18,
                          color: validCount > 0
                              ? AppColors.green
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$validCount valid '
                            '${validCount == 1 ? 'transaction' : 'transactions'} '
                            'ready to import',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (parsed.rows.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      for (final row in parsed.rows.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${widget.dateFormat.format(row.date.toLocal())} • '
                                  '${row.description.isEmpty ? row.category : row.description}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${row.type == TransactionType.income ? '+' : '-'}'
                                '${MoneyFormat.taka(row.amountPaisa, grouping: widget.grouping, banglaDigits: widget.banglaDigits)}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: row.type == TransactionType.income
                                      ? AppColors.income
                                      : AppColors.expense,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (errors.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Row warnings (${errors.length})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppColors.red,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                for (final err in errors.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '• $err',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.red,
                      ),
                    ),
                  ),
                if (errors.length > 5)
                  Text(
                    '+ ${errors.length - 5} more warnings',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n?.actionCancel ?? 'Cancel'),
        ),
        FilledButton(
          onPressed: validCount == 0
              ? null
              : () => Navigator.of(context).pop(
                    _CsvImportSelection(
                      accountName: _selectedAccount,
                      rows: parsed.rows,
                    ),
                  ),
          child: Text('Import $validCount Transactions'),
        ),
      ],
    );
  }
}
