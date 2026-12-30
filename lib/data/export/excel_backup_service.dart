import 'package:drift/drift.dart';
import 'package:excel/excel.dart';

import '../../domain/entities/entities.dart';
import '../database/daos/settings_dao.dart';
import '../database/database.dart';
import '../onesync/sync_merger.dart';

/// Preview summary produced by parsing an `.xlsx` backup workbook without
/// mutating the local database.
class ExcelImportPreview {
  const ExcelImportPreview({
    required this.transactionsCount,
    required this.accountsCount,
    required this.loansCount,
    required this.goalsCount,
    required this.budgetsCount,
    required this.categoriesCount,
    required this.recurringCount,
    required this.settingsCount,
    required this.errors,
    this.iousCount = 0,
    this.iouPaymentsCount = 0,
  });

  final int transactionsCount;
  final int accountsCount;
  final int loansCount;
  final int goalsCount;
  final int budgetsCount;
  final int categoriesCount;
  final int recurringCount;
  final int iousCount;
  final int iouPaymentsCount;
  final int settingsCount;
  final List<String> errors;

  bool get hasErrors => errors.isNotEmpty;

  int get totalRows =>
      transactionsCount +
      accountsCount +
      loansCount +
      goalsCount +
      budgetsCount +
      categoriesCount +
      recurringCount +
      iousCount +
      iouPaymentsCount +
      settingsCount;
}

/// Outcome of importing an `.xlsx` backup workbook into [AppDatabase].
class ExcelImportResult {
  const ExcelImportResult({
    required this.rowsApplied,
    required this.conflicts,
    required this.errors,
  });

  final int rowsApplied;
  final int conflicts;
  final List<String> errors;
}

/// Exports and imports complete Taka Tracker snapshots as multi-sheet `.xlsx`
/// workbooks with lossless integer-paisa amounts and LWW sync merge semantics.
class ExcelBackupService {
  const ExcelBackupService();

  static const String transactionsSheet = 'Transactions';
  static const String accountsSheet = 'Accounts';
  static const String loansSheet = 'Loans';
  static const String savingsGoalsSheet = 'SavingsGoals';
  static const String budgetLinesSheet = 'BudgetLines';
  static const String categoriesSheet = 'Categories';
  static const String recurringRulesSheet = 'RecurringRules';
  static const String iousSheet = 'Ious';
  static const String iouPaymentsSheet = 'IouPayments';
  static const String settingsSheet = 'Settings';
  static const String metadataSheet = 'Metadata';
  static const int currentFormatVersion = 1;

  static const SyncMerger _merger = SyncMerger();

  /// Exports all 8 data tables (including `deleted == true` tombstones) plus
  /// [SettingsDao.syncedSettingKeys] into an `.xlsx` byte buffer.
  Future<Uint8List> exportWorkbookBytes(AppDatabase db) async {
    final txns = await db.transactionsDao.allRows();
    final accounts = await db.accountsDao.allRows();
    final loans = await db.loansDao.allRows();
    final goals = await db.savingsDao.allRows();
    final budgets = await db.budgetDao.allRows();
    final categories = await db.categoriesDao.allRows();
    final recurring = await db.recurringDao.allRows();
    final ious = await db.select(db.ious).get();
    final iouPayments = await db.iousDao.allPaymentRows();
    final allSettings = await db.settingsDao.getAll();

    final excel = Excel.createExcel();

    // 1. Transactions
    final txSheet = excel[transactionsSheet];
    txSheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('date'),
      TextCellValue('type'),
      TextCellValue('category'),
      TextCellValue('description'),
      TextCellValue('accountFrom'),
      TextCellValue('amountPaisa'),
      TextCellValue('accountTo'),
      TextCellValue('linkedTo'),
      TextCellValue('notes'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
      TextCellValue('accountFromId'),
      TextCellValue('accountToId'),
    ]);
    for (final t in txns) {
      txSheet.appendRow(<CellValue?>[
        TextCellValue(t.id),
        TextCellValue(t.date.toUtc().toIso8601String()),
        TextCellValue(t.type),
        TextCellValue(t.category),
        TextCellValue(t.description),
        TextCellValue(t.accountFrom),
        IntCellValue(t.amount),
        _optText(t.accountTo),
        _optText(t.linkedTo),
        _optText(t.notes),
        TextCellValue(t.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(t.deleted),
        _optText(t.accountFromId),
        _optText(t.accountToId),
      ]);
    }

    // 2. Accounts
    final accSheet = excel[accountsSheet];
    accSheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('name'),
      TextCellValue('type'),
      TextCellValue('openingBalancePaisa'),
      TextCellValue('notes'),
      TextCellValue('creditLimitPaisa'),
      TextCellValue('billingDay'),
      TextCellValue('dueDay'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
      TextCellValue('isArchived'),
      TextCellValue('includeInNetWorth'),
    ]);
    for (final a in accounts) {
      accSheet.appendRow(<CellValue?>[
        TextCellValue(a.id),
        TextCellValue(a.name),
        TextCellValue(a.type),
        IntCellValue(a.openingBalance),
        _optText(a.notes),
        _optInt(a.creditLimit),
        _optInt(a.billingDay),
        _optInt(a.dueDay),
        TextCellValue(a.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(a.deleted),
        BoolCellValue(a.isArchived),
        BoolCellValue(a.includeInNetWorth),
      ]);
    }

    // 3. Loans
    final loanSheet = excel[loansSheet];
    loanSheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('name'),
      TextCellValue('type'),
      TextCellValue('monthlyEmiPaisa'),
      TextCellValue('firstDueDate'),
      TextCellValue('installmentsRemainingAtStart'),
      TextCellValue('notes'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
    ]);
    for (final l in loans) {
      loanSheet.appendRow(<CellValue?>[
        TextCellValue(l.id),
        TextCellValue(l.name),
        TextCellValue(l.type),
        IntCellValue(l.monthlyEmi),
        TextCellValue(l.firstDueDate.toUtc().toIso8601String()),
        IntCellValue(l.installmentsRemainingAtStart),
        _optText(l.notes),
        TextCellValue(l.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(l.deleted),
      ]);
    }

    // 4. SavingsGoals
    final goalSheet = excel[savingsGoalsSheet];
    goalSheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('name'),
      TextCellValue('targetPaisa'),
      TextCellValue('openingSavedPaisa'),
      TextCellValue('targetDate'),
      TextCellValue('notes'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
    ]);
    for (final g in goals) {
      goalSheet.appendRow(<CellValue?>[
        TextCellValue(g.id),
        TextCellValue(g.name),
        IntCellValue(g.target),
        IntCellValue(g.openingSaved),
        TextCellValue(g.targetDate.toUtc().toIso8601String()),
        _optText(g.notes),
        TextCellValue(g.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(g.deleted),
      ]);
    }

    // 5. BudgetLines
    final budgetSheet = excel[budgetLinesSheet];
    budgetSheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('category'),
      TextCellValue('monthlyBudgetPaisa'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
    ]);
    for (final b in budgets) {
      budgetSheet.appendRow(<CellValue?>[
        TextCellValue(b.id),
        TextCellValue(b.category),
        IntCellValue(b.monthlyBudget),
        TextCellValue(b.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(b.deleted),
      ]);
    }

    // 6. Categories
    final catSheet = excel[categoriesSheet];
    catSheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('name'),
      TextCellValue('kind'),
      TextCellValue('iconKey'),
      TextCellValue('colorValue'),
      TextCellValue('sortOrder'),
      TextCellValue('isSystem'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
    ]);
    for (final c in categories) {
      catSheet.appendRow(<CellValue?>[
        TextCellValue(c.id),
        TextCellValue(c.name),
        TextCellValue(c.kind),
        TextCellValue(c.iconKey),
        IntCellValue(c.colorValue),
        IntCellValue(c.sortOrder),
        BoolCellValue(c.isSystem),
        TextCellValue(c.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(c.deleted),
      ]);
    }

    // 7. RecurringRules
    final recSheet = excel[recurringRulesSheet];
    recSheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('title'),
      TextCellValue('type'),
      TextCellValue('category'),
      TextCellValue('accountFrom'),
      TextCellValue('amountPaisa'),
      TextCellValue('frequency'),
      TextCellValue('dayOfMonth'),
      TextCellValue('nextDueDate'),
      TextCellValue('autoLog'),
      TextCellValue('notes'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
      TextCellValue('accountFromId'),
    ]);
    for (final r in recurring) {
      recSheet.appendRow(<CellValue?>[
        TextCellValue(r.id),
        TextCellValue(r.title),
        TextCellValue(r.type),
        TextCellValue(r.category),
        TextCellValue(r.accountFrom),
        IntCellValue(r.amount),
        TextCellValue(r.frequency),
        _optInt(r.dayOfMonth),
        TextCellValue(r.nextDueDate.toUtc().toIso8601String()),
        BoolCellValue(r.autoLog),
        _optText(r.notes),
        TextCellValue(r.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(r.deleted),
        _optText(r.accountFromId),
      ]);
    }

    // 8. Ious
    final iouSheet = excel[iousSheet];
    iouSheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('direction'),
      TextCellValue('personName'),
      TextCellValue('amountPaisa'),
      TextCellValue('givenDate'),
      TextCellValue('dueDate'),
      TextCellValue('isPaid'),
      TextCellValue('paidDate'),
      TextCellValue('notes'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
    ]);
    for (final i in ious) {
      iouSheet.appendRow(<CellValue?>[
        TextCellValue(i.id),
        TextCellValue(i.direction),
        TextCellValue(i.personName),
        IntCellValue(i.amount),
        TextCellValue(i.givenDate.toUtc().toIso8601String()),
        _optDateText(i.dueDate),
        BoolCellValue(i.isPaid),
        _optDateText(i.paidDate),
        _optText(i.notes),
        TextCellValue(i.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(i.deleted),
      ]);
    }

    // 8b. IouPayments
    final iouPaySheet = excel[iouPaymentsSheet];
    iouPaySheet.appendRow(<CellValue?>[
      TextCellValue('id'),
      TextCellValue('iouId'),
      TextCellValue('amountPaisa'),
      TextCellValue('paidDate'),
      TextCellValue('notes'),
      TextCellValue('updatedAt'),
      TextCellValue('deleted'),
    ]);
    for (final p in iouPayments) {
      iouPaySheet.appendRow(<CellValue?>[
        TextCellValue(p.id),
        TextCellValue(p.iouId),
        IntCellValue(p.amount),
        TextCellValue(p.paidDate.toUtc().toIso8601String()),
        _optText(p.notes),
        TextCellValue(p.updatedAt.toUtc().toIso8601String()),
        BoolCellValue(p.deleted),
      ]);
    }

    // 9. Settings (synced keys only)
    final setSheet = excel[settingsSheet];
    setSheet.appendRow(<CellValue?>[
      TextCellValue('key'),
      TextCellValue('value'),
    ]);
    final syncedKeys = allSettings.keys
        .where(SettingsDao.syncedSettingKeys.contains)
        .toList()
      ..sort();
    for (final key in syncedKeys) {
      setSheet.appendRow(<CellValue?>[
        TextCellValue(key),
        TextCellValue(allSettings[key] ?? ''),
      ]);
    }

    // 10. Metadata (format + schema versions and export timestamp)
    final metaSheet = excel[metadataSheet];
    metaSheet.appendRow(<CellValue?>[
      TextCellValue('key'),
      TextCellValue('value'),
    ]);
    metaSheet.appendRow(<CellValue?>[
      TextCellValue('formatVersion'),
      TextCellValue('$currentFormatVersion'),
    ]);
    metaSheet.appendRow(<CellValue?>[
      TextCellValue('dbSchemaVersion'),
      TextCellValue('${db.schemaVersion}'),
    ]);
    metaSheet.appendRow(<CellValue?>[
      TextCellValue('exportedAtUtc'),
      TextCellValue(DateTime.now().toUtc().toIso8601String()),
    ]);

    excel.setDefaultSheet(transactionsSheet);
    if (excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw StateError('Failed to encode Excel backup workbook.');
    }
    return Uint8List.fromList(encoded);
  }

  /// Pure parser that inspects an `.xlsx` byte buffer and returns row counts
  /// and non-fatal row-level errors without throwing.
  ExcelImportPreview parseWorkbook(Uint8List bytes) {
    final parsed = _parseInternal(bytes);
    return ExcelImportPreview(
      transactionsCount: parsed.transactions.length,
      accountsCount: parsed.accounts.length,
      loansCount: parsed.loans.length,
      goalsCount: parsed.goals.length,
      budgetsCount: parsed.budgets.length,
      categoriesCount: parsed.categories.length,
      recurringCount: parsed.recurring.length,
      iousCount: parsed.ious.length,
      iouPaymentsCount: parsed.iouPayments.length,
      settingsCount: parsed.settings.length,
      errors: List<String>.unmodifiable(parsed.errors),
    );
  }

  /// Parses [bytes] and merges valid rows with [db] using [SyncMerger]
  /// (newest `updatedAt` wins, tombstones persist) inside a single transaction.
  ///
  /// Fails closed: when any parse error is present, the database is left
  /// untouched unless [allowPartialOnErrors] is `true`.
  Future<ExcelImportResult> importWorkbook(
    AppDatabase db,
    Uint8List bytes, {
    bool allowPartialOnErrors = false,
  }) async {
    final parsed = _parseInternal(bytes);

    if (parsed.errors.isNotEmpty && !allowPartialOnErrors) {
      return ExcelImportResult(
        rowsApplied: 0,
        conflicts: 0,
        errors: List<String>.unmodifiable(parsed.errors),
      );
    }

    var rowsApplied = 0;
    var conflicts = 0;

    await db.transaction(() async {
      final localTxns =
          (await db.transactionsDao.allRows()).map(_TxnRow.fromDrift).toList();
      final localAccounts =
          (await db.accountsDao.allRows()).map(_AccountRow.fromDrift).toList();
      final localLoans =
          (await db.loansDao.allRows()).map(_LoanRow.fromDrift).toList();
      final localGoals =
          (await db.savingsDao.allRows()).map(_GoalRow.fromDrift).toList();
      final localBudgets =
          (await db.budgetDao.allRows()).map(_BudgetRow.fromDrift).toList();
      final localCategories = (await db.categoriesDao.allRows())
          .map(_CategoryRow.fromDrift)
          .toList();
      final localRecurring = (await db.recurringDao.allRows())
          .map(_RecurringRow.fromDrift)
          .toList();
      final localIous = (await db.select(db.ious).get())
          .map(_IouRow.fromDrift)
          .toList();
      final localIouPayments = (await db.iousDao.allPaymentRows())
          .map(_IouPaymentRow.fromDrift)
          .toList();
      final localSettings = await db.settingsDao.getAll();

      conflicts = _merger.conflictCount(localTxns, parsed.transactions) +
          _merger.conflictCount(localAccounts, parsed.accounts) +
          _merger.conflictCount(localLoans, parsed.loans) +
          _merger.conflictCount(localGoals, parsed.goals) +
          _merger.conflictCount(localBudgets, parsed.budgets) +
          _merger.conflictCount(localCategories, parsed.categories) +
          _merger.conflictCount(localRecurring, parsed.recurring) +
          _merger.conflictCount(localIous, parsed.ious) +
          _merger.conflictCount(localIouPayments, parsed.iouPayments);

      final mergedTxns = _merger.merge(localTxns, parsed.transactions);
      final mergedAccounts = _merger.merge(localAccounts, parsed.accounts);
      final mergedLoans = _merger.merge(localLoans, parsed.loans);
      final mergedGoals = _merger.merge(localGoals, parsed.goals);
      final mergedBudgets = _merger.merge(localBudgets, parsed.budgets);
      final mergedCategories =
          _merger.merge(localCategories, parsed.categories);
      final mergedRecurring = _merger.merge(localRecurring, parsed.recurring);
      final mergedIous = _merger.merge(localIous, parsed.ious);
      final mergedIouPayments =
          _merger.merge(localIouPayments, parsed.iouPayments);

      final txnsToApply = _diffToApply(localTxns, mergedTxns);
      final accountsToApply = _diffToApply(localAccounts, mergedAccounts);
      final loansToApply = _diffToApply(localLoans, mergedLoans);
      final goalsToApply = _diffToApply(localGoals, mergedGoals);
      final budgetsToApply = _diffToApply(localBudgets, mergedBudgets);
      final categoriesToApply =
          _diffToApply(localCategories, mergedCategories);
      final recurringToApply = _diffToApply(localRecurring, mergedRecurring);
      final iousToApply = _diffToApply(localIous, mergedIous);
      final iouPaymentsToApply =
          _diffToApply(localIouPayments, mergedIouPayments);

      for (final t in txnsToApply) {
        await db.into(db.transactions).insertOnConflictUpdate(
              TransactionsCompanion.insert(
                id: t.id,
                updatedAt: t.updatedAt,
                deleted: Value(t.deleted),
                date: t.date,
                type: t.type,
                category: t.category,
                description: Value(t.description),
                accountFrom: t.accountFrom,
                amount: t.amount,
                accountTo: Value(t.accountTo),
                accountFromId: Value(t.accountFromId),
                accountToId: Value(t.accountToId),
                linkedTo: Value(t.linkedTo),
                notes: Value(t.notes),
              ),
            );
        await db.syncDao.enqueue(entity: 'transaction', entityId: t.id);
      }

      for (final a in accountsToApply) {
        await db.into(db.accounts).insertOnConflictUpdate(
              AccountsCompanion.insert(
                id: a.id,
                updatedAt: a.updatedAt,
                deleted: Value(a.deleted),
                name: a.name,
                type: a.type,
                openingBalance: a.openingBalance,
                notes: Value(a.notes),
                creditLimit: Value(a.creditLimit),
                billingDay: Value(a.billingDay),
                dueDay: Value(a.dueDay),
                isArchived: Value(a.isArchived),
                includeInNetWorth: Value(a.includeInNetWorth),
              ),
            );
        await db.syncDao.enqueue(entity: 'account', entityId: a.id);
      }

      for (final l in loansToApply) {
        await db.into(db.loans).insertOnConflictUpdate(
              LoansCompanion.insert(
                id: l.id,
                updatedAt: l.updatedAt,
                deleted: Value(l.deleted),
                name: l.name,
                type: l.type,
                monthlyEmi: l.monthlyEmi,
                firstDueDate: l.firstDueDate,
                installmentsRemainingAtStart: l.installmentsRemainingAtStart,
                notes: Value(l.notes),
              ),
            );
        await db.syncDao.enqueue(entity: 'loan', entityId: l.id);
      }

      for (final g in goalsToApply) {
        await db.into(db.savingsGoals).insertOnConflictUpdate(
              SavingsGoalsCompanion.insert(
                id: g.id,
                updatedAt: g.updatedAt,
                deleted: Value(g.deleted),
                name: g.name,
                target: g.target,
                openingSaved: Value(g.openingSaved),
                targetDate: g.targetDate,
                notes: Value(g.notes),
              ),
            );
        await db.syncDao.enqueue(entity: 'savingsGoal', entityId: g.id);
      }

      for (final b in budgetsToApply) {
        await db.into(db.budgetLines).insertOnConflictUpdate(
              BudgetLinesCompanion.insert(
                id: b.id,
                updatedAt: b.updatedAt,
                deleted: Value(b.deleted),
                category: b.category,
                monthlyBudget: b.monthlyBudget,
              ),
            );
        await db.syncDao.enqueue(entity: 'budgetLine', entityId: b.id);
      }

      for (final c in categoriesToApply) {
        await db.into(db.categories).insertOnConflictUpdate(
              CategoriesCompanion.insert(
                id: c.id,
                updatedAt: c.updatedAt,
                deleted: Value(c.deleted),
                name: c.name,
                kind: c.kind,
                iconKey: c.iconKey,
                colorValue: c.colorValue,
                sortOrder: Value(c.sortOrder),
                isSystem: Value(c.isSystem),
              ),
            );
        await db.syncDao.enqueue(entity: 'category', entityId: c.id);
      }

      for (final r in recurringToApply) {
        await db.into(db.recurringRules).insertOnConflictUpdate(
              RecurringRulesCompanion.insert(
                id: r.id,
                updatedAt: r.updatedAt,
                deleted: Value(r.deleted),
                title: r.title,
                type: r.type,
                category: r.category,
                accountFrom: r.accountFrom,
                accountFromId: Value(r.accountFromId),
                amount: r.amount,
                frequency: r.frequency,
                dayOfMonth: Value(r.dayOfMonth),
                nextDueDate: r.nextDueDate,
                autoLog: Value(r.autoLog),
                notes: Value(r.notes),
              ),
            );
        await db.syncDao.enqueue(entity: 'recurringRule', entityId: r.id);
      }

      for (final i in iousToApply) {
        await db.into(db.ious).insertOnConflictUpdate(
              IousCompanion.insert(
                id: i.id,
                updatedAt: i.updatedAt,
                deleted: Value(i.deleted),
                direction: i.direction,
                personName: i.personName,
                amount: i.amount,
                givenDate: i.givenDate,
                dueDate: Value(i.dueDate),
                isPaid: Value(i.isPaid),
                paidDate: Value(i.paidDate),
                notes: Value(i.notes),
              ),
            );
        await db.syncDao.enqueue(entity: 'iou', entityId: i.id);
      }

      for (final p in iouPaymentsToApply) {
        await db.into(db.iouPayments).insertOnConflictUpdate(
              IouPaymentsCompanion.insert(
                id: p.id,
                updatedAt: p.updatedAt,
                deleted: Value(p.deleted),
                iouId: p.iouId,
                amount: p.amount,
                paidDate: p.paidDate,
                notes: Value(p.notes),
              ),
            );
        await db.syncDao.enqueue(entity: 'iouPayment', entityId: p.id);
      }

      var settingsApplied = 0;
      for (final entry in parsed.settings.entries) {
        if (!SettingsDao.syncedSettingKeys.contains(entry.key)) {
          continue;
        }
        if (localSettings[entry.key] != entry.value) {
          await db.settingsDao.put(entry.key, entry.value);
          settingsApplied++;
        }
      }

      rowsApplied = txnsToApply.length +
          accountsToApply.length +
          loansToApply.length +
          goalsToApply.length +
          budgetsToApply.length +
          categoriesToApply.length +
          recurringToApply.length +
          iousToApply.length +
          iouPaymentsToApply.length +
          settingsApplied;
    });

    return ExcelImportResult(
      rowsApplied: rowsApplied,
      conflicts: conflicts,
      errors: List<String>.unmodifiable(parsed.errors),
    );
  }

  _ParsedWorkbook _parseInternal(Uint8List bytes) {
    final errors = <String>[];
    final Excel excel;
    try {
      excel = Excel.decodeBytes(bytes);
    } catch (e) {
      errors.add('Workbook could not be decoded: $e');
      return _ParsedWorkbook(errors: errors);
    }

    final Map<String, Sheet> sheets;
    try {
      sheets = excel.tables;
    } catch (e) {
      errors.add('Workbook has no readable sheets: $e');
      return _ParsedWorkbook(errors: errors);
    }

    final transactions = _parseTransactions(sheets[transactionsSheet], errors);
    final accounts = _parseAccounts(sheets[accountsSheet], errors);
    final loans = _parseLoans(sheets[loansSheet], errors);
    final goals = _parseGoals(sheets[savingsGoalsSheet], errors);
    final budgets = _parseBudgets(sheets[budgetLinesSheet], errors);
    final categories = _parseCategories(sheets[categoriesSheet], errors);
    final recurring = _parseRecurring(sheets[recurringRulesSheet], errors);
    final ious = _parseIous(sheets[iousSheet], errors);
    final iouPayments = _parseIouPayments(sheets[iouPaymentsSheet], errors);
    final settings = _parseSettings(sheets[settingsSheet], errors);
    _validateMetadata(sheets[metadataSheet], errors);

    return _ParsedWorkbook(
      transactions: transactions,
      accounts: accounts,
      loans: loans,
      goals: goals,
      budgets: budgets,
      categories: categories,
      recurring: recurring,
      ious: ious,
      iouPayments: iouPayments,
      settings: settings,
      errors: errors,
    );
  }

  List<_TxnRow> _parseTransactions(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_TxnRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_TxnRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(
          row,
          headers,
          'id',
          transactionsSheet,
          rowNum,
        );
        final date = _reqDate(
          row,
          headers,
          'date',
          transactionsSheet,
          rowNum,
        );
        final rawType = _reqString(
          row,
          headers,
          'type',
          transactionsSheet,
          rowNum,
        );
        TransactionType? matchedType;
        for (final t in TransactionType.values) {
          if (t.name.toLowerCase() == rawType.toLowerCase()) {
            matchedType = t;
            break;
          }
        }
        if (matchedType == null) {
          throw _RowParseException(
            '$transactionsSheet row $rowNum: unknown transaction type "$rawType"',
          );
        }
        final type = matchedType.name;
        final category = _reqString(
          row,
          headers,
          'category',
          transactionsSheet,
          rowNum,
        );
        final description = _optString(row, headers, 'description') ?? '';
        final accountFrom = _reqString(
          row,
          headers,
          'accountFrom',
          transactionsSheet,
          rowNum,
        );
        final amount = _reqInt(
          row,
          headers,
          'amountPaisa',
          transactionsSheet,
          rowNum,
        );
        if (amount <= 0) {
          throw _RowParseException(
            '$transactionsSheet row $rowNum: amount must be greater than zero',
          );
        }
        final accountTo = _optString(row, headers, 'accountTo');
        final accountFromId = _optString(row, headers, 'accountFromId');
        final accountToId = _optString(row, headers, 'accountToId');
        final linkedTo = _optString(row, headers, 'linkedTo');
        final notes = _optString(row, headers, 'notes');
        final updatedAt = _reqDate(
          row,
          headers,
          'updatedAt',
          transactionsSheet,
          rowNum,
        );
        final deleted = _optBool(
          row,
          headers,
          'deleted',
          transactionsSheet,
          rowNum,
        );

        result.add(
          _TxnRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            date: date,
            type: type,
            category: category,
            description: description,
            accountFrom: accountFrom,
            amount: amount,
            accountTo: accountTo,
            accountFromId: accountFromId,
            accountToId: accountToId,
            linkedTo: linkedTo,
            notes: notes,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  List<_AccountRow> _parseAccounts(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_AccountRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_AccountRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(row, headers, 'id', accountsSheet, rowNum);
        final name = _reqString(row, headers, 'name', accountsSheet, rowNum);
        final rawType =
            _reqString(row, headers, 'type', accountsSheet, rowNum);
        AccountType? matchedType;
        for (final t in AccountType.values) {
          if (t.name.toLowerCase() == rawType.toLowerCase()) {
            matchedType = t;
            break;
          }
        }
        if (matchedType == null) {
          throw _RowParseException(
            '$accountsSheet row $rowNum: unknown account type "$rawType"',
          );
        }
        final type = matchedType.name;
        final openingBalance = _reqInt(
          row,
          headers,
          'openingBalancePaisa',
          accountsSheet,
          rowNum,
        );
        final notes = _optString(row, headers, 'notes');
        final creditLimit = _optIntVal(
          row,
          headers,
          'creditLimitPaisa',
          accountsSheet,
          rowNum,
        );
        if (creditLimit != null && creditLimit <= 0) {
          throw _RowParseException(
            '$accountsSheet row $rowNum: creditLimit must be greater than zero',
          );
        }
        final billingDay = _optIntVal(
          row,
          headers,
          'billingDay',
          accountsSheet,
          rowNum,
        );
        final dueDay = _optIntVal(
          row,
          headers,
          'dueDay',
          accountsSheet,
          rowNum,
        );
        for (final (label, day) in [('billingDay', billingDay), ('dueDay', dueDay)]) {
          if (day != null && (day < 1 || day > 31)) {
            throw _RowParseException(
              '$accountsSheet row $rowNum: $label must be between 1 and 31',
            );
          }
        }
        final updatedAt = _reqDate(
          row,
          headers,
          'updatedAt',
          accountsSheet,
          rowNum,
        );
        final deleted = _optBool(
          row,
          headers,
          'deleted',
          accountsSheet,
          rowNum,
        );
        final isArchived = _optBool(
          row,
          headers,
          'isArchived',
          accountsSheet,
          rowNum,
        );
        final includeInNetWorth = _optBool(
          row,
          headers,
          'includeInNetWorth',
          accountsSheet,
          rowNum,
          defaultValue: true,
        );

        result.add(
          _AccountRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            name: name,
            type: type,
            openingBalance: openingBalance,
            notes: notes,
            creditLimit: creditLimit,
            billingDay: billingDay,
            dueDay: dueDay,
            isArchived: isArchived,
            includeInNetWorth: includeInNetWorth,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  List<_LoanRow> _parseLoans(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_LoanRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_LoanRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(row, headers, 'id', loansSheet, rowNum);
        final name = _reqString(row, headers, 'name', loansSheet, rowNum);
        final type = _reqString(row, headers, 'type', loansSheet, rowNum);
        final monthlyEmi = _reqInt(
          row,
          headers,
          'monthlyEmiPaisa',
          loansSheet,
          rowNum,
        );
        final firstDueDate = _reqDate(
          row,
          headers,
          'firstDueDate',
          loansSheet,
          rowNum,
        );
        final installments = _reqInt(
          row,
          headers,
          'installmentsRemainingAtStart',
          loansSheet,
          rowNum,
        );
        final notes = _optString(row, headers, 'notes');
        final updatedAt = _reqDate(
          row,
          headers,
          'updatedAt',
          loansSheet,
          rowNum,
        );
        final deleted = _optBool(row, headers, 'deleted', loansSheet, rowNum);

        result.add(
          _LoanRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            name: name,
            type: type,
            monthlyEmi: monthlyEmi,
            firstDueDate: firstDueDate,
            installmentsRemainingAtStart: installments,
            notes: notes,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  List<_GoalRow> _parseGoals(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_GoalRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_GoalRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(row, headers, 'id', savingsGoalsSheet, rowNum);
        final name =
            _reqString(row, headers, 'name', savingsGoalsSheet, rowNum);
        final target = _reqInt(
          row,
          headers,
          'targetPaisa',
          savingsGoalsSheet,
          rowNum,
        );
        final openingSaved = _optIntVal(
              row,
              headers,
              'openingSavedPaisa',
              savingsGoalsSheet,
              rowNum,
            ) ??
            0;
        final targetDate = _reqDate(
          row,
          headers,
          'targetDate',
          savingsGoalsSheet,
          rowNum,
        );
        final notes = _optString(row, headers, 'notes');
        final updatedAt = _reqDate(
          row,
          headers,
          'updatedAt',
          savingsGoalsSheet,
          rowNum,
        );
        final deleted = _optBool(
          row,
          headers,
          'deleted',
          savingsGoalsSheet,
          rowNum,
        );

        result.add(
          _GoalRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            name: name,
            target: target,
            openingSaved: openingSaved,
            targetDate: targetDate,
            notes: notes,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  List<_BudgetRow> _parseBudgets(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_BudgetRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_BudgetRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(row, headers, 'id', budgetLinesSheet, rowNum);
        final category =
            _reqString(row, headers, 'category', budgetLinesSheet, rowNum);
        final monthlyBudget = _reqInt(
          row,
          headers,
          'monthlyBudgetPaisa',
          budgetLinesSheet,
          rowNum,
        );
        final updatedAt = _reqDate(
          row,
          headers,
          'updatedAt',
          budgetLinesSheet,
          rowNum,
        );
        final deleted = _optBool(
          row,
          headers,
          'deleted',
          budgetLinesSheet,
          rowNum,
        );

        result.add(
          _BudgetRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            category: category,
            monthlyBudget: monthlyBudget,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  List<_CategoryRow> _parseCategories(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_CategoryRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_CategoryRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(row, headers, 'id', categoriesSheet, rowNum);
        final name = _reqString(row, headers, 'name', categoriesSheet, rowNum);
        final kind = _reqString(row, headers, 'kind', categoriesSheet, rowNum);
        final iconKey =
            _reqString(row, headers, 'iconKey', categoriesSheet, rowNum);
        final colorValue = _reqInt(
          row,
          headers,
          'colorValue',
          categoriesSheet,
          rowNum,
        );
        final sortOrder = _optIntVal(
              row,
              headers,
              'sortOrder',
              categoriesSheet,
              rowNum,
            ) ??
            0;
        final isSystem = _optBool(
          row,
          headers,
          'isSystem',
          categoriesSheet,
          rowNum,
        );
        final updatedAt = _reqDate(
          row,
          headers,
          'updatedAt',
          categoriesSheet,
          rowNum,
        );
        final deleted = _optBool(
          row,
          headers,
          'deleted',
          categoriesSheet,
          rowNum,
        );

        result.add(
          _CategoryRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            name: name,
            kind: kind,
            iconKey: iconKey,
            colorValue: colorValue,
            sortOrder: sortOrder,
            isSystem: isSystem,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  List<_RecurringRow> _parseRecurring(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_RecurringRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_RecurringRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(row, headers, 'id', recurringRulesSheet, rowNum);
        final title =
            _reqString(row, headers, 'title', recurringRulesSheet, rowNum);
        final type =
            _reqString(row, headers, 'type', recurringRulesSheet, rowNum);
        final category =
            _reqString(row, headers, 'category', recurringRulesSheet, rowNum);
        final accountFrom = _reqString(
          row,
          headers,
          'accountFrom',
          recurringRulesSheet,
          rowNum,
        );
        final amount = _reqInt(
          row,
          headers,
          'amountPaisa',
          recurringRulesSheet,
          rowNum,
        );
        final frequency =
            _reqString(row, headers, 'frequency', recurringRulesSheet, rowNum);
        final dayOfMonth = _optIntVal(
          row,
          headers,
          'dayOfMonth',
          recurringRulesSheet,
          rowNum,
        );
        final nextDueDate = _reqDate(
          row,
          headers,
          'nextDueDate',
          recurringRulesSheet,
          rowNum,
        );
        final autoLog = _optBool(
          row,
          headers,
          'autoLog',
          recurringRulesSheet,
          rowNum,
        );
        final notes = _optString(row, headers, 'notes');
        final updatedAt = _reqDate(
          row,
          headers,
          'updatedAt',
          recurringRulesSheet,
          rowNum,
        );
        final deleted = _optBool(
          row,
          headers,
          'deleted',
          recurringRulesSheet,
          rowNum,
        );
        final accountFromId = _optString(row, headers, 'accountFromId');

        result.add(
          _RecurringRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            title: title,
            type: type,
            category: category,
            accountFrom: accountFrom,
            accountFromId: accountFromId,
            amount: amount,
            frequency: frequency,
            dayOfMonth: dayOfMonth,
            nextDueDate: nextDueDate,
            autoLog: autoLog,
            notes: notes,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  List<_IouRow> _parseIous(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_IouRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_IouRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(row, headers, 'id', iousSheet, rowNum);
        final rawDirection =
            _reqString(row, headers, 'direction', iousSheet, rowNum);
        final direction = rawDirection.toLowerCase();
        if (direction != 'pabo' && direction != 'dibo') {
          throw _RowParseException(
            '$iousSheet row $rowNum: unknown direction "$rawDirection"',
          );
        }
        final personName =
            _reqString(row, headers, 'personName', iousSheet, rowNum);
        final amount = _reqInt(
          row,
          headers,
          'amountPaisa',
          iousSheet,
          rowNum,
        );
        if (amount <= 0) {
          throw _RowParseException(
            '$iousSheet row $rowNum: amount must be greater than zero',
          );
        }
        final givenDate = _reqDate(
          row,
          headers,
          'givenDate',
          iousSheet,
          rowNum,
        );
        final dueDate = _optDate(
          row,
          headers,
          'dueDate',
          iousSheet,
          rowNum,
        );
        final isPaid = _optBool(
          row,
          headers,
          'isPaid',
          iousSheet,
          rowNum,
        );
        final paidDate = _optDate(
          row,
          headers,
          'paidDate',
          iousSheet,
          rowNum,
        );
        final notes = _optString(row, headers, 'notes');
        final updatedAt = _reqDate(
          row,
          headers,
          'updatedAt',
          iousSheet,
          rowNum,
        );
        final deleted = _optBool(
          row,
          headers,
          'deleted',
          iousSheet,
          rowNum,
        );

        result.add(
          _IouRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            direction: direction,
            personName: personName,
            amount: amount,
            givenDate: givenDate,
            dueDate: dueDate,
            isPaid: isPaid,
            paidDate: paidDate,
            notes: notes,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  List<_IouPaymentRow> _parseIouPayments(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <_IouPaymentRow>[];
    final headers = _headerMap(sheet.rows.first);
    final result = <_IouPaymentRow>[];

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final id = _reqString(row, headers, 'id', iouPaymentsSheet, rowNum);
        final iouId =
            _reqString(row, headers, 'iouId', iouPaymentsSheet, rowNum);
        final amount =
            _reqInt(row, headers, 'amountPaisa', iouPaymentsSheet, rowNum);
        if (amount <= 0) {
          throw _RowParseException(
            '$iouPaymentsSheet row $rowNum: amount must be greater than zero',
          );
        }
        final paidDate =
            _reqDate(row, headers, 'paidDate', iouPaymentsSheet, rowNum);
        final notes = _optString(row, headers, 'notes');
        final updatedAt =
            _reqDate(row, headers, 'updatedAt', iouPaymentsSheet, rowNum);
        final deleted =
            _optBool(row, headers, 'deleted', iouPaymentsSheet, rowNum);

        result.add(
          _IouPaymentRow(
            id: id,
            updatedAt: updatedAt,
            deleted: deleted,
            iouId: iouId,
            amount: amount,
            paidDate: paidDate,
            notes: notes,
          ),
        );
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  Map<String, String> _parseSettings(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return <String, String>{};
    final headers = _headerMap(sheet.rows.first);
    final result = <String, String>{};

    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final rowNum = i + 1;
      try {
        final key = _reqString(row, headers, 'key', settingsSheet, rowNum);
        if (!SettingsDao.syncedSettingKeys.contains(key)) {
          continue;
        }
        final value = _optString(row, headers, 'value') ?? '';
        result[key] = value;
      } on _RowParseException catch (e) {
        errors.add(e.message);
      }
    }
    return result;
  }

  void _validateMetadata(Sheet? sheet, List<String> errors) {
    if (sheet == null || sheet.rows.isEmpty) return;
    final headers = _headerMap(sheet.rows.first);
    if (!headers.containsKey('key') || !headers.containsKey('value')) return;

    final meta = <String, String>{};
    for (var i = 1; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (_isBlankRow(row)) continue;
      final key = _optString(row, headers, 'key');
      if (key == null) continue;
      meta[key] = _cellAsString(_cellAt(row, headers, 'value'))?.trim() ?? '';
    }

    final raw = meta['formatVersion'];
    final version = raw == null ? null : int.tryParse(raw);
    if (version == null) {
      errors.add(
        '$metadataSheet: missing or invalid formatVersion '
        '"${raw ?? ''}" (backup format version unsupported)',
      );
    } else if (version < 1 || version > currentFormatVersion) {
      errors.add(
        '$metadataSheet: unsupported backup format version $version '
        '(supported: 1..$currentFormatVersion)',
      );
    }
  }

  static List<T> _diffToApply<T extends VersionedRow>(
    List<T> baseline,
    List<T> merged,
  ) {
    final baseById = <String, T>{for (final b in baseline) b.id: b};
    return merged.where((m) {
      final existing = baseById[m.id];
      if (existing == null) return true;
      return m.updatedAt.isAfter(existing.updatedAt);
    }).toList();
  }

  static CellValue? _optText(String? v) => v == null ? null : TextCellValue(v);

  static CellValue? _optDateText(DateTime? v) =>
      v == null ? null : TextCellValue(v.toUtc().toIso8601String());

  static CellValue? _optInt(int? v) => v == null ? null : IntCellValue(v);

  static Map<String, int> _headerMap(List<Data?> headerRow) {
    final map = <String, int>{};
    for (var i = 0; i < headerRow.length; i++) {
      final raw = _cellAsString(headerRow[i]?.value)?.trim();
      if (raw != null && raw.isNotEmpty) {
        map[raw] = i;
      }
    }
    return map;
  }

  static bool _isBlankRow(List<Data?> row) {
    for (final cell in row) {
      final v = cell?.value;
      if (v == null) continue;
      if (v is TextCellValue) {
        if (v.toString().trim().isNotEmpty) return false;
      } else {
        return false;
      }
    }
    return true;
  }

  static CellValue? _cellAt(
    List<Data?> row,
    Map<String, int> headers,
    String column,
  ) {
    final idx = headers[column];
    if (idx == null || idx < 0 || idx >= row.length) return null;
    return row[idx]?.value;
  }

  static String? _cellAsString(CellValue? value) {
    if (value == null) return null;
    return switch (value) {
      TextCellValue() => value.toString(),
      IntCellValue() => value.value.toString(),
      DoubleCellValue() => value.value.toString(),
      BoolCellValue() => value.value.toString(),
      DateCellValue() => value.asDateTimeUtc().toIso8601String(),
      DateTimeCellValue() => value.asDateTimeUtc().toIso8601String(),
      TimeCellValue() => value.toString(),
      FormulaCellValue() => value.formula,
    };
  }

  static String _reqString(
    List<Data?> row,
    Map<String, int> headers,
    String column,
    String sheetName,
    int rowNum,
  ) {
    final raw = _cellAsString(_cellAt(row, headers, column))?.trim();
    if (raw == null || raw.isEmpty) {
      throw _RowParseException('$sheetName row $rowNum: missing $column');
    }
    return raw;
  }

  static String? _optString(
    List<Data?> row,
    Map<String, int> headers,
    String column,
  ) {
    final raw = _cellAsString(_cellAt(row, headers, column))?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  static int _reqInt(
    List<Data?> row,
    Map<String, int> headers,
    String column,
    String sheetName,
    int rowNum,
  ) {
    final cell = _cellAt(row, headers, column);
    if (cell == null) {
      throw _RowParseException('$sheetName row $rowNum: missing $column');
    }
    final parsed = _tryParseInt(cell);
    if (parsed == null) {
      throw _RowParseException(
        '$sheetName row $rowNum: invalid integer $column "${_cellAsString(cell)}"',
      );
    }
    return parsed;
  }

  static int? _optIntVal(
    List<Data?> row,
    Map<String, int> headers,
    String column,
    String sheetName,
    int rowNum,
  ) {
    final cell = _cellAt(row, headers, column);
    if (cell == null) return null;
    if (cell is TextCellValue && cell.toString().trim().isEmpty) {
      return null;
    }
    final parsed = _tryParseInt(cell);
    if (parsed == null) {
      throw _RowParseException(
        '$sheetName row $rowNum: invalid integer $column "${_cellAsString(cell)}"',
      );
    }
    return parsed;
  }

  static int? _tryParseInt(CellValue cell) {
    return switch (cell) {
      IntCellValue() => cell.value,
      DoubleCellValue() => cell.value.isFinite &&
              cell.value == cell.value.truncateToDouble()
          ? cell.value.toInt()
          : null,
      TextCellValue() => int.tryParse(cell.toString().trim()),
      _ => null,
    };
  }

  static DateTime _reqDate(
    List<Data?> row,
    Map<String, int> headers,
    String column,
    String sheetName,
    int rowNum,
  ) {
    final cell = _cellAt(row, headers, column);
    if (cell == null) {
      throw _RowParseException('$sheetName row $rowNum: missing $column');
    }
    final parsed = _tryParseDate(cell);
    if (parsed == null) {
      throw _RowParseException(
        '$sheetName row $rowNum: invalid $column "${_cellAsString(cell)}"',
      );
    }
    return parsed;
  }

  static DateTime? _optDate(
    List<Data?> row,
    Map<String, int> headers,
    String column,
    String sheetName,
    int rowNum,
  ) {
    final cell = _cellAt(row, headers, column);
    if (cell == null) return null;
    if (cell is TextCellValue && cell.toString().trim().isEmpty) {
      return null;
    }
    final parsed = _tryParseDate(cell);
    if (parsed == null) {
      throw _RowParseException(
        '$sheetName row $rowNum: invalid $column "${_cellAsString(cell)}"',
      );
    }
    return parsed;
  }

  static DateTime? _tryParseDate(CellValue cell) {
    return switch (cell) {
      DateTimeCellValue() => cell.asDateTimeUtc(),
      DateCellValue() => cell.asDateTimeUtc(),
      TextCellValue() => DateTime.tryParse(cell.toString().trim())?.toUtc(),
      _ => null,
    };
  }

  static bool _optBool(
    List<Data?> row,
    Map<String, int> headers,
    String column,
    String sheetName,
    int rowNum, {
    bool defaultValue = false,
  }) {
    final cell = _cellAt(row, headers, column);
    if (cell == null) return defaultValue;
    switch (cell) {
      case BoolCellValue():
        return cell.value;
      case IntCellValue():
        if (cell.value == 0) return false;
        if (cell.value == 1) return true;
        throw _RowParseException(
          '$sheetName row $rowNum: invalid boolean $column "${cell.value}"',
        );
      case TextCellValue():
        final normalized = cell.toString().trim().toLowerCase();
        if (normalized.isEmpty) {
          return defaultValue;
        }
        if (normalized == 'false' || normalized == '0' || normalized == 'no') {
          return false;
        }
        if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
          return true;
        }
        throw _RowParseException(
          '$sheetName row $rowNum: invalid boolean $column "${cell.toString()}"',
        );
      default:
        throw _RowParseException(
          '$sheetName row $rowNum: invalid boolean $column "${_cellAsString(cell)}"',
        );
    }
  }
}

class _RowParseException implements Exception {
  const _RowParseException(this.message);

  final String message;
}

class _ParsedWorkbook {
  const _ParsedWorkbook({
    this.transactions = const <_TxnRow>[],
    this.accounts = const <_AccountRow>[],
    this.loans = const <_LoanRow>[],
    this.goals = const <_GoalRow>[],
    this.budgets = const <_BudgetRow>[],
    this.categories = const <_CategoryRow>[],
    this.recurring = const <_RecurringRow>[],
    this.ious = const <_IouRow>[],
    this.iouPayments = const <_IouPaymentRow>[],
    this.settings = const <String, String>{},
    this.errors = const <String>[],
  });

  final List<_TxnRow> transactions;
  final List<_AccountRow> accounts;
  final List<_LoanRow> loans;
  final List<_GoalRow> goals;
  final List<_BudgetRow> budgets;
  final List<_CategoryRow> categories;
  final List<_RecurringRow> recurring;
  final List<_IouRow> ious;
  final List<_IouPaymentRow> iouPayments;
  final Map<String, String> settings;
  final List<String> errors;
}

class _TxnRow extends VersionedRow {
  const _TxnRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.date,
    required this.type,
    required this.category,
    required this.description,
    required this.accountFrom,
    required this.amount,
    required this.accountTo,
    required this.accountFromId,
    required this.accountToId,
    required this.linkedTo,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _TxnRow.fromDrift(Transaction t) => _TxnRow(
        id: t.id,
        updatedAt: t.updatedAt.toUtc(),
        deleted: t.deleted,
        date: t.date.toUtc(),
        type: t.type,
        category: t.category,
        description: t.description,
        accountFrom: t.accountFrom,
        amount: t.amount,
        accountTo: t.accountTo,
        accountFromId: t.accountFromId,
        accountToId: t.accountToId,
        linkedTo: t.linkedTo,
        notes: t.notes,
      );

  final DateTime date;
  final String type;
  final String category;
  final String description;
  final String accountFrom;
  final int amount;
  final String? accountTo;
  final String? accountFromId;
  final String? accountToId;
  final String? linkedTo;
  final String? notes;
}

class _AccountRow extends VersionedRow {
  const _AccountRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.name,
    required this.type,
    required this.openingBalance,
    required this.notes,
    required this.creditLimit,
    required this.billingDay,
    required this.dueDay,
    required this.isArchived,
    required this.includeInNetWorth,
  }) : super(id, updatedAt, deleted);

  factory _AccountRow.fromDrift(Account a) => _AccountRow(
        id: a.id,
        updatedAt: a.updatedAt.toUtc(),
        deleted: a.deleted,
        name: a.name,
        type: a.type,
        openingBalance: a.openingBalance,
        notes: a.notes,
        creditLimit: a.creditLimit,
        billingDay: a.billingDay,
        dueDay: a.dueDay,
        isArchived: a.isArchived,
        includeInNetWorth: a.includeInNetWorth,
      );

  final String name;
  final String type;
  final int openingBalance;
  final String? notes;
  final int? creditLimit;
  final int? billingDay;
  final int? dueDay;
  final bool isArchived;
  final bool includeInNetWorth;
}

class _LoanRow extends VersionedRow {
  const _LoanRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.name,
    required this.type,
    required this.monthlyEmi,
    required this.firstDueDate,
    required this.installmentsRemainingAtStart,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _LoanRow.fromDrift(Loan l) => _LoanRow(
        id: l.id,
        updatedAt: l.updatedAt.toUtc(),
        deleted: l.deleted,
        name: l.name,
        type: l.type,
        monthlyEmi: l.monthlyEmi,
        firstDueDate: l.firstDueDate.toUtc(),
        installmentsRemainingAtStart: l.installmentsRemainingAtStart,
        notes: l.notes,
      );

  final String name;
  final String type;
  final int monthlyEmi;
  final DateTime firstDueDate;
  final int installmentsRemainingAtStart;
  final String? notes;
}

class _GoalRow extends VersionedRow {
  const _GoalRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.name,
    required this.target,
    required this.openingSaved,
    required this.targetDate,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _GoalRow.fromDrift(SavingsGoal g) => _GoalRow(
        id: g.id,
        updatedAt: g.updatedAt.toUtc(),
        deleted: g.deleted,
        name: g.name,
        target: g.target,
        openingSaved: g.openingSaved,
        targetDate: g.targetDate.toUtc(),
        notes: g.notes,
      );

  final String name;
  final int target;
  final int openingSaved;
  final DateTime targetDate;
  final String? notes;
}

class _BudgetRow extends VersionedRow {
  const _BudgetRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.category,
    required this.monthlyBudget,
  }) : super(id, updatedAt, deleted);

  factory _BudgetRow.fromDrift(BudgetLine b) => _BudgetRow(
        id: b.id,
        updatedAt: b.updatedAt.toUtc(),
        deleted: b.deleted,
        category: b.category,
        monthlyBudget: b.monthlyBudget,
      );

  final String category;
  final int monthlyBudget;
}

class _CategoryRow extends VersionedRow {
  const _CategoryRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.name,
    required this.kind,
    required this.iconKey,
    required this.colorValue,
    required this.sortOrder,
    required this.isSystem,
  }) : super(id, updatedAt, deleted);

  factory _CategoryRow.fromDrift(Category c) => _CategoryRow(
        id: c.id,
        updatedAt: c.updatedAt.toUtc(),
        deleted: c.deleted,
        name: c.name,
        kind: c.kind,
        iconKey: c.iconKey,
        colorValue: c.colorValue,
        sortOrder: c.sortOrder,
        isSystem: c.isSystem,
      );

  final String name;
  final String kind;
  final String iconKey;
  final int colorValue;
  final int sortOrder;
  final bool isSystem;
}

class _RecurringRow extends VersionedRow {
  const _RecurringRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.title,
    required this.type,
    required this.category,
    required this.accountFrom,
    required this.accountFromId,
    required this.amount,
    required this.frequency,
    required this.dayOfMonth,
    required this.nextDueDate,
    required this.autoLog,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _RecurringRow.fromDrift(RecurringRule r) => _RecurringRow(
        id: r.id,
        updatedAt: r.updatedAt.toUtc(),
        deleted: r.deleted,
        title: r.title,
        type: r.type,
        category: r.category,
        accountFrom: r.accountFrom,
        accountFromId: r.accountFromId,
        amount: r.amount,
        frequency: r.frequency,
        dayOfMonth: r.dayOfMonth,
        nextDueDate: r.nextDueDate.toUtc(),
        autoLog: r.autoLog,
        notes: r.notes,
      );

  final String title;
  final String type;
  final String category;
  final String accountFrom;
  final String? accountFromId;
  final int amount;
  final String frequency;
  final int? dayOfMonth;
  final DateTime nextDueDate;
  final bool autoLog;
  final String? notes;
}

class _IouRow extends VersionedRow {
  const _IouRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.direction,
    required this.personName,
    required this.amount,
    required this.givenDate,
    required this.dueDate,
    required this.isPaid,
    required this.paidDate,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _IouRow.fromDrift(IousData i) => _IouRow(
        id: i.id,
        updatedAt: i.updatedAt.toUtc(),
        deleted: i.deleted,
        direction: i.direction,
        personName: i.personName,
        amount: i.amount,
        givenDate: i.givenDate.toUtc(),
        dueDate: i.dueDate?.toUtc(),
        isPaid: i.isPaid,
        paidDate: i.paidDate?.toUtc(),
        notes: i.notes,
      );

  final String direction;
  final String personName;
  final int amount;
  final DateTime givenDate;
  final DateTime? dueDate;
  final bool isPaid;
  final DateTime? paidDate;
  final String? notes;
}

class _IouPaymentRow extends VersionedRow {
  const _IouPaymentRow({
    required String id,
    required DateTime updatedAt,
    required bool deleted,
    required this.iouId,
    required this.amount,
    required this.paidDate,
    required this.notes,
  }) : super(id, updatedAt, deleted);

  factory _IouPaymentRow.fromDrift(IouPayment p) => _IouPaymentRow(
        id: p.id,
        updatedAt: p.updatedAt.toUtc(),
        deleted: p.deleted,
        iouId: p.iouId,
        amount: p.amount,
        paidDate: p.paidDate.toUtc(),
        notes: p.notes,
      );

  final String iouId;
  final int amount;
  final DateTime paidDate;
  final String? notes;
}
