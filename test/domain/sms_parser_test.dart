import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/domain/sms/sms_parser.dart';

void main() {
  const p = SmsParser();
  final rx = DateTime.utc(2026, 12, 22, 6);

  ParsedSms ok(String sender, String body) {
    final r = p.parse(sender, body, rx);
    expect(r.sms, isNotNull, reason: r.ignoredReason);
    return r.sms!;
  }

  group('bKash', () {
    test('cash out with fee, balance, trx, timestamp', () {
      final s = ok(
        'bKash',
        'Cash Out Tk 2,000.00 to 01812345678 successful. Fee Tk 37.00. '
            'Balance Tk 1,173.50. TrxID 9G8H7F6E5D at 26/05/2026 14:30',
      );
      expect(s.source, SmsSource.bkash);
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaisa, 200000);
      expect(s.feePaisa, 3700); // fee separate from amount
      expect(s.balancePaisa, 117350);
      expect(s.counterparty, '01812345678');
      expect(s.trxId, '9G8H7F6E5D');
      expect(s.occurredAtUtc, DateTime.utc(2026, 5, 26, 8, 30)); // Dhaka +6
      expect(s.isConfident, isTrue);
    });

    test('received money', () {
      final s = ok(
        'bKash',
        'You have received Tk 500.00 from 01711111111. Fee Tk 0.00. '
            'Balance Tk 1,234.56. TrxID ABC123XYZ9 at 22/12/2026 10:30',
      );
      expect(s.direction, SmsDirection.credit);
      expect(s.amountPaisa, 50000);
      expect(s.feePaisa, 0);
    });

    test('Ref memo before TrxID never hijacks TrxID fingerprint', () {
      final a = ok(
        'bKash',
        'Send Money Tk 1,000.00 to 01711111111 successful. Ref groceries. '
            'Fee Tk 5.00. Balance Tk 4,000.00. TrxID 9G8H7F6E5D at 26/05/2026 14:30',
      );
      final b = ok(
        'bKash',
        'Send Money Tk 1,000.00 to 01711111111 successful. Ref groceries. '
            'Fee Tk 5.00. Balance Tk 3,000.00. TrxID ZZZ9998887 at 26/06/2026 14:30',
      );
      expect(a.trxId, '9G8H7F6E5D');
      expect(b.trxId, 'ZZZ9998887');
      expect(a.fingerprint, isNot(b.fingerprint));
    });
  });

  group('DBBL / Rocket', () {
    test('cash out', () {
      final s = ok(
        '16216',
        'Cash Out successful. Tk 2,000.00 withdrawn by 01XXXXXXXX7. '
            'Fee Tk 18.00. TxnId: TXN2026XYZ789. Balance: Tk 3,412.50',
      );
      expect(s.source, SmsSource.dbbl);
      expect(s.direction, SmsDirection.debit);
      expect(s.feePaisa, 1800);
      expect(s.balancePaisa, 341250);
      expect(s.trxId, 'TXN2026XYZ789');
    });

    test('received with ৳ and Bangla digits', () {
      final s = ok(
        'Rocket',
        'You have received ৳৫০০.৫০ from 01711111111. '
            'TxnId: ROCK12345. Balance: ৳১,২০০.০০',
      );
      expect(s.amountPaisa, 50050);
      expect(s.balancePaisa, 120000);
      expect(s.direction, SmsDirection.credit);
    });
  });

  group('Meghna Bank', () {
    test('debit alert with masked A/C and BDT', () {
      final s = ok(
        'MeghnaBank',
        'A/C 1101XXXXXXXX036 debited by BDT 5,000.00 on 28-Jun-26 at 14:30. '
            'Avl Bal: BDT 4,897.50. TrxID: TXN123456789. Meghna Bank PLC',
      );
      expect(s.source, SmsSource.meghna);
      expect(s.direction, SmsDirection.debit);
      expect(s.amountPaisa, 500000);
      expect(s.balancePaisa, 489750);
      expect(s.counterparty, '1101XXXXXXXX036');
      expect(s.occurredAtUtc, DateTime.utc(2026, 6, 28, 8, 30));
    });

    test('credit alert via MGBL short sender', () {
      final s = ok(
        'MGBL',
        'A/C 1101XXXXXXXX036 credited by BDT 30,000.00 on 23-Jun-26 at 11:15. '
            'Avl Bal: BDT 35,000.00. TrxID: TXN987654321',
      );
      expect(s.source, SmsSource.meghna);
      expect(s.direction, SmsDirection.credit);
    });
  });

  group('strict OTP & security blocking', () {
    final otpSamples = <String>[
      'Your bKash verification code is 123456',
      // 3DS OTP mentioning Txn, BDT, purchase, and Ref — must NEVER parse!
      'Your OTP is 123456 for card purchase Txn of BDT 5,000.00. Ref: AB123456.',
      'OTP 482910 for bKash payment of Tk 2,000.00. Balance Tk 9,000.00. TrxID 9G8H7F6E5D',
      'One-time password 654321 for DBBL transfer of Tk 1,000.00.',
      'Your Rocket PIN is 1234. Never share with anyone.',
      'Enter MPIN 4321 to confirm payment of Tk 500.00.',
      'Security code 778899 valid for 5 min. Do not share.',
      'আপনার বিকাশ ওটিপি ১২৩৪৫৬। কাউকে বলবেন না।',
      'আপনার ভেরিফিকেশন কোড ৬৫৪৩২১। কারো সাথে শেয়ার করবেন না।',
      'আপনার গোপন কোড ৯৯৮৮৭৭ এবং পিন কাউকে দেবেন না।',
    ];

    for (final sample in otpSamples) {
      test('blocks OTP/PIN unconditionally: "$sample"', () {
        expect(SmsParser.isOtpMessage(sample), isTrue);
        final r = p.parse('bKash', sample, rx);
        expect(r.sms, isNull);
        expect(r.ignoredReason, 'otp');
      });
    }
  });

  group('filters & confidence', () {
    test('promo ignored', () {
      final r = p.parse(
        'bKash',
        'Get 5% cashback on payment this week! Dial *247#',
        rx,
      );
      expect(r.sms, isNull);
    });

    test('balance-only inquiry ignored', () {
      final r = p.parse(
        'bKash',
        'Your bKash balance is Tk 1,500.00.',
        rx,
      );
      expect(r.sms, isNull);
    });

    test('zero-amount message ignored', () {
      final r = p.parse(
        'bKash',
        'You have received Cashback Tk 0.00. Balance Tk 500.00. TrxID ABC123456',
        rx,
      );
      expect(r.sms, isNull);
    });

    test('unknown or empty sender ignored', () {
      expect(
        p.parse('Grameenphone', 'You have received Tk 5. Balance Tk 9', rx).sms,
        isNull,
      );
      expect(
        p.parse('', 'Cash Out Tk 100.00 successful. Balance Tk 500.00. TrxID ABC123456', rx).sms,
        isNull,
      );
    });

    test('missing TrxID falls back to review and a bucket fingerprint', () {
      final a = ok(
        'bKash',
        'You have received Tk 500.00 from 01711111111. Balance Tk 1,000.00',
      );
      expect(a.trxId, isNull);
      expect(a.isConfident, isFalse);
      final b = p.parse(
        'bKash',
        'You have received Tk 500.00 from 01711111111. Balance Tk 1,000.00',
        rx.add(const Duration(minutes: 1)),
      ).sms!;
      expect(a.fingerprint, b.fingerprint); // same 5-minute bucket
      final c = p.parse(
        'bKash',
        'You have received Tk 500.00 from 01711111111. Balance Tk 1,000.00',
        rx.add(const Duration(minutes: 30)),
      ).sms!;
      expect(a.fingerprint, isNot(c.fingerprint));
    });

    test('ambiguous direction has null direction', () {
      final s = ok(
        'bKash',
        'Payment received Tk 100.00. TrxID ABCDEF123. Balance Tk 900.00',
      );
      expect(s.direction, isNull);
      expect(s.isConfident, isFalse);
    });

    test('TrxID fingerprint ignores formatting differences', () {
      final a = ok(
        'bKash',
        'Cash Out Tk 100 to 01711111111 successful. Fee Tk 1. Balance Tk 5. TrxID ab12cd34ef',
      );
      final b = ok(
        'bKash',
        'Cash Out Tk 100.00 to 01711111111 successful. Fee Tk 1.00. Balance Tk 5.00. TrxID AB12CD34EF',
      );
      expect(a.fingerprint, b.fingerprint);
    });
  });
}
