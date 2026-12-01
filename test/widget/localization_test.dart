import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/database/database.dart';
import 'package:taka_tracker/l10n/app_localizations.dart';
import 'package:taka_tracker/presentation/providers.dart';
import 'package:taka_tracker/presentation/screens/more/assumptions_screen.dart';
import 'package:taka_tracker/presentation/screens/more/settings_screen.dart';

void main() {
  Future<AppLocalizations> pumpForLocale(
    WidgetTester tester,
    Locale locale,
  ) async {
    late AppLocalizations captured;
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (BuildContext context) {
            captured = AppLocalizations.of(context);
            return Scaffold(
              body: Column(
                children: <Widget>[
                  Text(captured.appTitle),
                  Text(captured.navHome),
                  Text(captured.dashboardSafeToSpend),
                  Text(captured.settingsTitle),
                ],
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return captured;
  }

  group('AppLocalizations', () {
    test('supportedLocales contains English and Bangla', () {
      expect(
        AppLocalizations.supportedLocales,
        containsAll(<Locale>[const Locale('en'), const Locale('bn')]),
      );
    });

    testWidgets(
      'resolves English and Bangla strings cleanly and translates key labels',
      (WidgetTester tester) async {
        final AppLocalizations en = await pumpForLocale(
          tester,
          const Locale('en'),
        );
        expect(find.text('Taka Tracker'), findsOneWidget);
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Safe to Spend'), findsOneWidget);
        expect(find.text('Settings'), findsOneWidget);

        final AppLocalizations bn = await pumpForLocale(
          tester,
          const Locale('bn'),
        );
        expect(find.text('টাকা ট্র্যাকার'), findsOneWidget);
        expect(find.text('হোম'), findsOneWidget);
        expect(find.text('নিরাপদে খরচযোগ্য'), findsOneWidget);
        expect(find.text('সেটিংস'), findsOneWidget);

        // Navigation
        expect(en.navHome, 'Home');
        expect(en.navActivity, 'Activity');
        expect(en.navPlan, 'Plan');
        expect(en.navMore, 'Services');
        expect(bn.navHome, isNot(en.navHome));
        expect(bn.navActivity, isNot(en.navActivity));
        expect(bn.navPlan, isNot(en.navPlan));
        expect(bn.navMore, isNot(en.navMore));

        // Dashboard
        expect(en.dashboardNetPosition, 'Net Position');
        expect(en.dashboardSafeToSpend, 'Safe to Spend');
        expect(en.dashboardAssets, 'Assets');
        expect(en.dashboardLiabilities, 'Liabilities');
        expect(en.dashboardCashAndBank, 'Cash & Bank');
        expect(en.dashboardCardOwed, 'Credit Card Owed');
        expect(en.dashboardEmiOutstanding, 'EMI Outstanding');
        expect(en.dashboardSavings, 'Savings');
        expect(en.dashboardThisMonth, 'This Month');
        expect(en.dashboardActionRequired, 'Action Required');
        expect(en.dashboardRecentActivity, 'Recent Activity');
        expect(en.dashboardSeeAll, 'See all');
        expect(bn.dashboardNetPosition, isNot(en.dashboardNetPosition));
        expect(bn.dashboardSafeToSpend, isNot(en.dashboardSafeToSpend));
        expect(bn.dashboardAssets, isNot(en.dashboardAssets));
        expect(bn.dashboardLiabilities, isNot(en.dashboardLiabilities));
        expect(bn.dashboardCashAndBank, isNot(en.dashboardCashAndBank));
        expect(bn.dashboardCardOwed, isNot(en.dashboardCardOwed));
        expect(bn.dashboardEmiOutstanding, isNot(en.dashboardEmiOutstanding));
        expect(bn.dashboardSavings, isNot(en.dashboardSavings));
        expect(bn.dashboardThisMonth, isNot(en.dashboardThisMonth));
        expect(bn.dashboardActionRequired, isNot(en.dashboardActionRequired));
        expect(bn.dashboardRecentActivity, isNot(en.dashboardRecentActivity));
        expect(bn.dashboardSeeAll, isNot(en.dashboardSeeAll));

        // Quick Add & Actions
        expect(en.quickAddTitle, 'Quick Add');
        expect(en.quickAddEditTitle, 'Edit Transaction');
        expect(en.quickAddSave, 'Save');
        expect(en.quickAddUpdate, 'Update');
        expect(en.quickAddSaveAndAnother, 'Save & add another');
        expect(en.typeExpense, 'Expense');
        expect(en.typeIncome, 'Income');
        expect(en.typeTransfer, 'Transfer');
        expect(en.typeEmi, 'EMI');
        expect(en.typeSavings, 'Savings');
        expect(en.actionPay, 'Pay');
        expect(en.actionLog, 'Log');
        expect(en.actionSkip, 'Skip');
        expect(en.actionDeposit, 'Deposit');
        expect(en.actionWithdraw, 'Withdraw');
        expect(bn.quickAddTitle, isNot(en.quickAddTitle));
        expect(bn.quickAddEditTitle, isNot(en.quickAddEditTitle));
        expect(bn.quickAddSave, isNot(en.quickAddSave));
        expect(bn.quickAddUpdate, isNot(en.quickAddUpdate));
        expect(bn.quickAddSaveAndAnother, isNot(en.quickAddSaveAndAnother));
        expect(bn.typeExpense, isNot(en.typeExpense));
        expect(bn.typeIncome, isNot(en.typeIncome));
        expect(bn.typeTransfer, isNot(en.typeTransfer));
        expect(bn.typeEmi, isNot(en.typeEmi));
        expect(bn.typeSavings, isNot(en.typeSavings));
        expect(bn.actionPay, isNot(en.actionPay));
        expect(bn.actionLog, isNot(en.actionLog));
        expect(bn.actionSkip, isNot(en.actionSkip));
        expect(bn.actionDeposit, isNot(en.actionDeposit));
        expect(bn.actionWithdraw, isNot(en.actionWithdraw));

        // Plan & More
        expect(en.planTitle, 'Plan');
        expect(en.tabLoans, 'Loans');
        expect(en.tabSavings, 'Savings');
        expect(en.tabBudget, 'Budget');
        expect(en.moreTitle, 'Services');
        expect(en.moreAccounts, 'Accounts');
        expect(en.moreReports, 'Reports');
        expect(en.moreRecurring, 'Recurring Bills & Salary');
        expect(en.moreCategories, 'Categories');
        expect(en.moreSyncStatus, 'Sync Status');
        expect(en.moreBackupExport, 'Backup & Export');
        expect(en.moreChangePassword, 'Change Password');
        expect(en.moreSettings, 'Settings');
        expect(en.moreAssumptions, 'Assumptions');
        expect(en.moreSignOut, 'Sign Out');
        expect(bn.planTitle, isNot(en.planTitle));
        expect(bn.tabLoans, isNot(en.tabLoans));
        expect(bn.tabSavings, isNot(en.tabSavings));
        expect(bn.tabBudget, isNot(en.tabBudget));
        expect(bn.moreTitle, isNot(en.moreTitle));
        expect(bn.moreAccounts, isNot(en.moreAccounts));
        expect(bn.moreReports, isNot(en.moreReports));
        expect(bn.moreRecurring, isNot(en.moreRecurring));
        expect(bn.moreCategories, isNot(en.moreCategories));
        expect(bn.moreSyncStatus, isNot(en.moreSyncStatus));
        expect(bn.moreBackupExport, isNot(en.moreBackupExport));
        expect(bn.moreChangePassword, isNot(en.moreChangePassword));
        expect(bn.moreSettings, isNot(en.moreSettings));
        expect(bn.moreAssumptions, isNot(en.moreAssumptions));
        expect(bn.moreSignOut, isNot(en.moreSignOut));

        // Settings & Export
        expect(en.settingsTitle, 'Settings');
        expect(en.settingsAppearance, 'Appearance');
        expect(en.settingsLanguage, 'Language');
        expect(en.settingsFormatting, 'Formatting');
        expect(en.settingsPrivacySecurity, 'Privacy & Security');
        expect(en.settingsAppLock, 'App Lock');
        expect(en.settingsReminders, 'Reminders');
        expect(en.backupExportTitle, 'Backup & Export');
        expect(en.backupExportExcel, 'Export Excel (.xlsx)');
        expect(en.backupImportExcel, 'Import Excel (.xlsx)');
        expect(en.backupExportPdf, 'Monthly PDF Statement');
        expect(bn.settingsTitle, isNot(en.settingsTitle));
        expect(bn.settingsAppearance, isNot(en.settingsAppearance));
        expect(bn.settingsLanguage, isNot(en.settingsLanguage));
        expect(bn.settingsFormatting, isNot(en.settingsFormatting));
        expect(bn.settingsPrivacySecurity, isNot(en.settingsPrivacySecurity));
        expect(bn.settingsAppLock, isNot(en.settingsAppLock));
        expect(bn.settingsReminders, isNot(en.settingsReminders));
        expect(bn.backupExportTitle, isNot(en.backupExportTitle));
        expect(bn.backupExportExcel, isNot(en.backupExportExcel));
        expect(bn.backupImportExcel, isNot(en.backupImportExcel));
        expect(bn.backupExportPdf, isNot(en.backupExportPdf));

        // Status badges & empty states
        expect(en.statusCleared, 'Cleared');
        expect(en.statusOverdue, 'Overdue');
        expect(en.statusDueSoon, 'Due soon');
        expect(en.statusOnTrack, 'On track');
        expect(en.budgetStatusNone, '-');
        expect(en.budgetStatusOk, 'OK');
        expect(en.budgetStatusWatch, 'Watch');
        expect(en.budgetStatusOver, 'Over');
        expect(bn.statusCleared, isNot(en.statusCleared));
        expect(bn.statusOverdue, isNot(en.statusOverdue));
        expect(bn.statusDueSoon, isNot(en.statusDueSoon));
        expect(bn.statusOnTrack, isNot(en.statusOnTrack));
        expect(bn.budgetStatusNone, '-');
        expect(bn.budgetStatusOk, isNot(en.budgetStatusOk));
        expect(bn.budgetStatusWatch, isNot(en.budgetStatusWatch));
        expect(bn.budgetStatusOver, isNot(en.budgetStatusOver));
        expect(bn.transactionsEmpty, isNot(en.transactionsEmpty));
        expect(bn.assumptionEmiMonthly, isNot(en.assumptionEmiMonthly));
        expect(bn.assumptionTotalExpenses, isNot(en.assumptionTotalExpenses));

        // Account ledger & reconciliation
        expect(en.accountNotFound, 'Account not found');
        expect(en.accountNotFoundMessage, 'It may have been deleted.');
        expect(en.accountHistoryTitle(3), 'History (3)');
        expect(en.accountRestored('Cash'), 'Restored Cash.');
        expect(en.accountBalanceMatches, 'Balance already matches — no change.');
        expect(en.accountReconciledSyncing, 'Balance reconciled & syncing');
        expect(en.accountReconcileTitle, 'Reconcile balance');
        expect(en.accountReconcileAmountOwed, 'Current amount owed (৳)');
        expect(en.accountReconcileActualBalance, 'Actual balance');
        expect(en.accountReconcileCurrent('৳1,000'), 'Current: ৳1,000');
        expect(
          en.accountReconcileOwedHelper,
          'Enter what the statement says you owe (0 or more)',
        );
        expect(en.accountReconcileZeroHelper, 'You can also enter 0');
        expect(en.accountReconcileInvalidAmount, 'Enter a valid amount.');
        expect(
          en.accountReconcileNegativeOwed,
          'Enter 0 or a positive amount owed.',
        );
        expect(bn.accountNotFound, isNot(en.accountNotFound));
        expect(bn.accountNotFoundMessage, isNot(en.accountNotFoundMessage));
        expect(bn.accountHistoryTitle(3), isNot(en.accountHistoryTitle(3)));
        expect(bn.accountRestored('Cash'), isNot(en.accountRestored('Cash')));
        expect(bn.accountBalanceMatches, isNot(en.accountBalanceMatches));
        expect(bn.accountReconciledSyncing, isNot(en.accountReconciledSyncing));
        expect(bn.accountReconcileTitle, isNot(en.accountReconcileTitle));
        expect(
          bn.accountReconcileAmountOwed,
          isNot(en.accountReconcileAmountOwed),
        );
        expect(
          bn.accountReconcileActualBalance,
          isNot(en.accountReconcileActualBalance),
        );
        expect(
          bn.accountReconcileCurrent('৳1,000'),
          isNot(en.accountReconcileCurrent('৳1,000')),
        );
        expect(
          bn.accountReconcileOwedHelper,
          isNot(en.accountReconcileOwedHelper),
        );
        expect(
          bn.accountReconcileZeroHelper,
          isNot(en.accountReconcileZeroHelper),
        );
        expect(
          bn.accountReconcileInvalidAmount,
          isNot(en.accountReconcileInvalidAmount),
        );
        expect(
          bn.accountReconcileNegativeOwed,
          isNot(en.accountReconcileNegativeOwed),
        );

        // Assumptions
        expect(
          en.assumptionsIntro('1 Jan 2026'),
          'Every figure is derived deterministically from your accounts, loans, '
          'goals, and transactions. Active tracking start date: 1 Jan 2026.',
        );
        expect(en.assumptionsEmiTitle, 'Monthly EMIs');
        expect(
          en.assumptionsCycleTitle,
          'Cycle Obligations vs Historical Expenses',
        );
        expect(
          en.assumptionsTrackingTitle,
          'Tracking Start Date & Opening Balances',
        );
        expect(en.assumptionsTransferTitle, 'Transfer Neutrality');
        expect(en.assumptionsEmiBody, contains('an EMI amount'));
        expect(
          bn.assumptionsIntro('১ জানুয়ারি ২০২৬'),
          isNot(en.assumptionsIntro('1 Jan 2026')),
        );
        expect(bn.assumptionsEmiTitle, isNot(en.assumptionsEmiTitle));
        expect(bn.assumptionsEmiBody, isNot(en.assumptionsEmiBody));
        expect(bn.assumptionsCycleTitle, isNot(en.assumptionsCycleTitle));
        expect(bn.assumptionsCycleBody, isNot(en.assumptionsCycleBody));
        expect(bn.assumptionsTrackingTitle, isNot(en.assumptionsTrackingTitle));
        expect(bn.assumptionsTrackingBody, isNot(en.assumptionsTrackingBody));
        expect(bn.assumptionsTransferTitle, isNot(en.assumptionsTransferTitle));
        expect(bn.assumptionsTransferBody, isNot(en.assumptionsTransferBody));
      },
    );

    testWidgets(
      'AssumptionsScreen localizes copy and contains no seeded sample names',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1200, 2600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        Future<void> pumpScreen(Locale locale) async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [databaseProvider.overrideWithValue(db)],
              child: MaterialApp(
                locale: locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: const AssumptionsScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await pumpScreen(const Locale('en'));
        expect(find.text('Monthly EMIs'), findsOneWidget);
        expect(find.textContaining('Meghna'), findsNothing);
        expect(find.textContaining('bKash'), findsNothing);

        await pumpScreen(const Locale('bn'));
        expect(find.text('মাসিক ইএমআই'), findsOneWidget);
        expect(find.text('Monthly EMIs'), findsNothing);
        expect(find.textContaining('Meghna'), findsNothing);
        expect(find.textContaining('bKash'), findsNothing);
      },
    );

    testWidgets(
      'switching language in SettingsScreen updates UI live between English and Bangla',
      (WidgetTester tester) async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final localeCode = ref.watch(localeCodeProvider);
                return MaterialApp(
                  locale: Locale(localeCode),
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  home: const SettingsScreen(),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Starts in English
        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Theme Mode'), findsOneWidget);
        expect(find.text('Display Language'), findsOneWidget);
        expect(find.text('Number Grouping'), findsOneWidget);

        // Switch to Bangla
        await tester.tap(find.text('বাংলা'));
        await tester.pumpAndSettle();

        expect(await db.settingsDao.get('localeCode'), 'bn');
        expect(await db.settingsDao.get('banglaDigits'), '1');
        expect(find.text('সেটিংস'), findsOneWidget);
        expect(find.text('থিম মোড'), findsOneWidget);
        expect(find.text('প্রদর্শনের ভাষা'), findsOneWidget);
        expect(find.text('সংখ্যা বিন্যাস'), findsOneWidget);
        expect(find.text('Theme Mode'), findsNothing);
        expect(find.text('Display Language'), findsNothing);

        // Switch back to English
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();

        expect(await db.settingsDao.get('localeCode'), 'en');
        expect(await db.settingsDao.get('banglaDigits'), '0');
        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Theme Mode'), findsOneWidget);
        expect(find.text('Display Language'), findsOneWidget);
      },
    );
  });
}
