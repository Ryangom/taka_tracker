import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/more/more_screen.dart';

void main() {
  group('Services hub (MoreScreen)', () {
    testWidgets(
      'displays Services title, Quick Actions, and filters features via search',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        String? navigatedTo;
        final router = GoRouter(
          initialLocation: '/more',
          routes: [
            GoRoute(
              path: '/more',
              builder: (context, state) => const ServicesScreen(),
            ),
            GoRoute(
              path: '/ious',
              builder: (context, state) {
                navigatedTo = '/ious';
                return const Scaffold(body: Text('IOUs Destination'));
              },
            ),
            GoRoute(
              path: '/backup',
              builder: (context, state) {
                navigatedTo = '/backup';
                return const Scaffold(body: Text('Backup Destination'));
              },
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              currentUserProvider.overrideWithValue(null),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Services'), findsOneWidget);
        expect(find.text('Quick Actions'), findsOneWidget);
        expect(find.text('Accounts'), findsOneWidget);
        expect(find.text('Pabo / Dibo'), findsOneWidget);
        expect(find.text('Activity Ledger'), findsOneWidget);

        // Search by keyword ('pdf') filters directly to Backup & Export.
        await tester.enterText(find.byType(TextField), 'pdf');
        await tester.pumpAndSettle();

        expect(find.text('Quick Actions'), findsNothing);
        expect(find.text('Backup & Export'), findsOneWidget);
        expect(find.text('Accounts'), findsNothing);

        // Non-matching query shows empty state and Clear search resets list.
        await tester.enterText(find.byType(TextField), 'zzzz-no-match');
        await tester.pumpAndSettle();

        expect(find.text('No matching services found'), findsOneWidget);
        await tester.tap(find.text('Clear search'));
        await tester.pumpAndSettle();

        expect(find.text('Quick Actions'), findsOneWidget);
        expect(find.text('Pabo / Dibo'), findsOneWidget);

        // Tapping a service card navigates directly.
        await tester.tap(find.text('Pabo / Dibo'));
        await tester.pumpAndSettle();

        expect(navigatedTo, '/ious');
        expect(find.text('IOUs Destination'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
