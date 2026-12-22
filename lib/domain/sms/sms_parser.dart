import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../calculators/amount_parser.dart';

/// Pure-Dart parser for Bangladesh mobile-wallet / bank SMS alerts
/// (bKash, DBBL/Rocket/Nexus, Meghna Bank). No Flutter or DB dependencies so
/// it is trivially unit-testable.
///
/// Sample formats were modelled on publicly documented alerts, e.g.
///  bKash: "Cash Out Tk 2,000.00 to 01812345678 successful. Fee Tk 37.00.
///          Balance Tk 1,173.50. TrxID 9G8H7F6E5D at 26/05/2026 14:30"
///  Rocket: "You have received Tk 500.00 from 01YYYYYYYYY6. TxnId: ABC123.
///          Balance: Tk 3,912.50"
///  Meghna: "A/C 1101XXXXXXXX036 debited by BDT 5,000.00 on 28-Jun-26 at
///          14:30. Avl Bal: BDT 4,897.50. TrxID: TXN123456789"
/// Real-world wording varies; unrecognised/ambiguous alerts go to review.
enum SmsSource {
  bkash('bKash Wallet'),
  dbbl('Rocket'),
  meghna('Meghna Bank');

  const SmsSource(this.accountName);

  /// Default ledger account name for this source.
  final String accountName;

  static SmsSource? fromName(String? n) {
    for (final s in values) {
      if (s.name == n) return s;
    }
    return null;
  }
}

enum SmsDirection { credit, debit }

class ParsedSms {
  const ParsedSms({
    required this.source,
    required this.direction,
    required this.amountPaisa,
    required this.feePaisa,
    required this.balancePaisa,
    required this.counterparty,
    required this.trxId,
    required this.occurredAtUtc,
    required this.confidence,
    required this.label,
  });

  final SmsSource source;

  /// `null` when the message mentions both/neither direction (ambiguous).
  final SmsDirection? direction;
  final int amountPaisa;
  final int feePaisa;
  final int? balancePaisa;
  final String? counterparty;
  final String? trxId;
  final DateTime occurredAtUtc;
  final double confidence;

  /// Short human label, e.g. "Cash Out", "Received".
  final String label;

  /// Messages at/above this score are auto-ledgered; the rest need review.
  static const double autoAcceptThreshold = 0.85;

  bool get isConfident =>
      direction != null && confidence >= autoAcceptThreshold;

  /// SHA-256 dedupe key. TrxID is primary; otherwise a 5-minute UTC bucket
  /// of (source, direction, amount).
  String get fingerprint {
    final basis = trxId != null
        ? '${source.name}|trx|$trxId'
        : '${source.name}|${direction?.name}|$amountPaisa|'
            '${occurredAtUtc.millisecondsSinceEpoch ~/ 300000}';
    return sha256.convert(utf8.encode(basis)).toString();
  }
}

class SmsParseResult {
  const SmsParseResult.parsed(ParsedSms this.sms) : ignoredReason = null;
  const SmsParseResult.ignored(String this.ignoredReason) : sms = null;

  final ParsedSms? sms;
  final String? ignoredReason;
}

class SmsParser {
  const SmsParser();

  static const _bnDigits = '০১২৩৪৫৬৭৮৯';

  /// Bangla→ASCII digits, currency unification (৳/BDT/Taka/Tk. → Tk),
  /// whitespace collapse.
  static String normalize(String input) {
    final sb = StringBuffer();
    for (final r in input.runes) {
      final ch = String.fromCharCode(r);
      final i = _bnDigits.indexOf(ch);
      sb.write(i >= 0 ? '$i' : ch);
    }
    return sb
        .toString()
        .replaceAll('৳', ' Tk ')
        .replaceAll(RegExp(r'\bBDT\b\.?', caseSensitive: false), ' Tk ')
        .replaceAll(RegExp(r'\bTaka\b', caseSensitive: false), ' Tk ')
        .replaceAll(RegExp(r'\bTk\b\.?', caseSensitive: false), ' Tk ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Strict sender allowlist. Unknown or empty senders are always rejected.
  static SmsSource? detectSource(String sender) {
    final s = sender.trim().toLowerCase();
    if (s.isEmpty) return null;
    if (s.contains('bkash')) return SmsSource.bkash;
    if (s.contains('meghna') || s.contains('mgbl') || s.contains('16735')) {
      return SmsSource.meghna;
    }
    if (s.contains('rocket') ||
        s.contains('dbbl') ||
        s.contains('nexus') ||
        s.contains('16216')) {
      return SmsSource.dbbl;
    }
    return null;
  }

  /// Fail-closed OTP / PIN / verification-code detector (English & Bangla).
  /// Mirrors `SmsChannel.isOtpMessage` on Android for defense in depth.
  /// Has ZERO exceptions: any match is unconditionally blocked from parsing
  /// and storage.
  static final _otpRe = RegExp(
    r'(\botp\b|\botp(?=\d)|'
    r'one[\s\-]*time|'
    r'verification\s*code|verify\s*code|'
    r'security\s*code|pass\s*code|passcode|'
    r'login\s*code|auth(?:entication)?\s*code|'
    r'secret\s*code|confirmation\s*code|'
    r'\b[mt]?pin\b|\bcvv\b|\bcvc\b|'
    r"do\s*not\s*share|don'?t\s*share|never\s*share|"
    r'your\s*code\s*(?:is|:)|code\s*(?:is|:)\s*[0-9০-৯]{4,8}|'
    r'valid\s*for\s*[0-9০-৯]+\s*(?:min|sec)|'
    r'expires?\s*in\s*[0-9০-৯]+\s*(?:min|sec)|'
    r'ওটিপি|ভেরিফিকেশন\s*কোড|গোপন\s*কোড|নিরাপত্তা\s*কোড|'
    r'পিন|শে[য়য]ার\s*করবেন\s*না|কাউকে\s*(?:বলবেন|দেবেন)\s*না)',
    caseSensitive: false,
  );

  /// Returns `true` if [rawBody] looks like an OTP, PIN, CVV, verification
  /// code, or "do not share" security SMS.
  static bool isOtpMessage(String rawBody) {
    if (rawBody.isEmpty) return false;
    return _otpRe.hasMatch(rawBody) || _otpRe.hasMatch(normalize(rawBody));
  }

  static final _amountRe = RegExp(r'Tk\s*([0-9][0-9,]*(?:\.[0-9]+)?)');

  /// Explicit transaction ID (TrxID / TxnId / Transaction ID) — always
  /// preferred over free-text `Ref` memos like bKash's "Ref groceries".
  static final _primaryTrxRe = RegExp(
    r'(?:trx\s*id|txn\s*id|transaction\s*id)\s*[:#\-]?\s*([A-Za-z0-9]{6,})',
    caseSensitive: false,
  );

  /// Fallback reference ID when no explicit TrxID/TxnId is present.
  /// Must contain at least one digit so plain memo words are never used as
  /// deduplication keys.
  static final _refTrxRe = RegExp(
    r'\bref(?:erence)?\.?(?:\s*no\.?)?\s*[:#\-]?\s*(?=[A-Za-z0-9]*\d)([A-Za-z0-9]{6,})',
    caseSensitive: false,
  );

  static final _phoneRe = RegExp(
    r'(?<![0-9A-Za-z])(?:\+?88)?(01[0-9Xx*]{9})(?![0-9A-Za-z])',
  );
  static final _acRe = RegExp(
    r'a/c\s*(?:no\.?)?\s*:?\s*([0-9Xx*]{4,}[0-9A-Za-z*]*)',
    caseSensitive: false,
  );
  static final _txnMarkerRe = RegExp(
    r'(trx\s*id|txn\s*id|transaction\s*id|\bref\b|balance|\bbal\b|credited|'
    r'debited|successful|received|\bsent\b|withdrawn|deposited)',
    caseSensitive: false,
  );
  static final _creditRe = RegExp(
    r'(you have received|\breceived\b|cash in|credited|deposited|add money|'
    r'refund|cashback received|remittance)',
    caseSensitive: false,
  );
  static final _debitRe = RegExp(
    r'(cash out|send money|you have sent|\bsent\b|payment|debited|withdrawn|'
    r'recharge|bill pay|pay bill|purchase|transfer to|paid)',
    caseSensitive: false,
  );

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12, //
  };

  SmsParseResult parse(
    String sender,
    String rawBody,
    DateTime receivedAtUtc,
  ) {
    final body = normalize(rawBody);
    if (body.isEmpty) return const SmsParseResult.ignored('empty');

    // Unconditional OTP block — runs before any transaction logic with zero
    // exceptions so no OTP/PIN/verification message can ever be tracked.
    if (isOtpMessage(rawBody)) {
      return const SmsParseResult.ignored('otp');
    }

    final source = detectSource(sender);
    if (source == null) {
      return const SmsParseResult.ignored('unsupported sender');
    }

    final hasTxnMarker = _txnMarkerRe.hasMatch(body);
    final amounts = _amountMatches(body);
    final primaryAmounts =
        amounts.where((a) => a.kind == _Kind.amount && a.paisa > 0).toList();
    if (!hasTxnMarker || primaryAmounts.isEmpty) {
      return const SmsParseResult.ignored('not a transaction (promo/info)');
    }

    final amount = primaryAmounts.first.paisa;
    final fee = amounts
        .where((a) => a.kind == _Kind.fee)
        .fold<int>(0, (p, a) => p > a.paisa ? p : a.paisa);
    final balances = amounts.where((a) => a.kind == _Kind.balance);
    final balance = balances.isEmpty ? null : balances.first.paisa;

    final isCredit = _creditRe.hasMatch(body);
    final isDebit = _debitRe.hasMatch(body);
    SmsDirection? direction;
    if (isCredit && !isDebit) direction = SmsDirection.credit;
    if (isDebit && !isCredit) direction = SmsDirection.debit;

    final trx = (_primaryTrxRe.firstMatch(body)?.group(1) ??
            _refTrxRe.firstMatch(body)?.group(1))
        ?.toUpperCase();
    final phone = _phoneRe.firstMatch(body)?.group(1);
    final ac = _acRe.firstMatch(body)?.group(1);
    final counterparty = phone ?? ac;

    var score = 0.1; // known sender
    if (direction != null) score += 0.3;
    score += 0.3; // amount
    if (trx != null) score += 0.2;
    if (balance != null) score += 0.1;
    if (score > 1) score = 1;

    return SmsParseResult.parsed(
      ParsedSms(
        source: source,
        direction: direction,
        amountPaisa: amount,
        feePaisa: fee,
        balancePaisa: balance,
        counterparty: counterparty,
        trxId: trx,
        occurredAtUtc: _parseTime(body) ?? receivedAtUtc.toUtc(),
        confidence: double.parse(score.toStringAsFixed(2)),
        label: _label(body, direction),
      ),
    );
  }

  static String _label(String body, SmsDirection? d) {
    final b = body.toLowerCase();
    if (b.contains('cash out')) return 'Cash Out';
    if (b.contains('cash in')) return 'Cash In';
    if (b.contains('send money') || b.contains('sent')) return 'Send Money';
    if (b.contains('payment') || b.contains('paid')) return 'Payment';
    if (b.contains('recharge')) return 'Recharge';
    if (b.contains('received')) return 'Received';
    return d == SmsDirection.credit
        ? 'Credit'
        : d == SmsDirection.debit
            ? 'Debit'
            : 'Transaction';
  }

  static List<_Amt> _amountMatches(String body) {
    final out = <_Amt>[];
    for (final m in _amountRe.allMatches(body)) {
      final paisa = AmountParser.tryParseSignedOrZeroPaisa(m.group(1)!);
      if (paisa == null || paisa < 0) continue;
      final start = m.start - 24 < 0 ? 0 : m.start - 24;
      final before = body.substring(start, m.start).toLowerCase();
      final kind = RegExp(r'(?:fee|charge|comm)(?:\s+is)?[\s:.]*$')
              .hasMatch(before)
          ? _Kind.fee
          : RegExp(r'(?:balance|bal)(?:\s+is)?[\s:.]*$').hasMatch(before)
              ? _Kind.balance
              : _Kind.amount;
      out.add(_Amt(kind, paisa));
    }
    return out;
  }

  /// Timestamps in alerts are Asia/Dhaka (UTC+6, no DST).
  static DateTime? _parseTime(String body) {
    final a = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})\s+(\d{1,2}):(\d{2})')
        .firstMatch(body);
    if (a != null) {
      return _dhaka(
        int.parse(a[3]!),
        int.parse(a[2]!),
        int.parse(a[1]!),
        int.parse(a[4]!),
        int.parse(a[5]!),
      );
    }
    final b = RegExp(
      r'(\d{1,2})-([A-Za-z]{3})-(\d{2,4})(?:\s+at)?\s+(\d{1,2}):(\d{2})',
    ).firstMatch(body);
    if (b != null) {
      final mon = _months[b[2]!.toLowerCase()];
      if (mon == null) return null;
      var y = int.parse(b[3]!);
      if (y < 100) y += 2000;
      return _dhaka(
        y,
        mon,
        int.parse(b[1]!),
        int.parse(b[4]!),
        int.parse(b[5]!),
      );
    }
    return null;
  }

  static DateTime? _dhaka(int y, int mo, int d, int h, int mi) {
    if (mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59) return null;
    return DateTime.utc(y, mo, d, h, mi).subtract(const Duration(hours: 6));
  }
}

enum _Kind { amount, fee, balance }

class _Amt {
  const _Amt(this.kind, this.paisa);
  final _Kind kind;
  final int paisa;
}
