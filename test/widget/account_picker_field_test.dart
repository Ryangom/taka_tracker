import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/widgets/account_picker_field.dart';

AccountView _account(
  String name,
  AccountType type, {
  bool isPrimary = false,
}) {
  return AccountView(
    id: 'id-$name',
    name: name,
    type: type,
    openingBalance: 0,
    isPrimary: isPrimary,
  );
}

Future<void> _pumpField(
  WidgetTester tester, {
  required List<AccountView> accounts,
  String? selectedName,
  ValueChanged<String?>? onChanged,
  String? excludeAccountName,
  bool showArchivedWarning = false,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AccountPickerField(
          accounts: accounts,
          selectedName: selectedName,
          onChanged: onChanged ?? (_) {},
          label: 'Account',
          excludeAccountName: excludeAccountName,
          showArchivedWarning: showArchivedWarning,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('renders empty accounts without throwing', (tester) async {
    await _pumpField(tester, accounts: const [], selectedName: null);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps an archived/missing selectedName visible instead of '
      'crashing or wiping it', (tester) async {
    await _pumpField(
      tester,
      accounts: [_account('Cash', AccountType.cash)],
      selectedName: 'Old Bank',
      showArchivedWarning: true,
    );
    expect(find.text('Old Bank'), findsOneWidget);
    expect(
      find.text('This account is no longer available. Pick another.'),
      findsOneWidget,
    );
  });

  testWidgets('shows Main badge for the primary bank account in the menu',
      (tester) async {
    await _pumpField(
      tester,
      accounts: [
        _account('Cash', AccountType.cash),
        _account('City Bank', AccountType.bank, isPrimary: true),
      ],
      selectedName: null,
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();

    expect(find.text('Main'), findsOneWidget);
  });

  testWidgets('excludes the excluded account name from items', (tester) async {
    await _pumpField(
      tester,
      accounts: [
        _account('Cash', AccountType.cash),
        _account('City Bank', AccountType.bank),
      ],
      selectedName: 'Cash',
      excludeAccountName: 'City Bank',
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();

    expect(find.text('Cash'), findsWidgets);
    expect(find.text('City Bank'), findsNothing);
  });

  testWidgets(
      'renders cleanly without throwing when selectedName equals '
      'excludeAccountName', (tester) async {
    await _pumpField(
      tester,
      accounts: [
        _account('Cash', AccountType.cash),
        _account('City Bank', AccountType.bank),
      ],
      selectedName: 'City Bank',
      excludeAccountName: 'City Bank',
      showArchivedWarning: true,
    );

    expect(tester.takeException(), isNull);
    expect(
      find.text('This account is no longer available. Pick another.'),
      findsNothing,
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();

    expect(find.text('Cash'), findsWidgets);
    expect(find.text('City Bank'), findsNothing);
  });
}
