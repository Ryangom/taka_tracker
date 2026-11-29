import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/export/csv_import_service.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

void main() {
  const service = CsvImportService();

  group('parseCsv (RFC-4180)', () {
    test('handles CRLF, LF, UTF-8 BOM, quoted commas, escaped quotes, and multiline cells', () {
      const csv = '\uFEFFDate,Description,Amount\r\n'
          '2026-11-01,"Shwapno, Gulshan-2",1250.50\r\n'
          '2026-11-02,"Coffee at ""North End""\nBanani",450\n'
          '\r\n'
          '2026-11-03,Plain row,100.00\n';

      final rows = service.parseCsv(csv);
      expect(rows.length, 4);
      expect(rows[0], <String>['Date', 'Description', 'Amount']);
      expect(rows[1], <String>['2026-11-01', 'Shwapno, Gulshan-2', '1250.50']);
      expect(
        rows[2],
        <String>['2026-11-02', 'Coffee at "North End"\nBanani', '450'],
      );
      expect(rows[3], <String>['2026-11-03', 'Plain row', '100.00']);
    });

    test('returns empty list for empty or whitespace-only input', () {
      expect(service.parseCsv(''), isEmpty);
      expect(service.parseCsv('   \r\n  \n'), isEmpty);
    });
  });

  group('inspect (header & mapping auto-detection)', () {
    test('detects Bangladesh bank Debit/Credit statement headers and caps sampleRows at 5', () {
      const csv = 'Txn Date,Particulars,Withdraw,Deposit,Balance\n'
          '01/11/2026,ATM Cash,5000,,45000\n'
          '02/11/2026,Salary Credit,,85000,130000\n'
          '03/11/2026,DESCO Bill,3200,,126800\n'
          '04/11/2026,Uber Ride,420,,126380\n'
          '05/11/2026,Grocery,1850,,124530\n'
          '06/11/2026,Internet,1200,,123330\n';

      final preview = service.inspect(csv);
      expect(preview.headers, <String>[
        'Txn Date',
        'Particulars',
        'Withdraw',
        'Deposit',
        'Balance',
      ]);
      expect(preview.totalDataRows, 6);
      expect(preview.sampleRows.length, 5);
      expect(preview.suggestedMapping.hasHeader, isTrue);
      expect(preview.suggestedMapping.dateCol, 0);
      expect(preview.suggestedMapping.descriptionCol, 1);
      expect(preview.suggestedMapping.debitCol, 2);
      expect(preview.suggestedMapping.creditCol, 3);
      expect(preview.suggestedMapping.usesDebitCredit, isTrue);
    });

    test('detects bKash / Nagad single-amount statement with Type and Category', () {
      const csv = 'Date,Type,Merchant,Amount,Category\n'
          '15-11-2026,Payment,Chaldal,৳1,450.25,Food & Groceries\n'
          '16-11-2026,Cash In,Agent Dhanmondi,BDT 5000,Transfer\n';

      final preview = service.inspect(csv);
      expect(preview.suggestedMapping.dateCol, 0);
      expect(preview.suggestedMapping.typeCol, 1);
      expect(preview.suggestedMapping.descriptionCol, 2);
      expect(preview.suggestedMapping.amountCol, 3);
      expect(preview.suggestedMapping.categoryCol, 4);
      expect(preview.suggestedMapping.debitCol, isNull);
      expect(preview.suggestedMapping.creditCol, isNull);
    });
  });

  group('buildRows (dates, currencies, debit/credit, signed amounts, errors)', () {
    test('parses all supported date formats accurately', () {
      const csv = 'Date,Description,Amount\n'
          '2026-11-05,ISO date,-100\n'
          '06/11/2026,BD slash date,-200\n'
          '07-11-2026,BD dash date,-300\n'
          '8 Nov 2026,Short month date,-400\n'
          '11/25/2026,Unambiguous US date,500\n';

      final preview = service.inspect(csv);
      final res = service.buildRows(csv, preview.suggestedMapping);

      expect(res.errors, isEmpty);
      expect(res.rows.length, 5);
      expect(res.rows[0].date, DateTime.utc(2026, 11, 5));
      expect(res.rows[1].date, DateTime.utc(2026, 11, 6));
      expect(res.rows[2].date, DateTime.utc(2026, 11, 7));
      expect(res.rows[3].date, DateTime.utc(2026, 11, 8));
      expect(res.rows[4].date, DateTime.utc(2026, 11, 25));
      expect(res.rows[4].type, TransactionType.income);
    });

    test('parses Debit/Credit bank CSV with currency symbols and exact paisa', () {
      const csv = 'Date,Narration,Debit,Credit,Balance\r\n'
          '01/11/2026,"Shwapno, Banani","৳ 1,250.75",-,"48,749.25"\r\n'
          '02/11/2026,Monthly Salary,,"BDT 1,25,000.50","1,73,749.75"\r\n'
          '03/11/2026,WASA Bill,"Tk 890.05",,"1,72,859.70"\r\n';

      final preview = service.inspect(csv);
      final res = service.buildRows(
        csv,
        preview.suggestedMapping,
        defaultExpenseCategory: 'Uncategorized',
        defaultIncomeCategory: 'Salary & Other',
      );

      expect(res.errors, isEmpty);
      expect(res.rows.length, 3);

      expect(res.rows[0].type, TransactionType.expense);
      expect(res.rows[0].amountPaisa, 125075);
      expect(res.rows[0].description, 'Shwapno, Banani');
      expect(res.rows[0].category, 'Uncategorized');

      expect(res.rows[1].type, TransactionType.income);
      expect(res.rows[1].amountPaisa, 12500050);
      expect(res.rows[1].description, 'Monthly Salary');
      expect(res.rows[1].category, 'Salary & Other');

      expect(res.rows[2].type, TransactionType.expense);
      expect(res.rows[2].amountPaisa, 89005);
    });

    test('parses signed single-amount CSV and explicit bKash/Nagad type column', () {
      const csv = 'Date,Type,Description,Amount,Category\n'
          '2026-11-10,Cash Out,ATM Booth,"৳ 2,000.00",Cash\n'
          '2026-11-11,Cash In,Client Payment,Tk 15500.5,Freelance\n'
          '2026-11-12,,Negative Signed,-450.25,\n'
          '2026-11-13,,Accounting Negative,"(1,200.00)",Bills\n'
          '2026-11-14,,Positive Signed,+3000,\n';

      final preview = service.inspect(csv);
      final res = service.buildRows(csv, preview.suggestedMapping);

      expect(res.errors, isEmpty);
      expect(res.rows.length, 5);

      expect(res.rows[0].type, TransactionType.expense);
      expect(res.rows[0].amountPaisa, 200000);
      expect(res.rows[0].category, 'Cash');

      expect(res.rows[1].type, TransactionType.income);
      expect(res.rows[1].amountPaisa, 1550050);
      expect(res.rows[1].category, 'Freelance');

      expect(res.rows[2].type, TransactionType.expense);
      expect(res.rows[2].amountPaisa, 45025);
      expect(res.rows[2].category, 'Other');

      expect(res.rows[3].type, TransactionType.expense);
      expect(res.rows[3].amountPaisa, 120000);
      expect(res.rows[3].category, 'Bills');

      expect(res.rows[4].type, TransactionType.income);
      expect(res.rows[4].amountPaisa, 300000);
      expect(res.rows[4].category, 'Other Income');
    });

    test('collects row-level errors for malformed rows without discarding valid rows', () {
      const csv = 'Date,Description,Debit,Credit\n'
          '10/11/2026,Valid expense,500,\n'
          'not-a-date,Bad date,100,\n'
          '31/02/2026,Impossible calendar date,100,\n'
          '11/11/2026,Non-numeric debit,abc,\n'
          '12/11/2026,Both debit and credit,100,200\n'
          '13/11/2026,Zero amounts,0,0\n'
          '14/11/2026,Valid income,,750.50\n';

      final preview = service.inspect(csv);
      final res = service.buildRows(csv, preview.suggestedMapping);

      expect(res.rows.length, 2);
      expect(res.rows[0].description, 'Valid expense');
      expect(res.rows[0].amountPaisa, 50000);
      expect(res.rows[1].description, 'Valid income');
      expect(res.rows[1].amountPaisa, 75050);

      expect(res.errors.length, 5);
      expect(res.errors[0], contains('Row 3'));
      expect(res.errors[1], contains('Row 4'));
      expect(res.errors[2], contains('Row 5'));
      expect(res.errors[3], contains('Row 6'));
      expect(res.errors[4], contains('Row 7'));
    });
  });

  group('importRows (database persistence)', () {
    late AppDatabase db;

    setUpAll(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('inserts parsed rows into AppDatabase with resolved accountFromId and queues outbox', () async {
      await db.accountsDao.upsert(
        id: 'acc-brac',
        name: 'BRAC Bank',
        type: 'bank',
        openingBalance: 1000000,
      );
      await db.syncDao.clearOutbox();

      const csv = 'Txn Date,Particulars,Debit,Credit\n'
          '01/11/2026,Chaldal Grocery,1450.50,\n'
          '02/11/2026,Salary,,95000\n';

      final preview = service.inspect(csv);
      final built = service.buildRows(csv, preview.suggestedMapping);
      expect(built.errors, isEmpty);

      final importedCount = await service.importRows(
        db,
        built.rows,
        accountName: 'BRAC Bank',
      );

      expect(importedCount, 2);
      expect(await db.syncDao.pendingCount(), 2);

      final txns = await db.transactionsDao.watchAllActive();
      expect(txns.length, 2);

      // watchAllActive orders descending by date.
      final salary = txns[0];
      expect(salary.date.toUtc(), DateTime.utc(2026, 11, 2));
      expect(salary.type, 'income');
      expect(salary.amount, 9500000);
      expect(salary.description, 'Salary');
      expect(salary.accountFrom, 'BRAC Bank');
      expect(salary.accountFromId, 'acc-brac');
      expect(salary.category, 'Other Income');

      final grocery = txns[1];
      expect(grocery.date.toUtc(), DateTime.utc(2026, 11, 1));
      expect(grocery.type, 'expense');
      expect(grocery.amount, 145050);
      expect(grocery.description, 'Chaldal Grocery');
      expect(grocery.accountFrom, 'BRAC Bank');
      expect(grocery.accountFromId, 'acc-brac');
      expect(grocery.category, 'Other');
    });

    test('returns 0 and makes no writes when rows list is empty', () async {
      final count = await service.importRows(
        db,
        const <CsvParsedRow>[],
        accountName: 'Cash',
      );
      expect(count, 0);
      expect(await db.transactionsDao.allRows(), isEmpty);
    });
  });
}
