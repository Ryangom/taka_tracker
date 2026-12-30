import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

import 'daos/accounts_dao.dart';
import 'daos/budget_dao.dart';
import 'daos/categories_dao.dart';
import 'daos/ious_dao.dart';
import 'daos/loans_dao.dart';
import 'daos/recurring_dao.dart';
import 'daos/savings_dao.dart';
import 'daos/settings_dao.dart';
import 'daos/sms_dao.dart';
import 'daos/sync_dao.dart';
import 'daos/transactions_dao.dart';
import 'daos/todos_dao.dart';
import 'tables.dart';

part 'database.g.dart';

/// Single source of truth at runtime. Supabase Postgres + Excel backups are sync/backup only.
@DriftDatabase(
  tables: [
    Transactions,
    Accounts,
    Loans,
    SavingsGoals,
    BudgetLines,
    Categories,
    RecurringRules,
    Ious,
    IouPayments,
    Settings,
    SyncOutbox,
    SyncLogs,
    TodoTasks,
    SmsMessages,
  ],
  daos: [
    TransactionsDao,
    AccountsDao,
    LoansDao,
    SavingsDao,
    BudgetDao,
    CategoriesDao,
    RecurringDao,
    IousDao,
    SettingsDao,
    SyncDao,
    TodosDao,
    SmsDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_open());

  /// Test-only constructor.
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          // Safe incremental v1 → v2: add credit card fields, categories & recurring rules.
          if (from < 2) {
            await m.addColumn(accounts, accounts.creditLimit);
            await m.addColumn(accounts, accounts.billingDay);
            await m.addColumn(accounts, accounts.dueDay);
            await m.createTable(categories);
            await m.createTable(recurringRules);
          }
          // Safe incremental v2 → v3: account archive/net-worth flags, UUID
          // account refs, settings updatedAt, and Pabo/Dibo (IOUs) ledger.
          if (from < 3) {
            await m.addColumn(accounts, accounts.isArchived);
            await m.addColumn(accounts, accounts.includeInNetWorth);
            await m.addColumn(transactions, transactions.accountFromId);
            await m.addColumn(transactions, transactions.accountToId);
            await m.addColumn(recurringRules, recurringRules.accountFromId);
            await m.addColumn(settings, settings.updatedAt);
            await m.createTable(ious);

            // Backfill UUID account references from existing display names.
            await customStatement(
              'UPDATE transactions SET account_from_id = '
              '(SELECT a.id FROM accounts a WHERE a.name = transactions.account_from '
              'ORDER BY a.deleted ASC, a.updated_at DESC LIMIT 1) '
              'WHERE account_from_id IS NULL',
            );
            await customStatement(
              'UPDATE transactions SET account_to_id = '
              '(SELECT a.id FROM accounts a WHERE a.name = transactions.account_to '
              'ORDER BY a.deleted ASC, a.updated_at DESC LIMIT 1) '
              'WHERE account_to IS NOT NULL AND account_to_id IS NULL',
            );
            await customStatement(
              'UPDATE recurring_rules SET account_from_id = '
              '(SELECT a.id FROM accounts a WHERE a.name = recurring_rules.account_from '
              'ORDER BY a.deleted ASC, a.updated_at DESC LIMIT 1) '
              'WHERE account_from_id IS NULL',
            );
          }
          // Safe incremental v3 → v4: personal To-Do list.
          if (from < 4) {
            await m.createTable(todoTasks);
          }
          // Safe incremental v4 → v5: local SMS ingestion inbox.
          if (from < 5) {
            await m.createTable(smsMessages);
          }
          // Safe incremental v5 → v6: partial payments for Pabo / Dibo IOUs.
          if (from < 6) {
            await m.createTable(iouPayments);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Clears all user-scoped local rows (used on sign-out so switching accounts
  /// never leaks data between users on the same device).
  Future<void> clearAllUserData() async {
    await transaction(() async {
      await delete(transactions).go();
      await delete(accounts).go();
      await delete(loans).go();
      await delete(savingsGoals).go();
      await delete(budgetLines).go();
      await delete(categories).go();
      await delete(recurringRules).go();
      await delete(ious).go();
      await delete(iouPayments).go();
      await delete(todoTasks).go();
      await delete(smsMessages).go();
      await delete(settings).go();
      await delete(syncOutbox).go();
      await delete(syncLogs).go();
    });
  }

  /// Inserts a sync log entry for the Sync log view.
  Future<void> recordSyncLog({
    required String result,
    required int rowsPushed,
    required int rowsPulled,
    required int conflicts,
    String? message,
  }) async {
    await into(syncLogs).insert(
      SyncLogsCompanion.insert(
        at: DateTime.now().toUtc(),
        result: result,
        rowsPushed: Value(rowsPushed),
        rowsPulled: Value(rowsPulled),
        conflicts: Value(conflicts),
        message: Value(message),
      ),
    );
  }
}

LazyDatabase _open() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'taka_tracker.sqlite'));

    // Workaround for some older Androids: extract bundled sqlite lib.
    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
    }

    return NativeDatabase.createInBackground(
      file,
      setup: (db) => db.execute('PRAGMA foreign_keys = ON'),
    );
  });
}
