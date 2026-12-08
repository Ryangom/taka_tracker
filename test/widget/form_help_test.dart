import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/loans/loan_form_sheet.dart';
import 'package:taka_tracker/presentation/screens/quick_add/quick_add_sheet.dart';
import 'package:taka_tracker/presentation/screens/recurring/recurring_form_sheet.dart';
import 'package:taka_tracker/presentation/screens/savings/savings_form_sheet.dart';
import 'package:taka_tracker/presentation/widgets/form_help.dart';

Widget _plain(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('form_help widgets', () {
    testWidgets('FormSheetHeader renders title and subtitle', (tester) async {
      await tester.pumpWidget(
        _plain(
          const FormSheetHeader(
            title: 'Add Thing',
            subtitle: 'Explains the form.',
            showDragHandle: false,
          ),
        ),
      );

      expect(find.text('Add Thing'), findsOneWidget);
      expect(find.text('Explains the form.'), findsOneWidget);
    });

    testWidgets('FormFieldCaption renders label, child and helper',
        (tester) async {
      await tester.pumpWidget(
        _plain(
          const FormFieldCaption(
            label: 'Due date',
            helper: 'Drives reminders.',
            child: Text('picker-slot'),
          ),
        ),
      );

      expect(find.text('Due date'), findsOneWidget);
      expect(find.text('picker-slot'), findsOneWidget);
      expect(find.text('Drives reminders.'), findsOneWidget);
    });

    testWidgets(
        'FieldInfoButton opens dialog with title, body, example and Got it closes',
        (tester) async {
      await tester.pumpWidget(
        _plain(
          const FieldInfoButton(
            title: 'Installments',
            body: 'Counts down automatically.',
            example: '12 → 9 after 3 payments.',
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.help_outline_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Installments'), findsOneWidget);
      expect(find.text('Counts down automatically.'), findsOneWidget);
      expect(find.text('12 → 9 after 3 payments.'), findsOneWidget);

      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text('Installments'), findsNothing);
    });

    testWidgets('FormImpactBanner shows its text', (tester) async {
      await tester.pumpWidget(
        _plain(
          const FormImpactBanner(
            icon: Icons.info_outline,
            text: 'Will log Balance Adjustment: +৳1,250',
          ),
        ),
      );

      expect(
        find.text('Will log Balance Adjustment: +৳1,250'),
        findsOneWidget,
      );
    });
  });

  group('form live previews', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('QuickAddSheet impact preview updates with type and amount',
        (tester) async {
      await db.accountsDao
          .upsert(name: 'Cash', type: 'cash', openingBalance: 0);
      await db.categoriesDao.seedDefaultsIfEmpty();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            home: Scaffold(body: QuickAddSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, '250');
      await tester.pumpAndSettle();
      expect(find.textContaining('counts toward'), findsWidgets);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Income'));
      await tester.pumpAndSettle();
      expect(
        find.text('Cash +৳250 • counts toward monthly income'),
        findsOneWidget,
      );
    });

    testWidgets('LoanFormSheet shows total commitment and final due date',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            home: Scaffold(body: LoanFormSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Monthly EMI'),
        '8000',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Installments remaining'),
        '12',
      );
      await tester.pumpAndSettle();

      expect(find.text('Total (12 × EMI)'), findsOneWidget);
      expect(find.text('Final due'), findsOneWidget);
    });

    testWidgets('SavingsFormSheet shows live monthly needed pace',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            home: Scaffold(body: SavingsFormSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Target'),
        '100000',
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('/month for 1 month to reach'),
        findsOneWidget,
      );
    });

    testWidgets(
        'RecurringFormSheet hides Day of month for Weekly and shows it for Monthly',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            categoryViewsProvider.overrideWith(
              (ref) => Stream.value(<CategoryView>[]),
            ),
            accountViewsProvider.overrideWith(
              (ref) => Stream.value(<AccountView>[]),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: RecurringFormSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default is Monthly.
      expect(find.text('Day of month (opt)'), findsOneWidget);

      final frequency =
          find.byType(DropdownButtonFormField<RecurringFrequency>);

      await tester.ensureVisible(frequency);
      await tester.pumpAndSettle();
      await tester.tap(frequency);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekly').last);
      await tester.pumpAndSettle();
      expect(find.text('Day of month (opt)'), findsNothing);

      await tester.ensureVisible(frequency);
      await tester.pumpAndSettle();
      await tester.tap(frequency);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monthly').last);
      await tester.pumpAndSettle();
      expect(find.text('Day of month (opt)'), findsOneWidget);
    });
  });
}
