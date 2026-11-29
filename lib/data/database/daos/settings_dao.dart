import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'settings_dao.g.dart';

/// Key-value store for tracking-start date, currency, number grouping,
/// reminder lead days, theme mode, last sync eTag, etc.
@DriftAccessor(tables: [Settings])
class SettingsDao extends DatabaseAccessor<AppDatabase>
    with _$SettingsDaoMixin {
  SettingsDao(super.db);

  static const Set<String> syncedSettingKeys = {
    'trackingStartDate',
    'firstMonthShown',
    'currency',
    'numberGrouping',
    'emiReminderLeadDays',
    'themeMode',
    'localeCode',
    'banglaDigits',
    'privacyMode',
    'autoSyncEnabled',
    'mainBankAccountId',
  };

  Future<String?> get(String key) async {
    final row = await (select(settings)..where((s) => s.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  /// The Main Bank Account id, or `null` when unset/empty.
  Future<String?> getMainBankAccountId() async {
    final value = (await get('mainBankAccountId'))?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  /// Sets (or clears with `null`) the Main Bank Account id.
  Future<void> setMainBankAccountId(String? accountId) =>
      put('mainBankAccountId', accountId ?? '');

  Stream<Map<String, String>> watchAll() {
    return select(settings).watch().map(
          (rows) => {for (final r in rows) r.key: r.value},
        );
  }

  Future<Map<String, String>> getAll() async {
    final rows = await select(settings).get();
    return {for (final r in rows) r.key: r.value};
  }

  /// All raw [Setting] rows including per-key [updatedAt] timestamps for LWW sync.
  Future<List<Setting>> getAllRows() => select(settings).get();

  Future<void> put(
    String key,
    String value, {
    bool queueOutbox = true,
    DateTime? updatedAt,
  }) async {
    final now = (updatedAt ?? DateTime.now()).toUtc();
    await into(settings).insertOnConflictUpdate(
      SettingsCompanion.insert(
        key: key,
        value: value,
        updatedAt: Value(now),
      ),
    );
    if (queueOutbox && syncedSettingKeys.contains(key)) {
      await db.syncDao.enqueue(entity: 'setting', entityId: key);
    }
  }

  Future<int> getInt(String key, {int defaultValue = 0}) async {
    final v = await get(key);
    return v == null ? defaultValue : int.tryParse(v) ?? defaultValue;
  }

  Future<DateTime?> getDate(String key) async {
    final v = await get(key);
    return v == null ? null : DateTime.tryParse(v)?.toUtc();
  }

  Future<bool> getBool(String key, {bool defaultValue = false}) async {
    final v = await get(key);
    return v == null ? defaultValue : v == '1' || v == 'true';
  }

  Future<void> putDate(
    String key,
    DateTime value, {
    bool queueOutbox = true,
  }) =>
      put(
        key,
        value.toUtc().toIso8601String(),
        queueOutbox: queueOutbox,
      );
}
