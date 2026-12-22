import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/sms/sms_inbox.dart';
import 'package:taka_tracker/data/sms/sms_ingestion_service.dart';
import 'package:taka_tracker/domain/calculators/account_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

class FakeInbox implements SmsInbox {
  FakeInbox(this.messages, this.installUtc);
  final List<RawSms> messages;
  final DateTime installUtc;
  int lastSince = -1;

  @override
  bool get isSupported => true;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<DateTime?> firstInstallTime() async => installUtc;
  @override
  Future<List<RawSms>> readSince(int sinceMs, List<String> hints) async {
    lastSince = sinceMs;
    return messages.where((m) => m.dateMs >= sinceMs).toList();
  }
}

void main() {
  late AppDatabase db;
  final install = DateTime.utc(2026, 12, 22, 6);
  int ms(DateTime d) => d.millisecondsSinceEpoch;

  final cashOut = RawSms(
    sender: 'bKash',
    body: 'Cash Out Tk 2,000.00 to 01812345678 successful. Fee Tk 37.00. '
        'Balance Tk 1,173.50. TrxID 9G8H7F6E5D at 25/12/2026 14:30',
    dateMs: ms(DateTime.utc(2026, 12, 23, 8, 30)),
  );
  final noTrx = RawSms(
    sender: 'bKash',
    body: 'You have received Tk 500.00 from 01711111111. Balance Tk 1,000.00',
    dateMs: ms(DateTime.utc(2026, 12, 24, 8)),
  );
  final old = RawSms(
    sender: 'bKash',
    body: 'Cash In Tk 100.00 from 01711111111 successful. Fee Tk 0.00. '
        'Balance Tk 100.00. TrxID OLDOLD1234',
    dateMs: ms(DateTime.utc(2026, 11, 1)), // before cutoff (Nov 22)
  );
  final otp3ds = RawSms(
    sender: 'MeghnaBank',
    body: 'Your OTP is 482910 for card purchase Txn of BDT 5,000.00. '
        'Ref: AB123456. Do not share.',
    dateMs: ms(DateTime.utc(2026, 12, 24, 9)),
  );

  Future<int> smsRowCount() async => (await db.select(db.smsMessages).get()).length;

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('cutoff = install - 30 days, persisted once', () async {
    final inbox = FakeInbox([], install);
    final svc = SmsIngestionService(db, inbox);
    await svc.enable();
    expect(await svc.installCutoffUtc, DateTime.utc(2026, 11, 22, 6));
    // Re-enable with a different install time must not move the cutoff.
    final svc2 = SmsIngestionService(db, FakeInbox([], DateTime.utc(2027, 1, 1)));
    await svc2.enable();
    expect(await svc2.installCutoffUtc, DateTime.utc(2026, 11, 22, 6));
  });

  test('OTP messages are never stored in sms_messages or transactions',
      () async {
    final svc = SmsIngestionService(db, FakeInbox([otp3ds], install));
    await svc.enable();
    final res = await svc.scan();
    expect(res.added, 0);
    expect(res.pending, 0);
    expect(res.ignored, 1);
    expect(await smsRowCount(), 0);
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  test('ingests confident msg once, matches SMS balance, wipes rawBody, dedupes rescans',
      () async {
    final inbox = FakeInbox([old, cashOut, noTrx], install);
    final svc = SmsIngestionService(db, inbox);
    await svc.enable();

    final r1 = await svc.scan();
    expect(r1.added, 1);
    expect(r1.pending, 1);
    expect(inbox.lastSince, ms(DateTime.utc(2026, 11, 22, 6))); // old excluded
    expect(await smsRowCount(), 2);

    final txns = await db.select(db.transactions).get();
    expect(txns, hasLength(1));
    expect(txns.single.amount, 200000); // fee NOT added
    expect(txns.single.type, 'expense');
    expect(txns.single.notes, contains('Fee Tk 37.00'));

    // Auto-accepted SMS must have rawBody wiped for data minimization.
    final allSms = await db.select(db.smsMessages).get();
    final acceptedRow = allSms.firstWhere((r) => r.status == 'accepted');
    expect(acceptedRow.rawBody, isEmpty);

    // Account balance matches SMS balance via AccountCalculator.
    final acct = await db.accountsDao.byName('bKash Wallet');
    expect(acct, isNotNull);
    final calc = const AccountCalculator().currentBalance(
      AccountView(
        id: acct!.id,
        name: acct.name,
        type: AccountType.mobileWallet,
        openingBalance: acct.openingBalance,
      ),
      [
        TxnView(
          id: txns.single.id,
          date: txns.single.date,
          type: TransactionType.expense,
          category: txns.single.category,
          description: txns.single.description,
          accountFrom: txns.single.accountFrom,
          accountFromId: txns.single.accountFromId,
          amount: txns.single.amount,
        ),
      ],
    );
    expect(calc, 117350);

    // Watermark moved; full rescan (watermark reset) must not duplicate.
    expect(
      await svc.lastScan,
      DateTime.fromMillisecondsSinceEpoch(noTrx.dateMs, isUtc: true),
    );
    final r2 = await svc.scan();
    expect(r2.added, 0);
    await db.settingsDao.put('lastSmsScanMs', '0', queueOutbox: false);
    final r3 = await svc.scan();
    expect(r3.duplicates, 2);
    expect(await db.select(db.transactions).get(), hasLength(1));
    expect(await smsRowCount(), 2);
  });

  test('reuses existing seeded bKash Wallet account instead of duplicating',
      () async {
    final seededId = await db.accountsDao.upsert(
      name: 'bKash Wallet',
      type: 'mobileWallet',
      openingBalance: 500000,
    );
    final svc = SmsIngestionService(db, FakeInbox([cashOut], install));
    await svc.enable();
    await svc.scan();

    final accounts = await db.accountsDao.activeAccounts();
    expect(accounts, hasLength(1));
    expect(accounts.single.id, seededId);
    final tx = (await db.select(db.transactions).get()).single;
    expect(tx.accountFromId, seededId);
    expect(tx.accountFrom, 'bKash Wallet');
  });

  test('concurrent accept is atomic and wipes rawBody', () async {
    final svc = SmsIngestionService(db, FakeInbox([noTrx], install));
    await svc.enable();
    await svc.scan();
    final pending = (await db.smsDao.watchPending().first).single;
    expect(pending.rawBody, isNotEmpty);

    await Future.wait([
      svc.accept(pending.fingerprint, asIncome: true),
      svc.accept(pending.fingerprint, asIncome: true),
    ]);

    expect(await db.select(db.transactions).get(), hasLength(1));
    final updated = (await db.smsDao.byFingerprint(pending.fingerprint))!;
    expect(updated.status, 'accepted');
    expect(updated.rawBody, isEmpty);
  });

  test('reject sticks across full rescans and wipes rawBody', () async {
    final svc = SmsIngestionService(db, FakeInbox([noTrx], install));
    await svc.enable();
    await svc.scan();
    final pending = (await db.smsDao.watchPending().first).single;

    await svc.reject(pending.fingerprint);
    final rejected = (await db.smsDao.byFingerprint(pending.fingerprint))!;
    expect(rejected.status, 'rejected');
    expect(rejected.rawBody, isEmpty);

    // Reset watermark and rescan: rejected SMS must NOT resurrect.
    await db.settingsDao.put('lastSmsScanMs', '0', queueOutbox: false);
    final res = await svc.scan();
    expect(res.duplicates, 1);
    expect(res.pending, 0);
    expect(res.added, 0);
    expect(await db.smsDao.watchPending().first, isEmpty);
    expect(await db.select(db.transactions).get(), isEmpty);
  });

  test('concurrent scan calls share one run and watermark never moves backwards',
      () async {
    final svc = SmsIngestionService(db, FakeInbox([cashOut, noTrx], install));
    await svc.enable();
    final results = await Future.wait([svc.scan(), svc.scan()]);
    expect(results[0].added, 1);
    expect(results[1].added, 1); // same shared future
    expect(await db.select(db.transactions).get(), hasLength(1));
    final w = (await svc.lastScan)!;
    await svc.scan();
    expect((await svc.lastScan)!, w);
  });

  test('v5 schema has sms_messages and clearAllUserData wipes it', () async {
    final svc = SmsIngestionService(db, FakeInbox([cashOut], install));
    await svc.enable();
    await svc.scan();
    await db.clearAllUserData();
    expect(await smsRowCount(), 0);
  });
}
