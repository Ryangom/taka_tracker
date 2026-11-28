import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/more/assumptions_screen.dart';
import 'package:taka_tracker/presentation/screens/more/more_screen.dart';
import 'package:taka_tracker/presentation/screens/more/settings_screen.dart';
import 'package:taka_tracker/presentation/screens/more/sync_status_screen.dart';

Widget _wrapScreen(AppDatabase db, Widget screen) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      currentUserProvider.overrideWithValue(null),
    ],
    child: MaterialApp(home: screen),
  );
}

Widget _wrapWithRouter(AppDatabase db, GoRouter router) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      currentUserProvider.overrideWithValue(null),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  group('SettingsScreen', () {
    testWidgets(
      'switching Theme & Number Grouping persists to SettingsDao and updates MoneyText preview',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        await tester.pumpWidget(_wrapScreen(db, const SettingsScreen()));
        await tester.pumpAndSettle();

        // Initial preview uses South-Asian grouping (en_IN).
        expect(find.text('৳10,00,000'), findsOneWidget);

        // Switch theme to Dark.
        await tester.tap(find.text('Dark'));
        await tester.pumpAndSettle();
        expect(await db.settingsDao.get('themeMode'), 'dark');

        // Switch number grouping to Western (en_US) and verify live preview updates.
        await tester.tap(find.text('Western'));
        await tester.pumpAndSettle();
        expect(await db.settingsDao.get('numberGrouping'), 'en_US');
        expect(find.text('৳1,000,000'), findsOneWidget);
        expect(find.text('৳10,00,000'), findsNothing);
      },
    );
  });

  group('SyncStatusScreen', () {
    testWidgets('renders pending outbox count badge and sync log entries',
        (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await db.syncDao.enqueue(entity: 'transaction', entityId: 'tx-1');
      await db.syncDao.enqueue(entity: 'account', entityId: 'acc-1');
      await db.recordSyncLog(
        result: 'ok',
        rowsPushed: 3,
        rowsPulled: 5,
        conflicts: 0,
        message: 'Pushed 3, pulled 5 cleanly.',
      );
      await db.recordSyncLog(
        result: 'conflict',
        rowsPushed: 1,
        rowsPulled: 2,
        conflicts: 1,
        message: 'Resolved 1 newer remote row.',
      );

      await tester.pumpWidget(_wrapScreen(db, const SyncStatusScreen()));
      await tester.pumpAndSettle();

      expect(find.text('2 changes waiting to sync'), findsOneWidget);
      expect(find.text('Sync Now'), findsOneWidget);
      expect(find.text('↑3 ↓5'), findsOneWidget);
      expect(find.text('↑1 ↓2'), findsOneWidget);
      expect(find.text('1 conflict'), findsOneWidget);
    });
  });

  group('AssumptionsScreen', () {
    testWidgets('renders all 4 assumptions and navigation buttons',
        (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      String? navigatedTo;
      final router = GoRouter(
        initialLocation: '/assumptions',
        routes: [
          GoRoute(
            path: '/assumptions',
            builder: (context, state) => const AssumptionsScreen(),
          ),
          GoRoute(
            path: '/loans',
            builder: (context, state) {
              navigatedTo = '/loans';
              return const Scaffold(body: Text('Loans Route'));
            },
          ),
          GoRoute(
            path: '/accounts',
            builder: (context, state) {
              navigatedTo = '/accounts';
              return const Scaffold(body: Text('Accounts Route'));
            },
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) {
              navigatedTo = '/settings';
              return const Scaffold(body: Text('Settings Route'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(_wrapWithRouter(db, router));
      await tester.pumpAndSettle();

      expect(find.text('Monthly EMIs'), findsOneWidget);
      expect(
        find.text('Cycle Obligations vs Historical Expenses'),
        findsOneWidget,
      );
      expect(find.text('Edit Loans'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Transfer Neutrality'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Tracking Start Date & Opening Balances'),
        findsOneWidget,
      );
      expect(find.text('Transfer Neutrality'), findsOneWidget);
      expect(find.text('Edit Accounts'), findsOneWidget);
      expect(find.text('Change Start Date'), findsOneWidget);

      await tester.tap(find.text('Change Start Date'));
      await tester.pumpAndSettle();
      expect(navigatedTo, '/settings');
    });
  });

  group('MoreScreen', () {
    testWidgets(
      'renders all 3 sections, shows pending badge when outbox > 0, and has zero TODO snackbars',
      (tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        await db.syncDao.enqueue(entity: 'transaction', entityId: 'tx-1');
        await db.syncDao.enqueue(entity: 'transaction', entityId: 'tx-2');
        await db.syncDao.enqueue(entity: 'budget', entityId: 'b-1');

        final router = GoRouter(
          initialLocation: '/more',
          routes: [
            GoRoute(
              path: '/more',
              builder: (context, state) => const MoreScreen(),
            ),
            GoRoute(
              path: '/sync',
              builder: (context, state) => const SyncStatusScreen(),
            ),
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
            GoRoute(
              path: '/assumptions',
              builder: (context, state) => const AssumptionsScreen(),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(_wrapWithRouter(db, router));
        await tester.pumpAndSettle();

        expect(find.text('Finance'), findsOneWidget);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Sync & Data'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();

        expect(find.text('Sync & Data'), findsOneWidget);
        expect(find.text('Sync Status & Log'), findsOneWidget);
        expect(find.text('3 pending'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Security & Preferences'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();

        expect(find.text('Security & Preferences'), findsOneWidget);
        expect(find.text('Settings'), findsOneWidget);

        // Tap Settings -> navigates directly to SettingsScreen with no TODO snackbar.
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();

        expect(find.text('Theme Mode'), findsOneWidget);
        expect(find.textContaining('Phase 4'), findsNothing);
      },
    );
  });
}
