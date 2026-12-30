import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/export/excel_backup_service.dart';

void main() {
  const service = ExcelBackupService();
  late AppDatabase db1;
  late AppDatabase db2;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db1 = AppDatabase.forTesting(NativeDatabase.memory());
    db2 = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db1.close();
    await db2.close();
  });

  test(
    'round-trip export from DB1 to DB2 preserves all 7 tables and synced settings with exact paisa values',
    () async {
      final t1 = DateTime.utc(2026, 11, 20, 10, 30, 0);
      final t2 = DateTime.utc(2026, 11, 21, 14, 15, 0);

      // Accounts (including credit card fields).
      await db1.accountsDao.upsert(
        id: 'acc-cash',
        name: 'Cash Wallet',
        type: 'cash',
        openingBalance: 150075,
        notes: 'Daily petty cash',
        updatedAt: t1,
      );
      await db1.accountsDao.upsert(
        id: 'acc-cc',
        name: 'City Amex',
        type: 'creditCard',
        openingBalance: -245050,
        notes: 'Primary card',
        creditLimit: 50000000,
        billingDay: 15,
        dueDay: 5,
        updatedAt: t2,
      );

      // Transactions (expense + transfer + debtPayment).
      await db1.transactionsDao.upsert(
        id: 'tx-1',
        date: DateTime.utc(2026, 11, 18, 8, 0, 0),
        type: 'expense',
        category: 'Food & Groceries',
        description: 'Weekly bazar',
        accountFrom: 'Cash Wallet',
        amount: 45325,
        notes: 'Shwapno',
        updatedAt: t1,
      );
      await db1.transactionsDao.upsert(
        id: 'tx-2',
        date: DateTime.utc(2026, 11, 19, 9, 0, 0),
        type: 'transfer',
        category: 'Transfer',
        description: 'Pay card bill',
        accountFrom: 'Cash Wallet',
        accountTo: 'City Amex',
        amount: 100000,
        updatedAt: t2,
      );
      await db1.transactionsDao.upsert(
        id: 'tx-3',
        date: DateTime.utc(2026, 11, 20, 12, 0, 0),
        type: 'debtPayment',
        category: 'EMI',
        description: 'Car installment',
        accountFrom: 'Cash Wallet',
        amount: 2500000,
        linkedTo: 'Car EMI',
        updatedAt: t2,
      );

      // Loans.
      await db1.loansDao.upsert(
        id: 'loan-1',
        name: 'Car EMI',
        type: 'EMI',
        monthlyEmi: 2500000,
        firstDueDate: DateTime.utc(2026, 12, 10),
        installmentsRemainingAtStart: 24,
        notes: 'BRAC Bank',
        updatedAt: t1,
      );

      // SavingsGoals.
      await db1.savingsDao.upsert(
        id: 'goal-1',
        name: 'Emergency Fund',
        target: 60000000,
        openingSaved: 12500050,
        targetDate: DateTime.utc(2027, 12, 31),
        notes: '6 months expenses',
        updatedAt: t1,
      );

      // BudgetLines.
      await db1.budgetDao.upsert(
        id: 'bud-1',
        category: 'Food & Groceries',
        monthlyBudget: 1800000,
        updatedAt: t1,
      );

      // Categories.
      await db1.categoriesDao.upsert(
        id: 'cat-1',
        name: 'Food & Groceries',
        kind: 'expense',
        iconKey: 'restaurant',
        colorValue: 0xFFE65100,
        sortOrder: 1,
        isSystem: true,
        updatedAt: t1,
      );
      await db1.categoriesDao.upsert(
        id: 'cat-2',
        name: 'Freelance',
        kind: 'income',
        iconKey: 'work',
        colorValue: 0xFF2E7D32,
        sortOrder: 15,
        isSystem: false,
        updatedAt: t2,
      );

      // RecurringRules.
      await db1.recurringDao.upsert(
        id: 'rec-1',
        title: 'Fiber Internet',
        type: 'expense',
        category: 'Utilities',
        accountFrom: 'Cash Wallet',
        amount: 120000,
        frequency: 'monthly',
        dayOfMonth: 5,
        nextDueDate: DateTime.utc(2026, 12, 5),
        autoLog: true,
        notes: 'AmberIT',
        updatedAt: t1,
      );

      // Settings (synced + device-local).
      await db1.settingsDao.put('currency', 'BDT');
      await db1.settingsDao.put('themeMode', 'dark');
      await db1.settingsDao.put('numberGrouping', 'southAsian');
      await db1.settingsDao.put('emiReminderLeadDays', '3');
      await db1.settingsDao.put('lastSyncAt', '2026-11-21T12:00:00Z');
      await db1.settingsDao.put('syncUserId', 'user-123');

      final bytes = await service.exportWorkbookBytes(db1);

      // Verify workbook sheets (10 expected sheets, no default Sheet1).
      final decoded = Excel.decodeBytes(bytes);
      expect(decoded.tables.containsKey('Sheet1'), isFalse);
      expect(
        decoded.tables.keys.toSet(),
        equals({
          'Transactions',
          'Accounts',
          'Loans',
          'SavingsGoals',
          'BudgetLines',
          'Categories',
          'RecurringRules',
          'Ious',
          'IouPayments',
          'Settings',
          'Metadata',
        }),
      );

      // Verify Metadata sheet contents.
      final metaSheet = decoded[ExcelBackupService.metadataSheet];
      final meta = <String, String>{};
      for (var i = 1; i < metaSheet.rows.length; i++) {
        final row = metaSheet.rows[i];
        if (row.isEmpty) continue;
        final key = row[0]?.value?.toString();
        if (key == null) continue;
        meta[key] = row[1]?.value?.toString() ?? '';
      }
      expect(meta['formatVersion'], '1');
      expect(meta['dbSchemaVersion'], '${db1.schemaVersion}');
      expect(meta['exportedAtUtc'], isNotEmpty);

      // Preview before importing.
      final preview = service.parseWorkbook(bytes);
      expect(preview.hasErrors, isFalse);
      expect(preview.transactionsCount, 3);
      expect(preview.accountsCount, 2);
      expect(preview.loansCount, 1);
      expect(preview.goalsCount, 1);
      expect(preview.budgetsCount, 1);
      expect(preview.categoriesCount, 2);
      expect(preview.recurringCount, 1);
      expect(preview.settingsCount, 4);
      expect(preview.totalRows, 15);

      // Import into empty DB2.
      final result = await service.importWorkbook(db2, bytes);
      expect(result.errors, isEmpty);
      expect(result.conflicts, 0);
      expect(result.rowsApplied, 15);
      expect(await db2.syncDao.pendingCount(), 15);

      // Verify Accounts (including creditLimit, billingDay, dueDay).
      final db2Accounts = {
        for (final a in await db2.accountsDao.allRows()) a.id: a,
      };
      expect(db2Accounts.length, 2);
      final cash = db2Accounts['acc-cash']!;
      expect(cash.name, 'Cash Wallet');
      expect(cash.openingBalance, 150075);
      expect(cash.creditLimit, isNull);
      expect(cash.billingDay, isNull);
      expect(cash.dueDay, isNull);
      expect(cash.notes, 'Daily petty cash');

      final cc = db2Accounts['acc-cc']!;
      expect(cc.name, 'City Amex');
      expect(cc.type, 'creditCard');
      expect(cc.openingBalance, -245050);
      expect(cc.creditLimit, 50000000);
      expect(cc.billingDay, 15);
      expect(cc.dueDay, 5);
      expect(cc.updatedAt.toUtc(), t2);

      // Verify Transactions.
      final db2Txns = {
        for (final t in await db2.transactionsDao.allRows()) t.id: t,
      };
      expect(db2Txns.length, 3);
      expect(db2Txns['tx-1']!.amount, 45325);
      expect(db2Txns['tx-1']!.description, 'Weekly bazar');
      expect(db2Txns['tx-1']!.notes, 'Shwapno');
      expect(db2Txns['tx-2']!.accountTo, 'City Amex');
      expect(db2Txns['tx-3']!.linkedTo, 'Car EMI');

      // Verify Loans.
      final db2Loan = (await db2.loansDao.allRows()).single;
      expect(db2Loan.id, 'loan-1');
      expect(db2Loan.monthlyEmi, 2500000);
      expect(db2Loan.installmentsRemainingAtStart, 24);
      expect(db2Loan.firstDueDate.toUtc(), DateTime.utc(2026, 12, 10));
      expect(db2Loan.notes, 'BRAC Bank');

      // Verify SavingsGoals.
      final db2Goal = (await db2.savingsDao.allRows()).single;
      expect(db2Goal.id, 'goal-1');
      expect(db2Goal.target, 60000000);
      expect(db2Goal.openingSaved, 12500050);
      expect(db2Goal.targetDate.toUtc(), DateTime.utc(2027, 12, 31));

      // Verify BudgetLines.
      final db2Budget = (await db2.budgetDao.allRows()).single;
      expect(db2Budget.id, 'bud-1');
      expect(db2Budget.category, 'Food & Groceries');
      expect(db2Budget.monthlyBudget, 1800000);

      // Verify Categories.
      final db2Cats = {
        for (final c in await db2.categoriesDao.allRows()) c.id: c,
      };
      expect(db2Cats.length, 2);
      expect(db2Cats['cat-1']!.isSystem, isTrue);
      expect(db2Cats['cat-1']!.colorValue, 0xFFE65100);
      expect(db2Cats['cat-2']!.isSystem, isFalse);
      expect(db2Cats['cat-2']!.sortOrder, 15);

      // Verify RecurringRules.
      final db2Rule = (await db2.recurringDao.allRows()).single;
      expect(db2Rule.id, 'rec-1');
      expect(db2Rule.amount, 120000);
      expect(db2Rule.dayOfMonth, 5);
      expect(db2Rule.autoLog, isTrue);
      expect(db2Rule.nextDueDate.toUtc(), DateTime.utc(2026, 12, 5));

      // Verify Settings (synced applied, device-local NOT copied).
      final db2Settings = await db2.settingsDao.getAll();
      expect(db2Settings, {
        'currency': 'BDT',
        'themeMode': 'dark',
        'numberGrouping': 'southAsian',
        'emiReminderLeadDays': '3',
      });
      expect(db2Settings.containsKey('lastSyncAt'), isFalse);
      expect(db2Settings.containsKey('syncUserId'), isFalse);

      // Re-importing identical bytes is idempotent.
      final secondImport = await service.importWorkbook(db2, bytes);
      expect(secondImport.rowsApplied, 0);
      expect(secondImport.conflicts, 0);
      expect(secondImport.errors, isEmpty);
      expect(await db2.syncDao.pendingCount(), 15);
    },
  );

  test(
    'importing older rows does not overwrite newer local edits (SyncMerger LWW)',
    () async {
      final tOld = DateTime.utc(2026, 11, 10, 9, 0, 0);
      final tMid = DateTime.utc(2026, 11, 15, 9, 0, 0);
      final tNew = DateTime.utc(2026, 11, 20, 9, 0, 0);

      // DB1 (exported backup) has:
      // - tx-keep-local: older (tOld)
      // - tx-update-local: newer (tNew)
      await db1.transactionsDao.upsert(
        id: 'tx-keep-local',
        date: DateTime.utc(2026, 11, 10),
        type: 'expense',
        category: 'Food',
        accountFrom: 'Cash',
        amount: 10000,
        description: 'Old backup description',
        updatedAt: tOld,
      );
      await db1.transactionsDao.upsert(
        id: 'tx-update-local',
        date: DateTime.utc(2026, 11, 15),
        type: 'expense',
        category: 'Transport',
        accountFrom: 'Cash',
        amount: 75000,
        description: 'Newer backup description',
        updatedAt: tNew,
      );

      // DB2 (local device) has:
      // - tx-keep-local: newer (tNew) -> MUST win over backup
      // - tx-update-local: older (tMid) -> MUST be updated by backup
      await db2.transactionsDao.upsert(
        id: 'tx-keep-local',
        date: DateTime.utc(2026, 11, 10),
        type: 'expense',
        category: 'Food',
        accountFrom: 'Cash',
        amount: 99900,
        description: 'Newer local edit',
        updatedAt: tNew,
      );
      await db2.transactionsDao.upsert(
        id: 'tx-update-local',
        date: DateTime.utc(2026, 11, 15),
        type: 'expense',
        category: 'Transport',
        accountFrom: 'Cash',
        amount: 20000,
        description: 'Stale local version',
        updatedAt: tMid,
      );
      await db2.syncDao.clearOutbox();

      final bytes = await service.exportWorkbookBytes(db1);
      final result = await service.importWorkbook(db2, bytes);

      expect(result.errors, isEmpty);
      expect(result.conflicts, 2);
      expect(result.rowsApplied, 1);
      expect(await db2.syncDao.pendingCount(), 1);

      final rows = {
        for (final t in await db2.transactionsDao.allRows()) t.id: t,
      };
      // Newer local edit preserved.
      expect(rows['tx-keep-local']!.amount, 99900);
      expect(rows['tx-keep-local']!.description, 'Newer local edit');
      expect(rows['tx-keep-local']!.updatedAt.toUtc(), tNew);

      // Newer backup row applied.
      expect(rows['tx-update-local']!.amount, 75000);
      expect(rows['tx-update-local']!.description, 'Newer backup description');
      expect(rows['tx-update-local']!.updatedAt.toUtc(), tNew);
    },
  );

  test(
    'tombstone rows (deleted: true) stay deleted after import and resist older resurrection',
    () async {
      final t1 = DateTime.utc(2026, 11, 10, 10, 0, 0);
      final t2 = DateTime.utc(2026, 11, 12, 10, 0, 0);

      // Create active + tombstone rows in DB1.
      await db1.into(db1.accounts).insert(
            AccountsCompanion.insert(
              id: 'acc-tombstone',
              updatedAt: t2,
              deleted: const Value(true),
              name: 'Closed Bank',
              type: 'bank',
              openingBalance: 0,
            ),
          );
      await db1.into(db1.transactions).insert(
            TransactionsCompanion.insert(
              id: 'tx-tombstone',
              updatedAt: t2,
              deleted: const Value(true),
              date: t1,
              type: 'expense',
              category: 'Other',
              accountFrom: 'Closed Bank',
              amount: 5000,
            ),
          );

      // DB2 already has an older active version of acc-tombstone.
      await db2.accountsDao.upsert(
        id: 'acc-tombstone',
        name: 'Closed Bank',
        type: 'bank',
        openingBalance: 10000,
        updatedAt: t1,
      );

      final tombstoneBytes = await service.exportWorkbookBytes(db1);
      final result = await service.importWorkbook(db2, tombstoneBytes);
      expect(result.errors, isEmpty);
      expect(result.rowsApplied, 2);

      // Both rows exist in DB2 as tombstones and are excluded from active queries.
      final allAccounts = await db2.accountsDao.allRows();
      expect(allAccounts.single.id, 'acc-tombstone');
      expect(allAccounts.single.deleted, isTrue);
      expect(await db2.accountsDao.activeAccounts(), isEmpty);

      final allTxns = await db2.transactionsDao.allRows();
      expect(allTxns.single.id, 'tx-tombstone');
      expect(allTxns.single.deleted, isTrue);
      expect(await db2.transactionsDao.watchAllActive(), isEmpty);

      // Now try importing an older active backup of acc-tombstone -> must NOT resurrect.
      final dbOld = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(dbOld.close);
      await dbOld.accountsDao.upsert(
        id: 'acc-tombstone',
        name: 'Closed Bank',
        type: 'bank',
        openingBalance: 10000,
        updatedAt: t1,
      );
      final staleBytes = await service.exportWorkbookBytes(dbOld);
      final staleResult = await service.importWorkbook(db2, staleBytes);
      expect(staleResult.rowsApplied, 0);
      expect(staleResult.conflicts, 1);
      expect((await db2.accountsDao.allRows()).single.deleted, isTrue);
    },
  );

  test(
    'malformed dates and non-integer amounts are reported in errors without throwing or corrupting valid rows',
    () async {
      final excel = Excel.createExcel();
      final txSheet = excel['Transactions'];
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
      ]);
      // Row 2: valid row.
      txSheet.appendRow(<CellValue?>[
        TextCellValue('tx-valid-1'),
        TextCellValue('2026-11-20T10:00:00Z'),
        TextCellValue('expense'),
        TextCellValue('Food'),
        TextCellValue('Lunch'),
        TextCellValue('Cash'),
        const IntCellValue(35000),
        null,
        null,
        null,
        TextCellValue('2026-11-20T10:05:00Z'),
        const BoolCellValue(false),
      ]);
      // Row 3: malformed date.
      txSheet.appendRow(<CellValue?>[
        TextCellValue('tx-bad-date'),
        TextCellValue('not-a-valid-date'),
        TextCellValue('expense'),
        TextCellValue('Food'),
        TextCellValue('Bad date'),
        TextCellValue('Cash'),
        const IntCellValue(10000),
        null,
        null,
        null,
        TextCellValue('2026-11-20T10:05:00Z'),
        const BoolCellValue(false),
      ]);
      // Row 4: non-integer floating-point amount.
      txSheet.appendRow(<CellValue?>[
        TextCellValue('tx-bad-float'),
        TextCellValue('2026-11-20T10:00:00Z'),
        TextCellValue('expense'),
        TextCellValue('Food'),
        TextCellValue('Float paisa'),
        TextCellValue('Cash'),
        const DoubleCellValue(125.75),
        null,
        null,
        null,
        TextCellValue('2026-11-20T10:05:00Z'),
        const BoolCellValue(false),
      ]);
      // Row 5: non-numeric amount text.
      txSheet.appendRow(<CellValue?>[
        TextCellValue('tx-bad-text-amt'),
        TextCellValue('2026-11-20T10:00:00Z'),
        TextCellValue('expense'),
        TextCellValue('Food'),
        TextCellValue('NaN'),
        TextCellValue('Cash'),
        TextCellValue('five hundred'),
        null,
        null,
        null,
        TextCellValue('2026-11-20T10:05:00Z'),
        const BoolCellValue(false),
      ]);
      // Row 6: valid row after bad rows.
      txSheet.appendRow(<CellValue?>[
        TextCellValue('tx-valid-2'),
        TextCellValue('2026-11-21T08:30:00Z'),
        TextCellValue('income'),
        TextCellValue('Salary'),
        TextCellValue('Bonus'),
        TextCellValue('Bank'),
        const IntCellValue(500000),
        null,
        null,
        null,
        TextCellValue('2026-11-21T08:35:00Z'),
        const BoolCellValue(false),
      ]);

      // Settings sheet with one synced key and one disallowed device-local key.
      final setSheet = excel['Settings'];
      setSheet.appendRow(<CellValue?>[
        TextCellValue('key'),
        TextCellValue('value'),
      ]);
      setSheet.appendRow(<CellValue?>[
        TextCellValue('themeMode'),
        TextCellValue('light'),
      ]);
      setSheet.appendRow(<CellValue?>[
        TextCellValue('syncUserId'),
        TextCellValue('should-be-ignored'),
      ]);

      excel.setDefaultSheet('Transactions');
      if (excel.tables.containsKey('Sheet1')) {
        excel.delete('Sheet1');
      }

      final bytes = Uint8List.fromList(excel.encode()!);

      // Pre-seed DB2 with a valid local row to verify it stays uncorrupted.
      await db2.accountsDao.upsert(
        id: 'acc-existing',
        name: 'Existing Cash',
        type: 'cash',
        openingBalance: 50000,
        updatedAt: DateTime.utc(2026, 11, 1),
      );

      final preview = service.parseWorkbook(bytes);
      expect(preview.hasErrors, isTrue);
      expect(preview.errors.length, 3);
      expect(preview.errors[0], contains('Transactions row 3'));
      expect(preview.errors[1], contains('Transactions row 4'));
      expect(preview.errors[2], contains('Transactions row 5'));
      expect(preview.transactionsCount, 2);
      expect(preview.settingsCount, 1);
      expect(preview.accountsCount, 0);
      expect(preview.totalRows, 3);

      final result = await service.importWorkbook(db2, bytes);
      expect(result.errors, equals(preview.errors));
      expect(result.rowsApplied, 0);

      // Default import fails closed and leaves the database untouched.
      expect(await db2.transactionsDao.allRows(), isEmpty);
      final untouchedAcc = (await db2.accountsDao.allRows()).single;
      expect(untouchedAcc.id, 'acc-existing');
      expect(untouchedAcc.openingBalance, 50000);
      expect(await db2.settingsDao.getAll(), isEmpty);

      // Explicit opt-in still imports the valid rows while reporting errors.
      final partial = await service.importWorkbook(
        db2,
        bytes,
        allowPartialOnErrors: true,
      );
      expect(partial.errors, equals(preview.errors));
      expect(partial.rowsApplied, 3);

      final importedTxns = {
        for (final t in await db2.transactionsDao.allRows()) t.id: t,
      };
      expect(importedTxns.keys.toSet(), equals({'tx-valid-1', 'tx-valid-2'}));
      expect(importedTxns['tx-valid-1']!.amount, 35000);
      expect(importedTxns['tx-valid-2']!.amount, 500000);

      // Existing unrelated rows remain intact.
      final existingAcc = (await db2.accountsDao.allRows()).single;
      expect(existingAcc.id, 'acc-existing');
      expect(existingAcc.openingBalance, 50000);

      // Only synced setting applied.
      final settings = await db2.settingsDao.getAll();
      expect(settings, {'themeMode': 'light'});
    },
  );

  test(
    'unsupported future formatVersion is rejected without mutating the DB',
    () async {
      final excel = Excel.createExcel();
      final txSheet = excel['Transactions'];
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
      ]);
      txSheet.appendRow(<CellValue?>[
        TextCellValue('tx-future'),
        TextCellValue('2026-11-20T10:00:00Z'),
        TextCellValue('expense'),
        TextCellValue('Food'),
        TextCellValue('Lunch'),
        TextCellValue('Cash'),
        const IntCellValue(35000),
        null,
        null,
        null,
        TextCellValue('2026-11-20T10:05:00Z'),
        const BoolCellValue(false),
      ]);

      final metaSheet = excel['Metadata'];
      metaSheet.appendRow(<CellValue?>[
        TextCellValue('key'),
        TextCellValue('value'),
      ]);
      metaSheet.appendRow(<CellValue?>[
        TextCellValue('formatVersion'),
        TextCellValue('999'),
      ]);

      excel.setDefaultSheet('Transactions');
      if (excel.tables.containsKey('Sheet1')) {
        excel.delete('Sheet1');
      }
      final bytes = Uint8List.fromList(excel.encode()!);

      await db2.accountsDao.upsert(
        id: 'acc-existing',
        name: 'Existing Cash',
        type: 'cash',
        openingBalance: 50000,
        updatedAt: DateTime.utc(2026, 11, 1),
      );

      final preview = service.parseWorkbook(bytes);
      expect(preview.hasErrors, isTrue);
      expect(preview.errors.single, contains('format version'));

      final result = await service.importWorkbook(db2, bytes);
      expect(result.rowsApplied, 0);
      expect(result.errors, isNotEmpty);
      expect(await db2.transactionsDao.allRows(), isEmpty);
      final acc = (await db2.accountsDao.allRows()).single;
      expect(acc.id, 'acc-existing');
      expect(acc.openingBalance, 50000);
    },
  );

  test('legacy workbook without a Metadata sheet still imports cleanly', () async {
    final excel = Excel.createExcel();
    final txSheet = excel['Transactions'];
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
    ]);
    txSheet.appendRow(<CellValue?>[
      TextCellValue('tx-legacy'),
      TextCellValue('2026-11-20T10:00:00Z'),
      TextCellValue('expense'),
      TextCellValue('Food'),
      TextCellValue('Lunch'),
      TextCellValue('Cash'),
      const IntCellValue(35000),
      null,
      null,
      null,
      TextCellValue('2026-11-20T10:05:00Z'),
      const BoolCellValue(false),
    ]);

    excel.setDefaultSheet('Transactions');
    if (excel.tables.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }
    final bytes = Uint8List.fromList(excel.encode()!);

    expect(service.parseWorkbook(bytes).hasErrors, isFalse);

    final result = await service.importWorkbook(db2, bytes);
    expect(result.errors, isEmpty);
    expect(result.rowsApplied, 1);
    final importedTxns = await db2.transactionsDao.allRows();
    expect(importedTxns.single.id, 'tx-legacy');
    expect(importedTxns.single.amount, 35000);
  });

  test(
    'corrupt non-xlsx bytes return error without throwing',
    () async {
      final corrupt = Uint8List.fromList(<int>[1, 2, 3, 4, 5]);
      final preview = service.parseWorkbook(corrupt);
      expect(preview.hasErrors, isTrue);
      expect(preview.totalRows, 0);

      final result = await service.importWorkbook(db2, corrupt);
      expect(result.errors, isNotEmpty);
      expect(result.rowsApplied, 0);
    },
  );

  test(
    'round-trip export/import preserves IOU partial payments with exact paisa values and dates',
    () async {
      final t1 = DateTime.utc(2026, 12, 1, 10, 0, 0);
      final t2 = DateTime.utc(2026, 12, 5, 11, 0, 0);
      final t3 = DateTime.utc(2026, 12, 10, 12, 0, 0);

      await db1.iousDao.upsert(
        id: 'iou-partial-1',
        direction: 'pabo',
        personName: 'Rahim',
        amount: 1000000, // ৳10,000
        givenDate: t1,
        notes: 'Loan',
        updatedAt: t1,
      );
      await db1.iousDao.addPayment(
        id: 'pay-partial-1',
        iouId: 'iou-partial-1',
        amount: 200000, // ৳2,000
        paidDate: t2,
        notes: '1st bKash',
        updatedAt: t2,
      );
      await db1.iousDao.addPayment(
        id: 'pay-partial-2',
        iouId: 'iou-partial-1',
        amount: 350050, // ৳3,500.50
        paidDate: t3,
        notes: '2nd cash',
        updatedAt: t3,
      );

      final bytes = await service.exportWorkbookBytes(db1);
      final preview = service.parseWorkbook(bytes);
      expect(preview.hasErrors, isFalse);
      expect(preview.iousCount, 1);
      expect(preview.iouPaymentsCount, 2);

      final importResult = await service.importWorkbook(db2, bytes);
      expect(importResult.errors, isEmpty);

      final importedPayments =
          await db2.iousDao.paymentsForIou('iou-partial-1');
      expect(importedPayments, hasLength(2));
      expect(importedPayments[0].id, 'pay-partial-2');
      expect(importedPayments[0].amount, 350050);
      expect(importedPayments[0].paidDate.toUtc(), t3);
      expect(importedPayments[0].notes, '2nd cash');
      expect(importedPayments[1].id, 'pay-partial-1');
      expect(importedPayments[1].amount, 200000);
      expect(importedPayments[1].paidDate.toUtc(), t2);
      expect(importedPayments[1].notes, '1st bKash');
    },
  );
}
