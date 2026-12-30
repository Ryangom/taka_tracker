import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/ious/iou_form_sheet.dart';
import 'package:taka_tracker/presentation/screens/ious/iou_payment_sheet.dart';
import 'package:taka_tracker/presentation/screens/ious/ious_screen.dart';

Widget _wrap(AppDatabase db) {
  return ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: const MaterialApp(home: IousScreen()),
  );
}

void main() {
  testWidgets(
    'renders Total Pabo, Total Dibo, and Net accurately for mixed open & paid entries',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      // Open Pabo: ৳5,000 + ৳2,500 = ৳7,500
      await db.iousDao.upsert(
        direction: 'pabo',
        personName: 'Rahim',
        amount: 500000,
        givenDate: DateTime.utc(2026, 11, 10),
        notes: 'Lunch split',
      );
      await db.iousDao.upsert(
        direction: 'pabo',
        personName: 'Karim',
        amount: 250000,
        givenDate: DateTime.utc(2026, 11, 15),
      );
      // Paid Pabo: ৳3,000 (must NOT count in open Total Pabo)
      await db.iousDao.upsert(
        direction: 'pabo',
        personName: 'Sadia',
        amount: 300000,
        givenDate: DateTime.utc(2026, 11, 1),
        isPaid: true,
        paidDate: DateTime.utc(2026, 11, 8),
      );
      // Open Dibo: ৳2,000
      await db.iousDao.upsert(
        direction: 'dibo',
        personName: 'Nadia',
        amount: 200000,
        givenDate: DateTime.utc(2026, 11, 18),
      );
      // Paid Dibo: ৳1,500 (must NOT count in open Total Dibo)
      await db.iousDao.upsert(
        direction: 'dibo',
        personName: 'Tanvir',
        amount: 150000,
        givenDate: DateTime.utc(2026, 11, 2),
        isPaid: true,
        paidDate: DateTime.utc(2026, 11, 5),
      );

      await tester.pumpWidget(_wrap(db));
      await tester.pumpAndSettle();

      // Summary totals: Pabo ৳7,500, Dibo ৳2,000, Net +৳5,500, 3 open • 2 paid
      expect(find.text('Total Pabo'), findsOneWidget);
      expect(find.text('Total Dibo'), findsOneWidget);
      expect(find.text('৳7,500'), findsOneWidget);
      expect(find.text('৳2,000'), findsWidgets);
      expect(find.text('+৳5,500'), findsOneWidget);
      expect(find.text('3 open • 2 paid'), findsOneWidget);

      // Paid entries show their paid date
      expect(find.text('Rahim'), findsOneWidget);
      expect(find.text('Nadia'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Paid on 8 Nov 2026'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Paid on 8 Nov 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'adding a new Pabo entry via IouFormSheet persists to SQLite and appears in list',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(_wrap(db));
      await tester.pumpAndSettle();

      expect(find.text('No Pabo / Dibo entries yet'), findsOneWidget);

      await tester.tap(find.widgetWithText(FloatingActionButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.byType(IouFormSheet), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Person Name'),
        'Mizan',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '1500',
      );

      final saveBtn = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Persisted in SQLite
      final rows = await db.iousDao.activeIous();
      expect(rows, hasLength(1));
      expect(rows.first.direction, 'pabo');
      expect(rows.first.personName, 'Mizan');
      expect(rows.first.amount, 150000);
      expect(rows.first.isPaid, isFalse);

      // Rendered in UI & summary updated
      expect(find.text('Mizan'), findsOneWidget);
      expect(find.text('+৳1,500'), findsOneWidget);
      expect(find.text('1 open • 0 paid'), findsOneWidget);
    },
  );

  testWidgets(
    'tapping Mark Paid marks entry paid, records paid date, and updates totals immediately',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final paboId = await db.iousDao.upsert(
        direction: 'pabo',
        personName: 'Arif',
        amount: 400000, // ৳4,000
        givenDate: DateTime.utc(2026, 11, 12),
      );
      await db.iousDao.upsert(
        direction: 'dibo',
        personName: 'Tarek',
        amount: 100000, // ৳1,000
        givenDate: DateTime.utc(2026, 11, 14),
      );

      await tester.pumpWidget(_wrap(db));
      await tester.pumpAndSettle();

      expect(find.text('৳4,000'), findsWidgets);
      expect(find.text('+৳3,000'), findsOneWidget);
      expect(find.text('2 open • 0 paid'), findsOneWidget);

      // Tap Mark Paid on Arif's card (newest givenDate is Tarek, so locate Arif's card)
      final arifCard = find.ancestor(
        of: find.text('Arif'),
        matching: find.byType(Card),
      );
      final markPaidBtn = find.descendant(
        of: arifCard,
        matching: find.text('Mark Paid'),
      );
      await tester.ensureVisible(markPaidBtn);
      await tester.pumpAndSettle();
      await tester.tap(markPaidBtn);
      await tester.pumpAndSettle();

      // Confirm dialog
      expect(find.text('Mark as Paid'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm Paid'));
      await tester.pumpAndSettle();

      // Verify SQLite updated with isPaid=true and paidDate recorded
      final rows = await db.iousDao.activeIous();
      final arifRow = rows.firstWhere((r) => r.id == paboId);
      expect(arifRow.isPaid, isTrue);
      expect(arifRow.paidDate, isNotNull);

      final todayFormatted = DateFormat('d MMM yyyy').format(DateTime.now());
      expect(find.text('Paid on $todayFormatted'), findsOneWidget);

      // Totals updated immediately: Total Pabo ৳0, Total Dibo ৳1,000, Net -৳1,000
      expect(find.text('৳0'), findsOneWidget);
      expect(find.text('-৳1,000'), findsOneWidget);
      expect(find.text('1 open • 1 paid'), findsOneWidget);
    },
  );

  testWidgets('filtering by Pabo, Dibo, Unpaid, and Paid works properly',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await db.iousDao.upsert(
      direction: 'pabo',
      personName: 'OpenPaboPerson',
      amount: 100000,
      givenDate: DateTime.utc(2026, 11, 20),
    );
    await db.iousDao.upsert(
      direction: 'dibo',
      personName: 'OpenDiboPerson',
      amount: 200000,
      givenDate: DateTime.utc(2026, 11, 19),
    );
    await db.iousDao.upsert(
      direction: 'pabo',
      personName: 'PaidPaboPerson',
      amount: 300000,
      givenDate: DateTime.utc(2026, 11, 10),
      isPaid: true,
      paidDate: DateTime.utc(2026, 11, 15),
    );

    await tester.pumpWidget(_wrap(db));
    await tester.pumpAndSettle();

    // Initially all 3 visible
    expect(find.text('OpenPaboPerson'), findsOneWidget);
    expect(find.text('OpenDiboPerson'), findsOneWidget);
    expect(find.text('PaidPaboPerson'), findsOneWidget);

    // Filter Pabo
    await tester.tap(find.text('Pabo (Owed to Me)'));
    await tester.pumpAndSettle();
    expect(find.text('OpenPaboPerson'), findsOneWidget);
    expect(find.text('PaidPaboPerson'), findsOneWidget);
    expect(find.text('OpenDiboPerson'), findsNothing);

    // Filter Dibo
    await tester.tap(find.text('Dibo (I Owe)'));
    await tester.pumpAndSettle();
    expect(find.text('OpenDiboPerson'), findsOneWidget);
    expect(find.text('OpenPaboPerson'), findsNothing);
    expect(find.text('PaidPaboPerson'), findsNothing);

    // Reset direction to All, then filter Unpaid
    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Unpaid'));
    await tester.pumpAndSettle();
    expect(find.text('OpenPaboPerson'), findsOneWidget);
    expect(find.text('OpenDiboPerson'), findsOneWidget);
    expect(find.text('PaidPaboPerson'), findsNothing);

    // Filter Paid
    await tester.tap(find.widgetWithText(ChoiceChip, 'Paid'));
    await tester.pumpAndSettle();
    expect(find.text('PaidPaboPerson'), findsOneWidget);
    expect(find.text('OpenPaboPerson'), findsNothing);
    expect(find.text('OpenDiboPerson'), findsNothing);
  });

  testWidgets(
    'partial payment workflow updates remaining, shows Partial badge/filter, and auto-settles when paid in full',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await db.iousDao.upsert(
        direction: 'pabo',
        personName: 'Hasan',
        amount: 1000000, // ৳10,000
        givenDate: DateTime.utc(2026, 12, 1),
      );

      await tester.pumpWidget(_wrap(db));
      await tester.pumpAndSettle();

      // Open payment sheet from Hasan's card
      await tester.tap(find.text('Add Payment'));
      await tester.pumpAndSettle();
      expect(find.byType(IouPaymentSheet), findsOneWidget);

      // Record first partial payment: ৳2,000
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Payment Amount'),
        '2000',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Notes (optional)'),
        '1st installment',
      );
      final recordBtn = find.widgetWithText(FilledButton, 'Record Payment');
      await tester.ensureVisible(recordBtn);
      await tester.pumpAndSettle();
      await tester.tap(recordBtn);
      await tester.pumpAndSettle();

      // Close sheet to verify card & header summary
      Navigator.of(tester.element(find.byType(IouPaymentSheet))).pop();
      await tester.pumpAndSettle();

      expect(find.text('Partial'), findsNWidgets(2)); // Filter chip + badge
      expect(find.text('৳8,000'), findsWidgets); // Header Total Pabo + card remaining
      expect(find.text('৳2,000'), findsWidgets); // Paid progress + history
      expect(find.text('1st installment'), findsOneWidget);
      expect(find.text('+৳8,000'), findsOneWidget); // Net

      // Filter by Partial chip
      await tester.tap(find.widgetWithText(ChoiceChip, 'Partial'));
      await tester.pumpAndSettle();
      expect(find.text('Hasan'), findsOneWidget);

      // Open payment sheet again and pay full remaining ৳8,000
      final addPaymentAgain = find.text('Add Payment');
      await tester.ensureVisible(addPaymentAgain);
      await tester.pumpAndSettle();
      await tester.tap(addPaymentAgain);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ActionChip, 'Full remaining'));
      await tester.pumpAndSettle();
      final recordFinalBtn =
          find.widgetWithText(FilledButton, 'Record Payment');
      await tester.ensureVisible(recordFinalBtn);
      await tester.pumpAndSettle();
      await tester.tap(recordFinalBtn);
      await tester.pumpAndSettle();

      // Sheet auto-closed after full settlement; verify totals are now 0
      expect(find.byType(IouPaymentSheet), findsNothing);
      expect(find.text('0 open • 1 paid'), findsOneWidget);
      // Switch to Paid filter to verify Hasan is settled
      await tester.tap(find.widgetWithText(ChoiceChip, 'Paid'));
      await tester.pumpAndSettle();
      expect(find.text('Hasan'), findsOneWidget);
    },
  );
}
