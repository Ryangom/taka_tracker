import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

import 'daos/accounts_dao.dart';
import 'daos/budget_dao.dart';
import 'daos/loans_dao.dart';
import 'daos/savings_dao.dart';
import 'daos/settings_dao.dart';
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
    SettingsDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_open());

  /// Test-only constructor.
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          await customStatement('PRAGMA foreign_keys = OFF');
          for (final table in allTables) {
            await m.deleteTable(table.actualTableName);
          }
          await m.createAll();
          await customStatement('PRAGMA foreign_keys = ON');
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
