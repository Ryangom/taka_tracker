import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taka_tracker/app/theme.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/more/assumptions_screen.dart';
import 'package:taka_tracker/presentation/screens/more/backup_export_screen.dart';
import 'package:taka_tracker/presentation/screens/more/more_screen.dart';
import 'package:taka_tracker/presentation/screens/more/settings_screen.dart';
import 'package:taka_tracker/presentation/screens/more/sync_status_screen.dart';
import 'package:taka_tracker/presentation/screens/reports/reports_screen.dart';
import 'package:taka_tracker/presentation/widgets/app_icons.dart';

const Size _compactPhoneSize = Size(320, 640);
const Size _tabletSize = Size(960, 1200);

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

class _FixedMonthNotifier extends SelectedMonthNotifier {
  _FixedMonthNotifier(this._initial);

  final DateTime _initial;

  @override
  DateTime build() => DateTime(_initial.year, _initial.month, 1);
}

Widget _wrapReports() {
  final settings = AppSettings(
    trackingStartDate: DateTime.utc(2026, 1, 1),
    firstMonthShown: DateTime.utc(2026, 1, 1),
  );
  const accounts = <AccountView>[
    AccountView(
      id: 'a-cash',
      name: 'Cash',
      type: AccountType.cash,
      openingBalance: 5000000,
    ),
  ];
  final loans = <LoanView>[
    LoanView(
      id: 'l-home',
      name: 'Home Loan',
      monthlyEmi: 1000000,
      firstDueDate: DateTime.utc(2026, 11, 5),
      installmentsRemainingAtStart: 12,
    ),
  ];
  final savings = <SavingsGoalView>[
    SavingsGoalView(
      id: 's-ef',
      name: 'Emergency Fund',
      target: 10000000,
      openingSaved: 1000000,
      targetDate: DateTime.utc(2027, 12, 31),
    ),
  ];
  const categories = <CategoryView>[
    CategoryView(
      id: 'c-food',
      name: 'Food & Groceries',
      kind: CategoryKind.expense,
      iconKey: 'restaurant',
      colorValue: 0xFF1E8E5A,
      sortOrder: 0,
      isSystem: true,
    ),
  ];
  final txns = <TxnView>[
    TxnView(
      id: 't-inc',
      date: DateTime.utc(2026, 11, 1),
      type: TransactionType.income,
      category: 'Salary',
      accountFrom: 'Cash',
      amount: 10000000,
      description: 'Monthly Salary',
    ),
    TxnView(
      id: 't-exp',
      date: DateTime.utc(2026, 11, 5),
      type: TransactionType.expense,
      category: 'Food & Groceries',
      accountFrom: 'Cash',
      amount: 2500000,
      description: 'Groceries',
    ),
    TxnView(
      id: 't-emi',
      date: DateTime.utc(2026, 11, 10),
      type: TransactionType.debtPayment,
      category: 'EMI',
      accountFrom: 'Cash',
      amount: 1000000,
      linkedTo: 'Home Loan',
      description: 'EMI',
    ),
    TxnView(
      id: 't-save',
      date: DateTime.utc(2026, 11, 12),
      type: TransactionType.savingsDeposit,
      category: 'Savings',
      accountFrom: 'Cash',
      amount: 2000000,
      linkedTo: 'Emergency Fund',
      description: 'Savings',
    ),
  ];

  return ProviderScope(
    overrides: [
      selectedMonthProvider.overrideWith(
        () => _FixedMonthNotifier(DateTime(2026, 11, 1)),
      ),
      txnViewsProvider.overrideWith((ref) => Stream.value(txns)),
      accountViewsProvider.overrideWith((ref) => Stream.value(accounts)),
      loanViewsProvider.overrideWith((ref) => Stream.value(loans)),
      savingsViewsProvider.overrideWith((ref) => Stream.value(savings)),
      categoryViewsProvider.overrideWith((ref) => Stream.value(categories)),
      appSettingsProvider.overrideWith((ref) async => settings),
    ],
    child: MaterialApp(
      theme: lightTheme(),
      home: const ReportsScreen(),
    ),
  );
}

Widget _wrapDbScreen(
  AppDatabase db,
  Widget screen, {
  User? user,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      currentUserProvider.overrideWithValue(user),
    ],
    child: MaterialApp(
      theme: lightTheme(),
      home: screen,
    ),
  );
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
}

void main() {
  group('ReportsScreen responsive layout', () {
    testWidgets('renders cleanly at 320x640 compact phone with zero overflow', (
      tester,
    ) async {
      _setViewport(tester, _compactPhoneSize);
      await tester.pumpWidget(_wrapReports());
      await tester.pumpAndSettle();

      expect(find.text('Monthly Statement'), findsOneWidget);
      expect(find.byIcon(Icons.south_west_rounded), findsOneWidget);
      expect(find.byIcon(Icons.north_east_rounded), findsOneWidget);
      expect(find.byIcon(Icons.event_repeat_rounded), findsOneWidget);
      expect(find.byIcon(Icons.account_balance_wallet_outlined), findsOneWidget);
      expect(find.byIcon(Icons.savings_outlined), findsOneWidget);
      expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
      expect(find.byIcon(Icons.percent_rounded), findsOneWidget);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Net Worth Trend'),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('Cash Flow Trend'), findsOneWidget);
      expect(find.text('Expense Breakdown'), findsOneWidget);
      expect(find.text('Net Worth Trend'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('uses 2-column grid at 960x1200 tablet with zero overflow', (
      tester,
    ) async {
      _setViewport(tester, _tabletSize);
      await tester.pumpWidget(_wrapReports());
      await tester.pumpAndSettle();

      final statementPos = tester.getTopLeft(find.text('Monthly Statement'));
      final cashFlowPos = tester.getTopLeft(find.text('Cash Flow Trend'));

      // Side-by-side in the 2-column ResponsiveGrid.
      expect(cashFlowPos.dx, greaterThan(statementPos.dx));
      expect((cashFlowPos.dy - statementPos.dy).abs(), lessThan(8));
      expect(find.text('Expense Breakdown'), findsOneWidget);
      expect(find.text('Net Worth Trend'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('MoreScreen responsive layout', () {
    const longUser = User(
      id: 'u-1',
      appMetadata: <String, dynamic>{},
      userMetadata: <String, dynamic>{
        'full_name': 'Mohammad Abdullah Al-Mamun',
      },
      aud: 'authenticated',
      email: 'very.long.email.address.for.responsive.check@example.com',
      createdAt: '2026-01-01T00:00:00Z',
    );

    for (final entry in <String, Size>{
      '320x640 compact phone': _compactPhoneSize,
      '960x1200 tablet': _tabletSize,
    }.entries) {
      testWidgets('renders cleanly at ${entry.key} with long email', (
        tester,
      ) async {
        _setViewport(tester, entry.value);
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        await db.syncDao.enqueue(entity: 'transaction', entityId: 'tx-1');

        await tester.pumpWidget(
          _wrapDbScreen(db, const MoreScreen(), user: longUser),
        );
        await tester.pumpAndSettle();

        expect(find.text('Mohammad Abdullah Al-Mamun'), findsOneWidget);
        expect(find.text('Sign out'), findsOneWidget);
        expect(find.byType(TintedIconBadge), findsWidgets);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('Taka Tracker • Personal Finance (BDT)'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Taka Tracker • Personal Finance (BDT)'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('SettingsScreen responsive layout', () {
    for (final entry in <String, Size>{
      '320x640 compact phone': _compactPhoneSize,
      '960x1200 tablet': _tabletSize,
    }.entries) {
      testWidgets('renders cleanly at ${entry.key} with zero overflow', (
        tester,
      ) async {
        _setViewport(tester, entry.value);
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        await tester.pumpWidget(_wrapDbScreen(db, const SettingsScreen()));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.language_rounded), findsOneWidget);
        expect(find.byIcon(Icons.translate_rounded), findsOneWidget);
        expect(find.byIcon(Icons.format_list_numbered_rounded), findsOneWidget);
        expect(find.byIcon(Icons.pin_outlined), findsOneWidget);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('EMI Reminder Lead Days'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('EMI Reminder Lead Days'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Clear Local Cache & Re-sync'),
          200,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();
        expect(find.text('Clear Local Cache & Re-sync'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('SyncStatusScreen responsive layout', () {
    for (final entry in <String, Size>{
      '320x640 compact phone': _compactPhoneSize,
      '960x1200 tablet': _tabletSize,
    }.entries) {
      testWidgets('renders cleanly at ${entry.key} with zero overflow', (
        tester,
      ) async {
        _setViewport(tester, entry.value);
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        await db.syncDao.enqueue(entity: 'transaction', entityId: 'tx-1');
        await db.syncDao.enqueue(entity: 'account', entityId: 'acc-1');
        await db.recordSyncLog(
          result: 'conflict',
          rowsPushed: 4,
          rowsPulled: 7,
          conflicts: 1,
          message: 'Resolved 1 newer remote row cleanly.',
        );

        await tester.pumpWidget(_wrapDbScreen(db, const SyncStatusScreen()));
        await tester.pumpAndSettle();

        expect(find.text('2 changes waiting to sync'), findsOneWidget);
        expect(find.text('↑4 ↓7'), findsOneWidget);
        expect(find.text('1 conflict'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('AssumptionsScreen responsive layout', () {
    testWidgets('stacks cards cleanly at 320x640 compact phone', (
      tester,
    ) async {
      _setViewport(tester, _compactPhoneSize);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(_wrapDbScreen(db, const AssumptionsScreen()));
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Transfer Neutrality'),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();

      expect(find.text('Transfer Neutrality'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lays out 4 cards in 2 columns at 960x1200 tablet', (
      tester,
    ) async {
      _setViewport(tester, _tabletSize);
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(_wrapDbScreen(db, const AssumptionsScreen()));
      await tester.pumpAndSettle();

      final leftPos = tester.getTopLeft(find.text('Monthly EMIs'));
      final rightPos = tester.getTopLeft(
        find.text('Cycle Obligations vs Historical Expenses'),
      );

      expect(rightPos.dx, greaterThan(leftPos.dx));
      expect((rightPos.dy - leftPos.dy).abs(), lessThan(8));
      expect(find.text('Transfer Neutrality'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('BackupExportScreen responsive layout', () {
    for (final entry in <String, Size>{
      '320x640 compact phone': _compactPhoneSize,
      '960x1200 tablet': _tabletSize,
    }.entries) {
      testWidgets(
        'renders saved backup row cleanly at ${entry.key} without overflow',
        (tester) async {
          _setViewport(tester, entry.value);
          final db = AppDatabase.forTesting(NativeDatabase.memory());
          addTearDown(db.close);

          final tempDir =
              Directory.systemTemp.createTempSync('taka_resp_backup_');
          addTearDown(() {
            if (tempDir.existsSync()) {
              tempDir.deleteSync(recursive: true);
            }
          });
          const backupName = 'TakaTracker_Backup_2026-11-28.xlsx';
          File(p.join(tempDir.path, backupName))
              .writeAsBytesSync(const <int>[1, 2, 3, 4]);

          await tester.pumpWidget(
            _wrapDbScreen(
              db,
              BackupExportScreen(
                backupsDirectoryResolver: () async => tempDir,
              ),
            ),
          );
          await _pumpUntilFound(tester, find.text(backupName));
          await tester.pumpAndSettle();

          final scrollable = find.byType(Scrollable).first;
          await tester.scrollUntilVisible(
            find.text('Preview & Import'),
            200,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();

          final filenameRect = tester.getRect(find.text(backupName));
          final buttonRect = tester.getRect(find.text('Preview & Import'));
          if (entry.value == _compactPhoneSize) {
            // Stacked cleanly below filename on narrow phones.
            expect(buttonRect.top, greaterThanOrEqualTo(filenameRect.bottom));
          } else {
            // Placed to the right of filename on tablet.
            expect(buttonRect.left, greaterThan(filenameRect.left));
          }

          await tester.scrollUntilVisible(
            find.text('Share PDF'),
            200,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();

          expect(find.text('Share PDF'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
