import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/presentation/screens/more/change_password_screen.dart';

void main() {
  testWidgets('ChangePasswordScreen validates passwords and shows strength',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ChangePasswordScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Change Password'), findsOneWidget);
    expect(find.text('Current Password'), findsOneWidget);
    expect(find.text('New Password'), findsOneWidget);
    expect(find.text('Confirm New Password'), findsOneWidget);
    expect(find.text('Sign out other devices'), findsOneWidget);

    // Submit empty form.
    final updateButton = find.widgetWithText(FilledButton, 'Update Password');
    await tester.ensureVisible(updateButton);
    await tester.tap(updateButton);
    await tester.pumpAndSettle();

    expect(find.text('Enter your current password.'), findsOneWidget);
    expect(
      find.text('New password must be at least 6 characters.'),
      findsOneWidget,
    );

    // Enter matching current and new password -> rejected as unchanged.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Current Password'),
      'Secret123!',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'New Password'),
      'Secret123!',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm New Password'),
      'Different123!',
    );
    await tester.pumpAndSettle();

    // Strength meter shows Strong for mixed-case + digits + symbol >= 10 chars.
    expect(find.text('Strong'), findsOneWidget);

    await tester.ensureVisible(updateButton);
    await tester.tap(updateButton);
    await tester.pumpAndSettle();

    expect(
      find.text('New password must be different from current password.'),
      findsOneWidget,
    );
    expect(find.text('Passwords do not match.'), findsOneWidget);
  });
}
