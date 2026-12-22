import 'package:drift/drift.dart';

import '../../domain/sms/sms_parser.dart';
import '../database/database.dart';
import 'sms_inbox.dart';

class SmsScanResult {
  const SmsScanResult({
    this.scanned = 0,
    this.added = 0,
    this.pending = 0,
    this.duplicates = 0,
    this.ignored = 0,
  });
  final int scanned, added, pending, duplicates, ignored;
}

/// Reads the inbox, parses alerts, dedupes by fingerprint and either posts
/// confident matches to the ledger or queues them for review.
///
/// Settings keys (local only, never synced):
///  * `smsSyncEnabled`   – "1" once set up
///  * `installCutoffUtc` – epoch-ms: firstInstall(UTC) − 30 days, set once
///  * `lastSmsScanMs`    – watermark; only ever moves forward
class SmsIngestionService {
  SmsIngestionService(this.db, this.inbox, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final AppDatabase db;
  final SmsInbox inbox;
  final DateTime Function() _now;
  final SmsParser _parser = const SmsParser();
  Future<SmsScanResult>? _activeScan;

  static const lookback = Duration(days: 30);
  static const _senderHints = [
    'bkash',
    'rocket',
    'dbbl',
    'nexus',
    '16216',
    'meghna',
    'mgbl',
    '16735',
  ];

  Future<bool> get isEnabled async =>
      (await db.settingsDao.get('smsSyncEnabled')) == '1';

  Future<DateTime?> get installCutoffUtc async {
    final ms = await db.settingsDao.getInt('installCutoffUtc', defaultValue: 0);
    return ms == 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<DateTime?> get lastScan async {
    final ms = await db.settingsDao.getInt('lastSmsScanMs', defaultValue: 0);
    return ms == 0 ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  /// First-time setup: computes and persists the cutoff exactly once, so a
  /// restart (or re-enable) never drifts the window backwards.
  Future<void> enable() async {
    if (await installCutoffUtc == null) {
      final install = (await inbox.firstInstallTime()) ?? _now();
      final cutoff = install.toUtc().subtract(lookback);
      await db.settingsDao.put(
        'installCutoffUtc',
        '${cutoff.millisecondsSinceEpoch}',
        queueOutbox: false,
      );
    }
    await db.settingsDao.put('smsSyncEnabled', '1', queueOutbox: false);
  }

  Future<void> disable() =>
      db.settingsDao.put('smsSyncEnabled', '0', queueOutbox: false);

  /// Scans new messages. Concurrent callers share the same in-flight scan so
  /// overlapping runs can never rewind `lastSmsScanMs`.
  Future<SmsScanResult> scan() {
    final running = _activeScan;
    if (running != null) return running;
    final future = _runScan().whenComplete(() => _activeScan = null);
    _activeScan = future;
    return future;
  }

  Future<SmsScanResult> _runScan() async {
    if (!await isEnabled || !inbox.isSupported) return const SmsScanResult();
    if (!await inbox.hasPermission()) return const SmsScanResult();
    final cutoff = await installCutoffUtc;
    if (cutoff == null) return const SmsScanResult();

    final cutoffMs = cutoff.millisecondsSinceEpoch;
    final lastMs = (await lastScan)?.millisecondsSinceEpoch ?? 0;
    final since = lastMs > cutoffMs ? lastMs : cutoffMs;

    final raw = (await inbox.readSince(since, _senderHints))
        .where((m) => m.dateMs >= since)
        .toList()
      ..sort((a, b) => a.dateMs.compareTo(b.dateMs));

    var added = 0, pending = 0, dupes = 0, ignored = 0;
    var maxSeen = lastMs;
    for (final m in raw) {
      if (m.dateMs > maxSeen) maxSeen = m.dateMs;

      // Defense-in-depth OTP guard: never parse or store OTP/PIN messages.
      if (SmsParser.isOtpMessage(m.body)) {
        ignored++;
        continue;
      }

      final r = _parser.parse(
        m.sender,
        m.body,
        DateTime.fromMillisecondsSinceEpoch(m.dateMs, isUtc: true),
      );
      final sms = r.sms;
      if (sms == null) {
        ignored++;
        continue;
      }
      final outcome = await _ingest(sms, m);
      switch (outcome) {
        case _Outcome.duplicate:
          dupes++;
        case _Outcome.added:
          added++;
        case _Outcome.pending:
          pending++;
      }
    }
    if (maxSeen > lastMs) {
      await db.settingsDao
          .put('lastSmsScanMs', '$maxSeen', queueOutbox: false);
    }
    return SmsScanResult(
      scanned: raw.length,
      added: added,
      pending: pending,
      duplicates: dupes,
      ignored: ignored,
    );
  }

  Future<_Outcome> _ingest(ParsedSms sms, RawSms raw) {
    // Third defense-in-depth OTP guard before touching SQLite.
    if (SmsParser.isOtpMessage(raw.body)) {
      return Future.value(_Outcome.duplicate);
    }
    return db.transaction(() async {
      final fp = sms.fingerprint;
      final confident = sms.isConfident;
      final inserted = await db.smsDao.insertIfNew(
        SmsMessagesCompanion.insert(
          fingerprint: fp,
          source: sms.source.name,
          sender: Value(raw.sender),
          direction: Value(sms.direction?.name),
          amount: sms.amountPaisa,
          fee: Value(sms.feePaisa),
          balance: Value(sms.balancePaisa),
          counterparty: Value(sms.counterparty),
          trxId: Value(sms.trxId),
          label: Value(sms.label),
          // Minimize sensitive data at rest: only keep rawBody while a row
          // actually awaits user review.
          rawBody: confident ? '' : raw.body,
          occurredAt: sms.occurredAtUtc,
          confidence: sms.confidence,
          status: 'pending',
          createdAt: _now().toUtc(),
        ),
      );
      if (!inserted) return _Outcome.duplicate;
      if (!confident) return _Outcome.pending;
      await _acceptLocked(fp);
      return _Outcome.added;
    });
  }

  /// Atomically posts a pending SMS to the ledger and wipes its `rawBody`.
  /// [asIncome] overrides/sets the direction for ambiguous rows. The fee is
  /// kept off the amount (stored in notes) so Cash Out / transfer fees never
  /// create a second entry.
  Future<String?> accept(String fingerprint, {bool? asIncome}) {
    return db.transaction(() => _acceptLocked(fingerprint, asIncome: asIncome));
  }

  Future<String?> _acceptLocked(String fingerprint, {bool? asIncome}) async {
    final row = await db.smsDao.byFingerprint(fingerprint);
    if (row == null) return null;
    if (row.status != 'pending') return row.transactionId;
    final income = asIncome ?? (row.direction == 'credit');
    final source = SmsSource.fromName(row.source) ?? SmsSource.bkash;
    final account = await _ensureAccount(source, row, income);
    final who = row.counterparty == null ? '' : ' · ${row.counterparty}';
    final notes = [
      'SMS ${source.accountName}',
      if (row.trxId != null) 'TrxID ${row.trxId}',
      if (row.fee > 0) 'Fee Tk ${(row.fee / 100).toStringAsFixed(2)}',
      if (row.balance != null)
        'Balance Tk ${(row.balance! / 100).toStringAsFixed(2)}',
    ].join(' | ');
    final txId = await db.transactionsDao.upsert(
      date: row.occurredAt.toLocal(),
      type: income ? 'income' : 'expense',
      category: income ? 'Other Income' : 'Other',
      accountFrom: account.name,
      accountFromId: account.id,
      amount: row.amount,
      description: '${row.label}$who',
      notes: notes,
    );
    await db.smsDao.markAccepted(fingerprint, txId);
    return txId;
  }

  Future<void> reject(String fingerprint) => db.smsDao.markRejected(fingerprint);

  /// Finds an existing active account for [source] (including seeded accounts
  /// like `bKash Wallet`) or creates one. For a newly created account, the
  /// opening balance is back-computed from the SMS balance using only
  /// `row.amount` (matching what `AccountCalculator` deducts).
  Future<({String id, String name})> _ensureAccount(
    SmsSource source,
    SmsMessage row,
    bool income,
  ) async {
    final active = await db.accountsDao.activeAccounts();
    final exact = active.where(
      (a) => a.name.trim().toLowerCase() == source.accountName.toLowerCase(),
    );
    if (exact.isNotEmpty) {
      final a = exact.first;
      return (id: a.id, name: a.name);
    }

    final keyword = switch (source) {
      SmsSource.bkash => 'bkash',
      SmsSource.dbbl => 'rocket',
      SmsSource.meghna => 'meghna',
    };
    final matched = active.where(
      (a) => a.name.toLowerCase().contains(keyword),
    );
    if (matched.isNotEmpty) {
      final a = matched.first;
      return (id: a.id, name: a.name);
    }

    var opening = 0;
    if (row.balance != null) {
      opening = income ? row.balance! - row.amount : row.balance! + row.amount;
    }
    final id = await db.accountsDao.upsert(
      name: source.accountName,
      type: source == SmsSource.meghna ? 'bank' : 'mobileWallet',
      openingBalance: opening,
      notes: 'Auto-created by SMS sync',
    );
    return (id: id, name: source.accountName);
  }
}

enum _Outcome { duplicate, added, pending }
