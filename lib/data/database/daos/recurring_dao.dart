import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/calculators/recurring_calculator.dart';
import '../../../domain/entities/entities.dart';
import '../database.dart';
import '../tables.dart';

part 'recurring_dao.g.dart';

/// CRUD for recurring bills & salary rules, plus post/skip date advancement.
@DriftAccessor(tables: [RecurringRules])
class RecurringDao extends DatabaseAccessor<AppDatabase>
    with _$RecurringDaoMixin {
  RecurringDao(super.db);

  static const RecurringCalculator _calc = RecurringCalculator();

  Future<String> upsert({
    required String title,
    required String type,
    required String category,
    required String accountFrom,
    required int amount,
    required String frequency,
    required DateTime nextDueDate,
    int? dayOfMonth,
    bool autoLog = false,
    String? notes,
    String? id,
    DateTime? updatedAt,
  }) async {
    final rowId = id ?? const Uuid().v4();
    final now = updatedAt ?? DateTime.now().toUtc();
    await into(recurringRules).insertOnConflictUpdate(
      RecurringRulesCompanion.insert(
        id: rowId,
        updatedAt: now,
        title: title,
        type: type,
        category: category,
        accountFrom: accountFrom,
        amount: amount,
        frequency: frequency,
        nextDueDate: nextDueDate,
        dayOfMonth: Value(dayOfMonth),
        autoLog: Value(autoLog),
        notes: Value(notes),
      ),
    );
    await db.syncDao.enqueue(entity: 'recurringRule', entityId: rowId);
    return rowId;
  }

  Future<void> softDelete(String id) async {
    await (update(recurringRules)..where((r) => r.id.equals(id))).write(
      RecurringRulesCompanion(
        updatedAt: Value(DateTime.now().toUtc()),
        deleted: const Value(true),
      ),
    );
    await db.syncDao.enqueue(entity: 'recurringRule', entityId: id);
  }

  Future<List<RecurringRule>> activeRules() {
    return (select(recurringRules)
          ..where((r) => r.deleted.equals(false))
          ..orderBy([(r) => OrderingTerm.asc(r.nextDueDate)]))
        .get();
  }

  Stream<List<RecurringRule>> watchActive() {
    return (select(recurringRules)
          ..where((r) => r.deleted.equals(false))
          ..orderBy([(r) => OrderingTerm.asc(r.nextDueDate)]))
        .watch();
  }

  Future<List<RecurringRule>> allRows() => select(recurringRules).get();

  Future<RecurringRule?> byId(String id) {
    return (select(recurringRules)..where((r) => r.id.equals(id)))
        .getSingleOrNull();
  }

  /// Whether any active recurring rule still references [accountName] as its
  /// funding account.
  Future<bool> anyActiveForAccount(String accountName) async {
    final rules = await activeRules();
    return rules.any((r) => r.accountFrom == accountName);
  }

  /// Advances a rule's `nextDueDate` past [from] (defaults to now) and bumps
  /// `updatedAt`. Returns the new next due date.
  Future<DateTime> markPosted(String id, {DateTime? from}) async {
    final rule = await byId(id);
    if (rule == null) {
      throw StateError('Recurring rule $id not found');
    }
    final view = _toView(rule);
    final next = _calc.nextOccurrence(view, from ?? DateTime.now().toUtc());
    await (update(recurringRules)..where((r) => r.id.equals(id))).write(
      RecurringRulesCompanion(
        nextDueDate: Value(next),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    await db.syncDao.enqueue(entity: 'recurringRule', entityId: id);
    return next;
  }

  RecurringRuleView _toView(RecurringRule r) => RecurringRuleView(
        id: r.id,
        title: r.title,
        type: TransactionType.fromName(r.type),
        category: r.category,
        accountFrom: r.accountFrom,
        amount: r.amount,
        frequency: RecurringFrequency.fromName(r.frequency),
        dayOfMonth: r.dayOfMonth,
        nextDueDate: r.nextDueDate,
        autoLog: r.autoLog,
        notes: r.notes,
      );
}