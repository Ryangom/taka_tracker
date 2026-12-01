import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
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
    String? accountFromId,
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
    final resolvedAccountId =
        accountFromId ?? (await db.accountsDao.byName(accountFrom))?.id;
    await into(recurringRules).insertOnConflictUpdate(
      RecurringRulesCompanion.insert(
        id: rowId,
        updatedAt: now,
        deleted: const Value(false),
        title: title,
        type: type,
        category: category,
        accountFrom: accountFrom,
        accountFromId: Value(resolvedAccountId),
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

  /// Guards against overlapping catch-up runs on the same DAO instance.
  Future<int>? _autoLogInFlight;

  /// Automatically logs transactions for all active rules with `autoLog == true`
  /// whose `nextDueDate` is on or before [now]. Caps catch-up at 12 cycles per
  /// rule to guard against runaway loops. Returns total transactions posted.
  ///
  /// Each occurrence gets a deterministic id derived from the rule id and the
  /// UTC due day, so crashes, retries and multi-device sync can never create
  /// duplicates. Existing rows (including soft-deleted tombstones) are left
  /// untouched, and each rule's catch-up loop plus `nextDueDate` advance is
  /// committed atomically inside a single transaction.
  Future<int> processAutoLogDueRules({DateTime? now}) {
    final inFlight = _autoLogInFlight;
    if (inFlight != null) return inFlight;
    final future = _runAutoLogDueRules(now: now);
    _autoLogInFlight = future;
    return future.whenComplete(() {
      if (identical(_autoLogInFlight, future)) {
        _autoLogInFlight = null;
      }
    });
  }

  Future<int> _runAutoLogDueRules({DateTime? now}) async {
    final effectiveNow = (now ?? DateTime.now()).toUtc();
    final todayDay = _dayStart(effectiveNow);
    final rules = await activeRules();
    var postedCount = 0;

    for (final rule in rules) {
      if (!rule.autoLog) continue;
      final rulePosted = await transaction<int>(() async {
        var currentDue = rule.nextDueDate.toUtc();
        var currentDueDay = _dayStart(currentDue);
        var guard = 0;
        var posted = 0;
        while (!currentDueDay.isAfter(todayDay) && guard < 12) {
          guard++;
          final txnId = _autoLogTxnId(rule.id, currentDue);
          final existing = await (db.select(db.transactions)
                ..where((t) => t.id.equals(txnId)))
              .getSingleOrNull();
          if (existing == null) {
            await db.transactionsDao.upsert(
              id: txnId,
              date: currentDue,
              type: rule.type,
              category: rule.category,
              accountFrom: rule.accountFrom,
              accountFromId: rule.accountFromId,
              amount: rule.amount,
              description: rule.title,
              notes: rule.notes,
            );
            posted++;
          }
          final view = _toView(rule).copyWithNextDue(currentDue);
          currentDue = _calc.nextOccurrence(view, currentDue);
          currentDueDay = _dayStart(currentDue);
        }
        if (guard > 0) {
          await (update(recurringRules)..where((r) => r.id.equals(rule.id)))
              .write(
            RecurringRulesCompanion(
              nextDueDate: Value(currentDue),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
          await db.syncDao.enqueue(entity: 'recurringRule', entityId: rule.id);
        }
        return posted;
      });
      postedCount += rulePosted;
    }
    return postedCount;
  }

  /// Deterministic UUID-shaped id for an auto-logged occurrence, derived from
  /// the rule id and the UTC calendar day of [due]. Stable across devices.
  String _autoLogTxnId(String ruleId, DateTime due) {
    final day = _dayStart(due);
    final key = '$ruleId|${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final bytes = crypto.sha256.convert(utf8.encode(key)).bytes;
    final b = List<int>.from(bytes.sublist(0, 16));
    b[6] = (b[6] & 0x0f) | 0x50;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex =
        b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  DateTime _dayStart(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  RecurringRuleView _toView(RecurringRule r) => RecurringRuleView(
        id: r.id,
        title: r.title,
        type: TransactionType.fromName(r.type),
        category: r.category,
        accountFrom: r.accountFrom,
        accountFromId: r.accountFromId,
        amount: r.amount,
        frequency: RecurringFrequency.fromName(r.frequency),
        dayOfMonth: r.dayOfMonth,
        nextDueDate: r.nextDueDate,
        autoLog: r.autoLog,
        notes: r.notes,
      );
}

extension on RecurringRuleView {
  RecurringRuleView copyWithNextDue(DateTime next) => RecurringRuleView(
        id: id,
        title: title,
        type: type,
        category: category,
        accountFrom: accountFrom,
        accountFromId: accountFromId,
        amount: amount,
        frequency: frequency,
        dayOfMonth: dayOfMonth,
        nextDueDate: next,
        autoLog: autoLog,
        notes: notes,
      );
}