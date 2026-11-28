import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

import 'daos/accounts_dao.dart';
import 'daos/budget_dao.dart';
import 'daos/categories_dao.dart';
import 'daos/loans_dao.dart';
import 'daos/recurring_dao.dart';
import 'daos/savings_dao.dart';
import 'daos/settings_dao.dart';
import 'daos/sync_dao.dart';
import 'daos/transactions_dao.dart';
import 'tables.dart';

part 'database.g.dart';

/// Single source of truth at runtime. OneDrive file is sync + backup only.
@DriftDatabase(
  tables: [
    Transactions,
    Accounts,
    Loans,
    SavingsGoals,
    BudgetLines,
    Categories,
    RecurringRules,
    Settings,
    SyncOutbox,
    SyncLogs,
  ],
  daos: [
    TransactionsDao,
    AccountsDao,
    LoansDao,
    SavingsDao,
    BudgetDao,
    CategoriesDao,
    RecurringDao,
    SettingsDao,
    SyncDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_open());

  /// Test-only constructor.
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          // Safe incremental v1 → v2: add new columns and tables without
          // dropping any existing user data.
          if (from == 1 && to >= 2) {
            await m.addColumn(accounts, accounts.creditLimit);
            await m.addColumn(accounts, accounts.billingDay);
            await m.addColumn(accounts, accounts.dueDay);
            await m.createTable(categories);
            await m.createTable(recurringRules);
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
