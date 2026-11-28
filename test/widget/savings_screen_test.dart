import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/seed/seed_data_builder.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/savings/savings_screen.dart';

Widget _wrap() {
  final goals = SeedData.savingsGoals();
  return ProviderScope(
    overrides: [
      savingsViewsProvider.overrideWith((ref) => Stream.value(goals)),
      txnViewsProvider.overrideWith((ref) => Stream.value(<TxnView>[])),
      accountViewsProvider.overrideWith(
        (ref) => Stream.value(SeedData.accounts()),
      ),
    ],
    child: const MaterialApp(home: SavingsScreen()),
  );
}

void main() {
  testWidgets('shows Emergency Fund with 0% progress and monthly needed',
      (tester) async {
    await tester.pumpWidget(_wrap());
    await tester.pumpAndSettle();

    expect(find.text('Emergency Fund'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Deposit'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Withdraw'), findsOneWidget);
  });
}