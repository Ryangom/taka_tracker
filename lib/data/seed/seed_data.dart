import '../database/database.dart';

/// Initializes a brand-new user account with blank ৳0 starter accounts
/// (Cash, Bank Account, bKash Wallet) and default BDT settings — no sample
/// balances, credit card debt, loans, or goals.
///
/// Idempotent: only runs if the local Accounts table has no rows at all
/// (including archived ones), so archiving every account never re-seeds.
Future<void> seedIfEmpty(AppDatabase db) async {
  // ---- Default BDT categories (idempotent; also seeds upgraded v1 users) ----
  await db.categoriesDao.seedDefaultsIfEmpty();

  final existingAccounts = await db.accountsDao.allRows();
  if (existingAccounts.isNotEmpty) return;

  final now = DateTime.now().toUtc();
  final trackingStart = DateTime.utc(now.year, now.month, now.day);
  final firstMonth = DateTime.utc(now.year, now.month, 1);

  // ---- Blank starter accounts (৳0 opening balances) ----
  await db.accountsDao.upsert(
    name: 'Cash',
    type: 'cash',
    openingBalance: 0,
  );
  final bankId = await db.accountsDao.upsert(
    name: 'Bank Account',
    type: 'bank',
    openingBalance: 0,
  );
  await db.accountsDao.upsert(
    name: 'bKash Wallet',
    type: 'mobileWallet',
    openingBalance: 0,
  );

  // ---- Default Settings ----
  await db.settingsDao.putDate('trackingStartDate', trackingStart);
  await db.settingsDao.put(
    'firstMonthShown',
    firstMonth.toIso8601String().split('T').first,
  );
  await db.settingsDao.put('currency', 'BDT');
  // 'en_IN' = South-Asian grouping (10,00,000), 'en_US' = western (1,000,000).
  await db.settingsDao.put('numberGrouping', 'en_IN');
  await db.settingsDao.put('emiReminderLeadDays', '3');
  await db.settingsDao.put('themeMode', 'system');
  await db.settingsDao.put('schemaVersion', '2');
  await db.settingsDao.put('deviceId', _deviceId());
  await db.settingsDao.put('lastSyncAt', '');
  await db.settingsDao.put('remoteETag', '');

  // ---- Main Bank Account default ----
  if (await db.settingsDao.getMainBankAccountId() == null) {
    await db.settingsDao.setMainBankAccountId(bankId);
  }
}

String _deviceId() {
  return 'device-${DateTime.now().millisecondsSinceEpoch}';
}
