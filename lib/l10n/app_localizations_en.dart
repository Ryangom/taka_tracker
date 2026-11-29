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
  String get navMore => 'Services';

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
  String get moreTitle => 'Services';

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

  @override
  String get paboDiboTitle => 'Pabo / Dibo';

  @override
  String get paboDiboSubtitle => 'Track money given & borrowed (IOUs)';

  @override
  String get tabPaboDibo => 'Pabo/Dibo';

  @override
  String get paboLabel => 'Pabo (Owed to Me)';

  @override
  String get diboLabel => 'Dibo (I Owe)';

  @override
  String get totalPabo => 'Total Pabo';

  @override
  String get totalDibo => 'Total Dibo';

  @override
  String get iouNet => 'Net';

  @override
  String get iouMarkPaid => 'Mark Paid';

  @override
  String get iouMarkUnpaid => 'Mark Unpaid';

  @override
  String get iouPaid => 'Paid';

  @override
  String get iouUnpaid => 'Unpaid';

  @override
  String get iouGivenOn => 'Given';

  @override
  String get iouTakenOn => 'Taken';

  @override
  String get iouPaidOn => 'Paid on';

  @override
  String get iouAddEntry => 'Add Pabo / Dibo';

  @override
  String get iouEmptyTitle => 'No Pabo or Dibo entries';

  @override
  String get iouEmptyMessage => 'Track who you gave money to or borrowed from.';

  @override
  String get settingsBanglaDigits => 'Bangla Digits (০১২৩৪৫৬৭৮৯)';

  @override
  String get settingsBanglaDigitsSubtitle =>
      'Display currency numbers using Bengali numerals';

  @override
  String get settingsAccountsSection => 'Accounts';

  @override
  String get settingsProfileSection => 'Profile';

  @override
  String get settingsDataToolsSection => 'Data Tools';

  @override
  String get moreFinanceSection => 'Finance';

  @override
  String get moreSyncDataSection => 'Sync & Data';

  @override
  String get moreSecuritySection => 'Security & Preferences';

  @override
  String get moreSetupWizard => 'Setup Wizard';

  @override
  String get moreSetupWizardSubtitle => 'Re-run accounts & preferences setup';

  @override
  String get localOnlyModeTitle => 'Local-Only Mode';

  @override
  String get localOnlyModeSubtitle =>
      'Stored on this device • Sign in anytime to sync';

  @override
  String get signInToSync => 'Sign In';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get continueOffline => 'Continue Offline (Local Only)';

  @override
  String get reportsTitle => 'Reports';

  @override
  String get reportsMonthlyStatement => 'Monthly Statement';

  @override
  String get reportsCashFlowTrend => 'Cash Flow Trend';

  @override
  String get reportsExpenseBreakdown => 'Expense Breakdown';

  @override
  String get reportsNetWorthTrend => 'Net Worth Trend';

  @override
  String get accountsArchivedSection => 'Archived Accounts';

  @override
  String get accountsIncludeInNetWorth => 'Include in Net Worth';

  @override
  String get accountsRestore => 'Restore';

  @override
  String get backupImportFromDevice => 'Import .xlsx from Device';

  @override
  String get backupImportCsv => 'Import Bank / bKash CSV';

  @override
  String get servicesSearchHint => 'Search features & services...';

  @override
  String get servicesQuickActionsSection => 'Quick Actions';

  @override
  String get servicesEmptySearch => 'No matching services found';

  @override
  String get servicesClearSearch => 'Clear search';

  @override
  String get servicesTransactions => 'Activity Ledger';

  @override
  String get servicesTransactionsSubtitle => 'Search & filter all transactions';
}
