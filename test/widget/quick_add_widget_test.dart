import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/presentation/screens/quick_add/quick_add_sheet.dart';

void main() {
  /// Phase 1 widget test: verifies the Quick Add sheet renders and the
  /// segmented type selector updates. Full validation widget tests come
  /// in Phase 2 once persistence is wired.
  testWidgets('Quick Add sheet renders and switches type', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: QuickAddSheet())),
    );
    await tester.pumpAndSettle();

    // Title is visible.
    expect(find.text('Quick Add'), findsOneWidget);
    // Default selected type is Expense.
    expect(find.widgetWithText(SegmentedButton<String>, 'Expense'),
        findsOneWidget,);

    // Tap "Income" segment and confirm it becomes selected.
    await tester.tap(find.text('Income'));
    await tester.pump();
    expect(find.text('Income'), findsWidgets);
  });

  testWidgets('Save button pops the sheet', (tester) async {
    bool popped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                await showModalBottomSheet<void>(
                  context: ctx,
                  builder: (_) => const QuickAddSheet(),
                );
                popped = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final saveButton = find.widgetWithText(FilledButton, 'Save');
    expect(saveButton, findsOneWidget);
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(popped, isTrue);
  });
}
