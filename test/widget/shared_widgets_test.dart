import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/widgets/app_bottom_sheet.dart';
import 'package:taka_tracker/presentation/widgets/money_text.dart';
import 'package:taka_tracker/presentation/widgets/month_selector_bar.dart';

Widget _wrap(Widget child, {List<dynamic> overrides = const []}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  group('MoneyText', () {
    testWidgets('formats en_IN grouping (South-Asian)', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MoneyText(paisa: 100000000), // ৳10,00,000
          overrides: [numberGroupingProvider.overrideWithValue('en_IN')],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('৳10,00,000'), findsOneWidget);
    });

    testWidgets('formats en_US grouping (Western)', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MoneyText(paisa: 100000000), // ৳1,000,000
          overrides: [numberGroupingProvider.overrideWithValue('en_US')],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('৳1,000,000'), findsOneWidget);
    });

    testWidgets('masks to bullets when privacy mode is on', (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MoneyText(paisa: 2900000),
          overrides: [privacyModeProvider.overrideWithValue(true)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('৳ ••••••'), findsOneWidget);
    });

    testWidgets('respectPrivacy false shows value even in privacy mode',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          const MoneyText(paisa: 2900000, respectPrivacy: false),
          overrides: [privacyModeProvider.overrideWithValue(true)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('৳29,000'), findsOneWidget);
    });
  });

  group('MonthSelectorBar', () {
    testWidgets('advances December to January of next year', (tester) async {
      DateTime? picked;
      await tester.pumpWidget(
        _wrap(
          MonthSelectorBar(
            month: DateTime(2026, 12, 1),
            onChanged: (m) => picked = m,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(picked, DateTime(2027, 1, 1));
    });

    testWidgets('goes back from January to December of prior year',
        (tester) async {
      DateTime? picked;
      await tester.pumpWidget(
        _wrap(
          MonthSelectorBar(
            month: DateTime(2027, 1, 1),
            onChanged: (m) => picked = m,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(picked, DateTime(2026, 12, 1));
    });
  });

  group('showAppBottomSheet', () {
    testWidgets('shifts sheet content above the on-screen keyboard',
        (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showAppBottomSheet<void>(
                  context: ctx,
                  builder: (_) => const SizedBox(
                    height: 200,
                    child: Center(child: Text('Sheet Save')),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final bottomBefore = tester.getBottomLeft(find.text('Sheet Save')).dy;

      // Simulate a 300px software keyboard appearing.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      final bottomAfter = tester.getBottomLeft(find.text('Sheet Save')).dy;
      expect(bottomAfter, lessThanOrEqualTo(500));
      expect(bottomBefore - bottomAfter, closeTo(300, 1));
    });
  });
}