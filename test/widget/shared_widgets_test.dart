import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/presentation/providers.dart';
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
}