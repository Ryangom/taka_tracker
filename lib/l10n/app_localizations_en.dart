// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Taka Tracker';

  @override
  String get navHome => 'Home';

  @override
  String get navActivity => 'Activity';

  @override
  String get navPlan => 'Plan';

  @override
  String get navMore => 'More';

  @override
  String get dashboardNetPosition => 'Net Position';

  @override
  String get dashboardSafeToSpend => 'Safe to Spend';

  @override
  String get dashboardAssets => 'Assets';

  @override
  String get dashboardLiabilities => 'Liabilities';

  @override
  String get dashboardCashAndBank => 'Cash & Bank';

  @override
  String get dashboardCardOwed => 'Credit Card Owed';

  @override
  String get dashboardEmiOutstanding => 'EMI Outstanding';

  @override
  String get dashboardSavings => 'Savings';

  @override
  String get dashboardThisMonth => 'This Month';

  @override
  String get dashboardActionRequired => 'Action Required';

  @override
  String get dashboardRecentActivity => 'Recent Activity';

  @override
  String get dashboardSeeAll => 'See all';

  @override
  String get quickAddTitle => 'Quick Add';

  @override
  String get quickAddEditTitle => 'Edit Transaction';

  @override
  String get quickAddSave => 'Save';

  @override
  String get quickAddUpdate => 'Update';

  @override
  String get quickAddSaveAndAnother => 'Save & add another';

  @override
  String get typeExpense => 'Expense';

  @override
  String get typeIncome => 'Income';

  @override
  String get typeTransfer => 'Transfer';

  @override
  String get typeEmi => 'EMI';

  @override
  String get typeSavings => 'Savings';

  @override
  String get actionPay => 'Pay';

  @override
  String get actionLog => 'Log';

  @override
  String get actionSkip => 'Skip';

  @override
  String get actionDeposit => 'Deposit';

  @override
  String get actionWithdraw => 'Withdraw';

  @override
  String get planTitle => 'Plan';

  @override
  String get tabLoans => 'Loans';

  @override
  String get tabSavings => 'Savings';

  @override
  String get tabBudget => 'Budget';

  @override
  String get moreTitle => 'More';

  @override
  String get moreAccounts => 'Accounts';

  @override
  String get moreReports => 'Reports';

  @override
  String get moreRecurring => 'Recurring Bills & Salary';

  @override
  String get moreCategories => 'Categories';

  @override
  String get moreSyncStatus => 'Sync Status';

  @override
  String get moreBackupExport => 'Backup & Export';

  @override
  String get moreChangePassword => 'Change Password';

  @override
  String get moreSettings => 'Settings';

  @override
  String get moreAssumptions => 'Assumptions';

  @override
  String get moreSignOut => 'Sign Out';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsFormatting => 'Formatting';

  @override
  String get settingsPrivacySecurity => 'Privacy & Security';

  @override
  String get settingsAppLock => 'App Lock';

  @override
  String get settingsReminders => 'Reminders';

  @override
  String get backupExportTitle => 'Backup & Export';

  @override
  String get backupExportExcel => 'Export Excel (.xlsx)';

  @override
  String get backupImportExcel => 'Import Excel (.xlsx)';

  @override
  String get backupExportPdf => 'Monthly PDF Statement';

  @override
  String get transactionsEmpty => 'No transactions yet. Tap + to add one.';

  @override
  String get emptyLoans => 'No active loans or EMIs.';

  @override
  String get emptySavings => 'No savings goals yet.';

  @override
  String get emptyBudgets => 'No budgets set for this month.';

  @override
  String get emptyRecurring => 'No recurring bills or salary rules yet.';

  @override
  String get syncWiredInPhase4 => 'Sync wired up in Phase 4';

  @override
  String get statusCleared => 'Cleared';

  @override
  String get statusOverdue => 'Overdue';

  @override
  String get statusDueSoon => 'Due soon';

  @override
  String get statusDueToday => 'Due today';

  @override
  String get statusOnTrack => 'On track';

  @override
  String get statusActive => 'Active';

  @override
  String get statusPaused => 'Paused';

  @override
  String get statusSynced => 'Synced';

  @override
  String get statusOffline => 'Offline';

  @override
  String get budgetStatusNone => '-';

  @override
  String get budgetStatusOk => 'OK';

  @override
  String get budgetStatusWatch => 'Watch';

  @override
  String get budgetStatusOver => 'Over';

  @override
  String get assumptionEmiMonthly =>
      'Both ৳8,000 (Meghna) and ৳4,920 (bKash) are monthly EMIs. If bKash ৳4,920 is actually the total over 3 months, change the bKash EMI to ৳1,640.';

  @override
  String get assumptionTotalExpenses =>
      'The original Excel file\'s \'Total Expenses\' ৳31,132 = what falls due next cycle, not historical spending.';

  @override
  String get exitPrompt => 'Press back again to exit';

  @override
  String get mainBankAccount => 'Main Bank Account';

  @override
  String get mainBankNotSet => 'Not set';

  @override
  String get mainBadge => 'Main';
}
