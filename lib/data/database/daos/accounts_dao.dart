import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import '../tables.dart';

part 'accounts_dao.g.dart';

@DriftAccessor(tables: [Accounts])
class AccountsDao extends DatabaseAccessor<AppDatabase>
    with _$AccountsDaoMixin {
  AccountsDao(super.db);

  Future<String> upsert({
    required String name,
    required String type,
    required int openingBalance,
    String? notes,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    await into(accounts).insertOnConflictUpdate(
      AccountsCompanion.insert(
        id: rowId,
        updatedAt: now,
        name: name,
        type: type,
        openingBalance: openingBalance,
        notes: Value(notes),
      ),
    );
    return rowId;
  }

  Future<void> softDelete(String id) async {
    await (update(accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
  }

  Future<List<Account>> activeAccounts() {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.name)]))
        .get();
  }

  Stream<List<Account>> watchActive() {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false))
          ..orderBy([(a) => OrderingTerm.asc(a.name)]))
        .watch();
  }

  Future<List<Account>> allRows() => select(accounts).get();

  Future<Account?> byName(String name) {
    return (select(accounts)
          ..where((a) => a.deleted.equals(false) & a.name.equals(name)))
        .getSingleOrNull();
  }
}
