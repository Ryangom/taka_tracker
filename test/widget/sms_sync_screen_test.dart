import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/data/sms/sms_inbox.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/more/sms_sync_screen.dart';
import 'package:taka_tracker/presentation/sms_providers.dart';

class _TestInbox implements SmsInbox {
  _TestInbox(this.messages);
  final List<RawSms> messages;

  @override
  bool get isSupported => true;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<DateTime?> firstInstallTime() async => DateTime.utc(2026, 12, 22, 6);
  @override
  Future<List<RawSms>> readSince(int sinceMs, List<String> hints) async =>
      messages.where((m) => m.dateMs >= sinceMs).toList();
}

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('SmsSyncScreen enables, scans, shows both direction buttons, and masks under Privacy Mode',
      (tester) async {
    final pendingSms = RawSms(
      sender: 'bKash',
      body: 'You have received Tk 500.00 from 01711111111. Balance Tk 1,000.00',
      dateMs: DateTime.utc(2026, 12, 22, 7).millisecondsSinceEpoch,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          smsInboxProvider.overrideWithValue(_TestInbox([pendingSms])),
        ],
        child: const MaterialApp(home: SmsSyncScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Toggle SMS sync ON -> triggers scan and shows pending review card.
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Add as income'), findsOneWidget);
    expect(find.text('Add as expense'), findsOneWidget);
    expect(find.text('Dismiss'), findsOneWidget);
    expect(find.textContaining('01711111111'), findsOneWidget);

    // Enable Privacy Mode -> masks raw SMS body and amounts.
    await db.settingsDao.put('privacyMode', 'true', queueOutbox: false);
    await tester.pumpAndSettle();
    expect(find.text('SMS text hidden while Privacy Mode is on.'), findsOneWidget);
    expect(find.textContaining('01711111111'), findsNothing);

    // Accept pending item -> card disappears and 1 transaction is saved.
    await tester.tap(find.text('Add as income'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to review'), findsOneWidget);
    expect(await db.select(db.transactions).get(), hasLength(1));

    // Unmount and advance fake clock so Drift's StreamQueryStore cleanup timer settles.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });
}
