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

  @override
  String get actionAdd => 'Add';

  @override
  String get actionEdit => 'Edit';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionDuplicate => 'Duplicate';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionClear => 'Clear';

  @override
  String get actionSearch => 'Search';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionUndo => 'Undo';

  @override
  String get actionBack => 'Back';

  @override
  String get actionNext => 'Next';

  @override
  String get actionClose => 'Close';

  @override
  String get actionConfirm => 'Confirm';

  @override
  String get actionMoreInfo => 'More info';

  @override
  String get actionGotIt => 'Got it';

  @override
  String get labelAll => 'All';

  @override
  String get labelAllStatus => 'All Status';

  @override
  String get labelToday => 'Today';

  @override
  String get labelYesterday => 'Yesterday';

  @override
  String get labelOf => 'of';

  @override
  String get labelIn => 'In';

  @override
  String get labelOut => 'Out';

  @override
  String get labelNone => 'None';

  @override
  String get labelSyncNow => 'Sync Now';

  @override
  String get labelSyncing => 'Syncing…';

  @override
  String get labelSyncFailed => 'Sync failed';

  @override
  String get labelSignedOut => 'Signed out';

  @override
  String get labelNotSignedIn => 'Not signed in';

  @override
  String get homeShowBalances => 'Show balances';

  @override
  String get homeHideBalances => 'Hide balances';

  @override
  String get homeSyncTooltip => 'Sync with Supabase';

  @override
  String get homePayEmi => 'Pay EMI';

  @override
  String get homeExpenses => 'Expenses';

  @override
  String get homeDebtPaid => 'Debt Paid';

  @override
  String get homeNetCashFlow => 'Net cash flow:';

  @override
  String homeSavedPct(int pct) {
    return 'Saved $pct%';
  }

  @override
  String get homeBudgetWatchSubtitle => 'Budget watch — 80% or more used';

  @override
  String get txnSearchHint => 'Search description, category, notes…';

  @override
  String get txnNoTransactions => 'No transactions';

  @override
  String get txnNoTransactionsHint =>
      'Tap + to add one, or adjust your filters.';

  @override
  String get txnAccountFilter => 'Account';

  @override
  String get txnCategoryFilter => 'Category';

  @override
  String get txnAllAccounts => 'All accounts';

  @override
  String get txnAllCategories => 'All categories';

  @override
  String get txnSavingsPlus => 'Savings +';

  @override
  String get txnSavingsMinus => 'Savings -';

  @override
  String get txnDeleted => 'Transaction deleted';

  @override
  String get quickAddFromAccount => 'From account';

  @override
  String get quickAddToAccount => 'To account';

  @override
  String get quickAddAmount => 'Amount';

  @override
  String get quickAddCategory => 'Category';

  @override
  String get quickAddLoan => 'Loan';

  @override
  String get quickAddSavingsGoal => 'Savings goal';

  @override
  String get quickAddDescriptionOptional => 'Description (optional)';

  @override
  String get quickAddDescriptionHint => 'Lunch, rickshaw, salary…';

  @override
  String get quickAddNotes => 'Notes';

  @override
  String get quickAddAmountError => 'Enter an amount greater than zero.';

  @override
  String get quickAddSavedSyncing => 'Saved & syncing to Supabase';

  @override
  String get planAddLoan => 'Add Loan';

  @override
  String get planAddGoal => 'Add Goal';

  @override
  String get planAddBudgetLine => 'Add Budget Line';

  @override
  String get loansTitle => 'Loans & EMIs';

  @override
  String get loansEmptyTitle => 'No loans';

  @override
  String get loansEmptyMessage => 'Add a loan to track EMIs and payoff.';

  @override
  String loansPaidProgress(int paid, int total) {
    return 'Paid $paid/$total';
  }

  @override
  String get savingsTitle => 'Savings Goals';

  @override
  String get savingsEmptyTitle => 'No goals';

  @override
  String get savingsEmptyMessage => 'Add a savings goal to start tracking.';

  @override
  String get savingsGoalReached => 'Goal reached 🎉';

  @override
  String get budgetEmptyTitle => 'No budget lines';

  @override
  String get budgetEmptyMessage => 'Add a category budget to start tracking.';

  @override
  String get budgetLoadStandard => 'Load Standard BDT Categories';

  @override
  String get budgetLoadedStandard => 'Loaded standard BDT budget categories';

  @override
  String get budgetSpent => 'Spent';

  @override
  String get budgetRemaining => 'Remaining';

  @override
  String get budgetOverBy => 'Over by ';

  @override
  String get budgetLeft => 'Left: ';

  @override
  String get budgetTransactions => 'Transactions';

  @override
  String get budgetEditTooltip => 'Edit budget';

  @override
  String get iouSearchHint => 'Search person or notes…';

  @override
  String get iouCloseSearch => 'Close search';

  @override
  String get iouNoMatchTitle => 'No matching entries';

  @override
  String get iouNoMatchMessage =>
      'Try switching your Pabo / Dibo or status filter.';

  @override
  String get iouResetFilters => 'Reset Filters';

  @override
  String get iouSummaryTitle => 'Pabo / Dibo Summary';

  @override
  String get iouOwedToMe => 'Owed to Me';

  @override
  String get iouIOwe => 'I Owe';

  @override
  String get iouNetFormula => 'Net (Pabo − Dibo)';

  @override
  String get iouPaboShort => 'Pabo';

  @override
  String get iouDiboShort => 'Dibo';

  @override
  String get iouMarkAsPaidTitle => 'Mark as Paid';

  @override
  String get iouConfirmPaid => 'Confirm Paid';

  @override
  String get appLockTitle => 'Unlock Taka Tracker';

  @override
  String get appLockPrompt => 'Enter your 4-digit PIN';

  @override
  String get appLockWrongPin => 'Incorrect PIN. Try again.';

  @override
  String get appLockBiometricTooltip => 'Unlock with biometrics';

  @override
  String get appLockDeleteDigit => 'Delete digit';

  @override
  String get settingsThemeMode => 'Theme Mode';

  @override
  String get settingsThemeSystem => 'System';

  @override
  String get settingsThemeLight => 'Light';

  @override
  String get settingsThemeDark => 'Dark';

  @override
  String get settingsDisplayLanguage => 'Display Language';

  @override
  String get settingsNumberGrouping => 'Number Grouping';

  @override
  String get settingsGroupingSouthAsian => 'South-Asian';

  @override
  String get settingsGroupingWestern => 'Western';

  @override
  String get settingsPreview => 'Preview';

  @override
  String get settingsDefaultPrivacyMode => 'Default Privacy Mode';

  @override
  String get settingsDefaultPrivacySubtitle =>
      'Mask currency figures as ৳ ••••••';

  @override
  String get settingsAppLockTitle => 'App Lock (Biometric / PIN)';

  @override
  String get settingsAppLockSubtitle =>
      'Require a 4-digit PIN or biometrics to open the app';

  @override
  String get settingsTrackingReminders => 'Tracking & Reminders';

  @override
  String get settingsTrackingStartDate => 'Tracking Start Date';

  @override
  String get settingsEmiLeadDays => 'EMI Reminder Lead Days';

  @override
  String get settingsSameDay => 'Same day (0 days)';

  @override
  String get settingsUpcomingReminders => 'Upcoming Scheduled Reminders';

  @override
  String get settingsNoReminders =>
      'No upcoming EMI, card, bill, or IOU reminders';

  @override
  String get settingsEnableNotifications => 'Enable Notifications';

  @override
  String get settingsSendTestReminder => 'Send Test Reminder';

  @override
  String get settingsSetFullName => 'Set Full Name';

  @override
  String get settingsEditFullName => 'Edit Full Name';

  @override
  String get settingsFullName => 'Full Name';

  @override
  String get settingsClearCacheTitle => 'Clear Local Cache & Re-sync';

  @override
  String get settingsClearCacheSubtitle =>
      'Reset local SQLite rows and pull a fresh copy from Supabase';

  @override
  String get settingsClearAndResync => 'Clear & Re-sync';

  @override
  String get settingsAddBank => 'Add Bank';

  @override
  String get moreAccountsSubtitle => 'Wallets, banks & cards';

  @override
  String get moreLoansSubtitle => 'EMIs & payoff schedule';

  @override
  String get moreSavingsSubtitle => 'Goals & projections';

  @override
  String get moreBudgetSubtitle => 'Monthly limits vs spend';

  @override
  String get moreRecurringSubtitle => 'Bills & salary rules';

  @override
  String get moreCategoriesSubtitle => 'Custom icons & tags';

  @override
  String get moreReportsSubtitle => 'Charts & statements';

  @override
  String get moreSyncStatusSubtitle => 'Cloud status & history';

  @override
  String get moreSyncNowSubtitle => 'Push & pull latest changes';

  @override
  String get moreBackupSubtitle => 'Excel (.xlsx), CSV & PDF';

  @override
  String get moreAssumptionsSubtitle => 'EMI & accounting rules';

  @override
  String get moreSettingsSubtitle => 'Theme, language, lock & alerts';

  @override
  String get moreChangePasswordSubtitle => 'Password & device sessions';

  @override
  String get moreSignOutTitle => 'Sign out?';

  @override
  String get moreSignOutMessage =>
      'Local cached data on this device will be cleared. Your synced records remain safely stored in your Supabase account.';

  @override
  String get moreFooter => 'Taka Tracker • Personal Finance (BDT)';

  @override
  String get syncHistory => 'Sync History';

  @override
  String get syncAutoSync => 'Auto-sync';

  @override
  String get syncAutoSyncSubtitle =>
      'Automatically sync local changes when back online';

  @override
  String get syncStatusUpToDate => 'Synced & up to date';

  @override
  String get syncStatusReady => 'Ready to sync';

  @override
  String get syncStatusFailed => 'Last sync failed';

  @override
  String get syncStatusConflicts => 'Synced with conflicts';

  @override
  String get syncNoHistoryTitle => 'No sync history yet';

  @override
  String get syncNoHistoryMessage =>
      'Tap Sync Now to run your first cloud sync.';

  @override
  String get backupExcelTitle => 'Excel Workbook Backup (.xlsx)';

  @override
  String get backupExcelSubtitle =>
      '9-sheet portable backup with lossless paisa precision';

  @override
  String get backupExportShare => 'Export & Share .xlsx';

  @override
  String get backupSaveLocal => 'Save Local Backup';

  @override
  String get backupPickCsv => 'Pick CSV File';

  @override
  String get backupRestoreTitle => 'Restore / Merge from .xlsx Backup';

  @override
  String get backupRestoreSubtitle =>
      'Preview row counts and safely merge newer records';

  @override
  String get backupPdfTitle => 'Monthly Financial Statement (PDF)';

  @override
  String get backupPreviewPrintPdf => 'Preview / Print PDF';

  @override
  String get backupSharePdf => 'Share PDF';

  @override
  String get accountsTotalAssets => 'Total Assets';

  @override
  String get accountsCardOwed => 'Card Owed';

  @override
  String get accountsExcludedNetWorth => 'Excluded from Net Worth';

  @override
  String get accountsPayBill => 'Pay Bill';

  @override
  String get accountsEmptyTitle => 'No accounts yet';

  @override
  String get accountsEmptyMessage => 'Add an account to start tracking money.';

  @override
  String get accountsAddAccount => 'Add Account';

  @override
  String get accountCurrentBalance => 'Current Balance';

  @override
  String get accountArchived => 'Archived';

  @override
  String get accountReconcile => 'Reconcile';

  @override
  String get accountNoActivity => 'This account has no activity yet.';

  @override
  String get accountEditTooltip => 'Edit account';

  @override
  String get accountNotFound => 'Account not found';

  @override
  String get accountNotFoundMessage => 'It may have been deleted.';

  @override
  String accountHistoryTitle(int count) {
    return 'History ($count)';
  }

  @override
  String accountRestored(String name) {
    return 'Restored $name.';
  }

  @override
  String get accountBalanceMatches => 'Balance already matches — no change.';

  @override
  String get accountReconciledSyncing => 'Balance reconciled & syncing';

  @override
  String get accountReconcileTitle => 'Reconcile balance';

  @override
  String get accountReconcileAmountOwed => 'Current amount owed (৳)';

  @override
  String get accountReconcileActualBalance => 'Actual balance';

  @override
  String accountReconcileCurrent(String amount) {
    return 'Current: $amount';
  }

  @override
  String get accountReconcileOwedHelper =>
      'Enter what the statement says you owe (0 or more)';

  @override
  String get accountReconcileZeroHelper => 'You can also enter 0';

  @override
  String get accountReconcileInvalidAmount => 'Enter a valid amount.';

  @override
  String get accountReconcileNegativeOwed =>
      'Enter 0 or a positive amount owed.';

  @override
  String get categoriesEmptyTitle => 'No categories';

  @override
  String get categoriesEmptyMessage =>
      'Add a category to organize transactions.';

  @override
  String get categoriesSystem => 'System';

  @override
  String get categoriesCustom => 'Custom';

  @override
  String get categoriesBoth => 'Both';

  @override
  String get recurringEmptyTitle => 'No recurring rules';

  @override
  String get recurringEmptyMessage =>
      'Add a bill or salary to automate tracking.';

  @override
  String get recurringDueNow => 'Due now';

  @override
  String get recurringUpcoming => 'Upcoming';

  @override
  String get reportsExportPdf => 'Export Monthly PDF';

  @override
  String get reportsTrendRange => 'Trend range';

  @override
  String get reportsDebtPaid => 'Debt Paid';

  @override
  String get reportsNetCashFlow => 'Net Cash Flow';

  @override
  String get reportsSavedNet => 'Saved Net';

  @override
  String get reportsLeftAfterSavings => 'Left After Savings';

  @override
  String get reportsSavingsRate => 'Savings Rate';

  @override
  String get authTagline =>
      'Offline-first BDT finance synced to your Supabase account';

  @override
  String get authCreateAccount => 'Create Account';

  @override
  String get authEmail => 'Email';

  @override
  String get authPassword => 'Password';

  @override
  String get authConfirmPassword => 'Confirm Password';

  @override
  String get authResetPassword => 'Reset Password';

  @override
  String get authSendResetLink => 'Send Reset Link';

  @override
  String get changePasswordAccountSecurity => 'Account Security';

  @override
  String get changePasswordCurrent => 'Current Password';

  @override
  String get changePasswordNew => 'New Password';

  @override
  String get changePasswordConfirm => 'Confirm New Password';

  @override
  String get changePasswordSignOutOthers => 'Sign out other devices';

  @override
  String get changePasswordSignOutOthersSubtitle =>
      'Revoke active sessions on your other phones';

  @override
  String get changePasswordUpdate => 'Update Password';

  @override
  String get onboardingSkip => 'Skip Setup';

  @override
  String get onboardingPreferences => 'Preferences';

  @override
  String get onboardingBudgets => 'Budgets';

  @override
  String get onboardingFinish => 'Finish & Go to Dashboard';

  @override
  String get onboardingWelcome => 'Welcome to Taka Tracker';

  @override
  String get onboardingLivePreview => 'Live Preview';

  @override
  String get onboardingSetupAccounts => 'Set Up Your Accounts (BDT)';

  @override
  String get onboardingBudgetStarter => 'Monthly Budget Starter';

  @override
  String get assumptionsHeading => 'How Taka Tracker Calculates Your Numbers';

  @override
  String assumptionsIntro(String date) {
    return 'Every figure is derived deterministically from your accounts, loans, goals, and transactions. Active tracking start date: $date.';
  }

  @override
  String get assumptionsEmiTitle => 'Monthly EMIs';

  @override
  String get assumptionsEmiBody =>
      'Each loan is treated as a monthly EMI installment. Remaining installments decrease by 1 for each linked Debt Payment transaction on or after your Tracking Start Date. If an EMI amount actually covers several months, edit the loan to record the correct monthly installment.';

  @override
  String get assumptionsCycleTitle =>
      'Cycle Obligations vs Historical Expenses';

  @override
  String get assumptionsCycleBody =>
      'Safe-to-Spend deducts upcoming next-cycle obligations (credit card owed, EMIs due within 30 days, and recurring bills due within 30 days) from your liquid Cash & Bank balance. That next-cycle total is separate from historical monthly expenses shown in Activity, Budget, and Reports.';

  @override
  String get assumptionsTrackingTitle =>
      'Tracking Start Date & Opening Balances';

  @override
  String get assumptionsTrackingBody =>
      'Each account starts from its Opening Balance on the Tracking Start Date (credit cards use a negative opening balance for amount currently owed). Current balances, loan installments paid, and dashboard snapshots reconcile from that anchor forward.';

  @override
  String get assumptionsTransferTitle => 'Transfer Neutrality';

  @override
  String get assumptionsTransferBody =>
      'Transfers between your own accounts (such as Bank → Cash, Bank → mobile wallet, or paying off a Credit Card bill from Bank) adjust both account balances accurately without inflating monthly Income or Expense totals.';

  @override
  String get assumptionsEditLoans => 'Edit Loans';

  @override
  String get assumptionsEditAccounts => 'Edit Accounts';

  @override
  String get assumptionsChangeStartDate => 'Change Start Date';

  @override
  String appLockTooManyAttempts(int seconds) {
    return 'Too many attempts. Try again in ${seconds}s.';
  }

  @override
  String get breakdownTitle => 'How this is calculated';

  @override
  String get breakdownCardOverpayment => 'Card Overpayment Credit';

  @override
  String get breakdownEarmarkedSavings => 'Earmarked Savings';

  @override
  String get breakdownEmiCommitments => 'EMI Commitments';

  @override
  String get breakdownEmiCommitmentsNote => 'Remaining scheduled installments';

  @override
  String get breakdownSafeToSpendTitle => 'Safe to Spend (30 days)';

  @override
  String get breakdownEmisDue30d => 'EMIs Due (overdue + 30d)';

  @override
  String get breakdownRecurringBills30d => 'Recurring Bills (overdue + 30d)';

  @override
  String get breakdownSavingsExcludedNote =>
      'Earmarked savings goals are excluded from Safe to Spend.';

  @override
  String get breakdownViewAssumptions => 'View Tracking Assumptions';

  @override
  String get settingsAppUpdatesSection => 'App & Updates';

  @override
  String get settingsCheckForUpdates => 'Check for Updates';

  @override
  String settingsCurrentVersion(String version) {
    return 'Current version: $version';
  }

  @override
  String settingsUpdateAvailableSubtitle(String version) {
    return 'Update available: $version';
  }

  @override
  String get settingsUpdatesAndroidOnly =>
      'In-app updates are available on Android';

  @override
  String updateUpToDate(String version) {
    return 'You\'re on the latest version ($version).';
  }

  @override
  String get updateCheckFailed => 'Could not check for updates.';

  @override
  String get updateDialogTitle => 'Update Available';

  @override
  String get updateWhatsNew => 'What\'s new';

  @override
  String get updateNoReleaseNotes => 'Bug fixes and performance improvements.';

  @override
  String get updateButtonNow => 'Update Now';

  @override
  String get updateButtonLater => 'Later';

  @override
  String get updateButtonSkip => 'Skip this version';

  @override
  String get updateDownloading => 'Downloading update…';

  @override
  String get updateReadyToInstall =>
      'Download complete. Tap Install if the prompt didn\'t open.';

  @override
  String get updateButtonInstall => 'Install';

  @override
  String get updateButtonRetry => 'Retry';

  @override
  String get updateInstallPermissionHint =>
      'If prompted, allow Taka Tracker to install apps from this source.';

  @override
  String get quickAddSubtitle =>
      'Record a transaction and instantly update your account balances.';

  @override
  String get quickAddTypeHelpExpense =>
      'Deducts from your account and counts toward monthly spending & budgets.';

  @override
  String get quickAddTypeHelpIncome =>
      'Adds to your account and counts toward monthly income.';

  @override
  String get quickAddTypeHelpTransfer =>
      'Moves money between your accounts without changing monthly income or expense.';

  @override
  String get quickAddTypeHelpEmi =>
      'Deducts from your account and counts as 1 paid installment on the linked loan.';

  @override
  String get quickAddTypeHelpSavings =>
      'Moves money between your account and a savings goal (earmarked out of Safe-to-Spend).';

  @override
  String get quickAddAmountHelper =>
      '+৳ chips add to the current amount; typing or tapping updates the live preview.';

  @override
  String get quickAddFromAccountHelper => 'Money leaves this account.';

  @override
  String get quickAddToAccountHelper => 'Money arrives in this account.';

  @override
  String get quickAddTransferFromHelper => 'The transfer leaves this account.';

  @override
  String get quickAddTransferToHelper =>
      'The transfer arrives in this account.';

  @override
  String get quickAddCategoryHelper =>
      'Powers your monthly Budgets and Reports.';

  @override
  String get quickAddLoanHelper =>
      'Auto-fills the monthly EMI and counts as 1 paid installment.';

  @override
  String get quickAddSavingsHelper =>
      'Deposit earmarks savings from Safe-to-Spend; Withdraw returns money to your account.';

  @override
  String get quickAddSavingsGoalHelper =>
      'Savings for this goal are earmarked out of Safe-to-Spend.';

  @override
  String get quickAddTransactionDate => 'Transaction Date';

  @override
  String get quickAddDateHelper =>
      'Decides which month\'s budget and report this entry belongs to; EMIs count on or after your Tracking Start Date.';

  @override
  String get quickAddDescriptionHelper =>
      'Leave blank to show the Category, or <Loan> EMI for loan payments.';

  @override
  String get quickAddNotesHint => 'e.g. Receipt #, shop name, or memo';

  @override
  String get quickAddNotesHelper => 'Searchable in Activity.';

  @override
  String get quickAddImpactEnterAmount =>
      'Enter an amount to preview how this entry changes your balances.';

  @override
  String get quickAddImpactChooseAccount =>
      'Pick an account to preview how this entry changes your balances.';

  @override
  String get quickAddImpactChooseToAccount =>
      'Pick a destination account to preview the transfer.';

  @override
  String quickAddImpactExpense(String account, String amount, String category) {
    return '$account -$amount • counts toward $category';
  }

  @override
  String quickAddImpactExpenseNoCategory(String account, String amount) {
    return '$account -$amount • counts toward monthly spending';
  }

  @override
  String quickAddImpactIncome(String account, String amount) {
    return '$account +$amount • counts toward monthly income';
  }

  @override
  String quickAddImpactTransfer(String from, String amount, String to) {
    return '$from -$amount → $to +$amount • neutral to monthly spend';
  }

  @override
  String quickAddImpactEmi(String account, String amount, String loan) {
    return '$account -$amount • 1 paid installment on $loan';
  }

  @override
  String quickAddImpactEmiNoLoan(String account, String amount) {
    return '$account -$amount • counts as 1 paid installment';
  }

  @override
  String quickAddImpactSavingsDeposit(
      String account, String amount, String goal) {
    return '$account -$amount → $goal • earmarked out of Safe-to-Spend';
  }

  @override
  String quickAddImpactSavingsDepositNoGoal(String account, String amount) {
    return '$account -$amount • earmarked out of Safe-to-Spend';
  }

  @override
  String quickAddImpactSavingsWithdrawal(
      String account, String amount, String goal) {
    return '$account +$amount ← $goal • returns to Safe-to-Spend';
  }

  @override
  String quickAddImpactSavingsWithdrawalNoGoal(String account, String amount) {
    return '$account +$amount • returns to Safe-to-Spend';
  }

  @override
  String get accountFormAddTitle => 'Add Account';

  @override
  String get accountFormEditTitle => 'Edit Account';

  @override
  String get accountFormSubtitle =>
      'Balance = Opening Balance + Money In − Money Out';

  @override
  String get accountFormNameHint => 'e.g. BRAC Bank, Cash, bKash';

  @override
  String get accountFormNameHelperAdd =>
      'Use a clear name you\'ll recognize in pickers.';

  @override
  String get accountFormNameHelperEdit =>
      'Renaming automatically updates linked transactions.';

  @override
  String get accountFormTypeCashHelper =>
      'Liquid cash in hand. Counts toward Cash & Bank.';

  @override
  String get accountFormTypeBankHelper =>
      'Liquid money in a bank account. Counts toward Cash & Bank.';

  @override
  String get accountFormTypeWalletHelper =>
      'Liquid money in a mobile wallet. Counts toward Cash & Bank.';

  @override
  String get accountFormTypeCardHelper =>
      'Tracks the amount you owe, credit limit and payment reminders. Never auto-picked as a default.';

  @override
  String get accountFormOpeningBalanceHelper =>
      'Starting balance on your Tracking Start Date; negative means overdraft.';

  @override
  String get accountFormCardOwedHelper =>
      'What you currently owe on this card; enter a positive amount.';

  @override
  String get accountFormBalanceInfoTitle =>
      'Opening Balance & Tracking Start Date';

  @override
  String get accountFormBalanceInfoBody =>
      'This is the account\'s balance on your Tracking Start Date. Enter a negative amount if the account was overdrawn.';

  @override
  String get accountFormBalanceInfoExample =>
      'Tracking starts 1 Jan with ৳5,000 in the bank → enter 5000.';

  @override
  String get accountFormCardInfoTitle => 'Credit Card Amount Owed';

  @override
  String get accountFormCardInfoBody =>
      'Enter the positive amount you currently owe. It is stored as a negative balance, reducing Net Position and Safe-to-Spend.';

  @override
  String get accountFormCardInfoExample => 'You owe ৳18,212 → enter 18212.';

  @override
  String get accountFormCreditLimitHint => 'e.g. 150000';

  @override
  String get accountFormCreditLimitHelper =>
      'Unlocks Credit Utilization % and Available Credit.';

  @override
  String get accountFormStatementDayHelper => 'Bill closing day for this card.';

  @override
  String get accountFormDueDayHelper =>
      'Triggers card-due reminders and Safe-to-Spend alerts.';

  @override
  String get accountFormNotesHint => 'e.g. Last 4 digits, branch, or note';

  @override
  String get accountFormCardImpact =>
      'Owed balance reduces Net Position and Safe-to-Spend.';

  @override
  String get loanFormSubtitle =>
      'Track monthly EMIs, and let Taka Tracker count down installments automatically as you log payments.';

  @override
  String get loanFormNameHint => 'e.g. Car Loan, iPhone EMI, bKash Loan';

  @override
  String get loanFormNameHelper =>
      'Used to link EMI transactions; renaming updates linked payments.';

  @override
  String get loanFormEmiHint => 'e.g. 8000';

  @override
  String get loanFormEmiHelper =>
      'This is a single month\'s installment (not the total principal) and prefills the Quick Add EMI amount.';

  @override
  String get loanFormInstallmentsHelper =>
      'Anchored to your Tracking Start Date and automatically decreases by 1 whenever you log a linked EMI transaction.';

  @override
  String get loanFormInstallmentsInfoTitle => 'Installments Remaining';

  @override
  String get loanFormInstallmentsInfoBody =>
      'This countdown starts from your Tracking Start Date. Each linked EMI payment logged in Quick Add reduces it by 1 automatically, so don\'t manually decrement after paying.';

  @override
  String get loanFormInstallmentsInfoExample =>
      '12 installments left, 1 deducted per EMI payment → after 3 payments it shows 9.';

  @override
  String get loanFormFinalDueLabel => 'Final due';

  @override
  String get loanFormFirstDueLabel => 'First due date';

  @override
  String get loanFormFirstDueCaption =>
      'Subsequent due dates advance monthly (clamped to month-end) and drive due-soon and overdue reminders.';

  @override
  String get loanFormNotesHint =>
      'e.g. Bank/lender name, loan account #, or terms';

  @override
  String get recurringFormAddTitle => 'Add Recurring';

  @override
  String get recurringFormEditTitle => 'Edit Recurring';

  @override
  String get recurringFormSubtitle =>
      'Automate recurring bills and salary so they are logged with one tap — or automatically when due.';

  @override
  String get recurringFormTypeLabel => 'Rule type';

  @override
  String get recurringFormTypeExpenseHelper =>
      'Expense rules due within 30 days reduce Safe-to-Spend.';

  @override
  String get recurringFormTypeIncomeHelper =>
      'Income rules track expected salary and other inflows.';

  @override
  String get recurringFormTitleHint => 'e.g. House Rent, Internet Bill, Salary';

  @override
  String get recurringFormTitleHelper =>
      'Used as the transaction description when logged.';

  @override
  String get recurringFormAmountHint => 'e.g. 15000';

  @override
  String get recurringFormAmountHelper => 'Default amount logged each cycle.';

  @override
  String get recurringFormCategoryHelper =>
      'Auto-filtered by Expense/Income and applied when logged.';

  @override
  String get recurringFormFromAccount => 'From account';

  @override
  String get recurringFormToAccount => 'To account';

  @override
  String get recurringFormAccountExpenseHelper =>
      'This account is debited each time the rule is logged.';

  @override
  String get recurringFormAccountIncomeHelper =>
      'This account is credited each time the rule is logged.';

  @override
  String get recurringFormFrequencyHelper =>
      'Weekly = +7 days, Monthly = +1 month, Yearly = +1 year.';

  @override
  String get recurringFormDayOfMonthHint => '1–31';

  @override
  String get recurringFormDayOfMonthHelper =>
      'Optional anchor day; keeps monthly and yearly rules from drifting.';

  @override
  String get recurringFormDayInfoTitle => 'Day of Month (Anchoring)';

  @override
  String get recurringFormDayInfoBody =>
      'This day keeps the rule on the same date each cycle. Short months are clamped, then the original day is restored on the next month.';

  @override
  String get recurringFormDayInfoExample =>
      'Day 31 → 31 Jan, 28 Feb, 31 Mar — no permanent drift.';

  @override
  String get recurringFormNextDueLabel => 'Next due date';

  @override
  String get recurringFormNextDueHelper =>
      'The next date this rule will be logged; advances automatically after each log.';

  @override
  String get recurringFormAutoLog => 'Auto-log when due';

  @override
  String get recurringFormAutoLogOnSubtitle =>
      'Automatically logs the transaction when you open the app on/after the due date.';

  @override
  String get recurringFormAutoLogOffSubtitle =>
      'Shows a 1-tap Log button in Action Required instead.';

  @override
  String get recurringFormImpactEnterDetails =>
      'Enter an amount and pick an account to preview this schedule.';

  @override
  String get recurringFormImpactExpense =>
      '<amount> leaves <account> on <date>, then repeats <frequency>.';

  @override
  String get recurringFormImpactIncome =>
      '<amount> arrives in <account> on <date>, then repeats <frequency>.';

  @override
  String get savingsFormEditTitle => 'Edit Goal';

  @override
  String get savingsFormSubtitle =>
      'Set a savings goal. Earmarked savings are excluded from Safe-to-Spend so your goal stays protected.';

  @override
  String get savingsFormNameHint => 'e.g. Emergency Fund, Laptop, Hajj Fund';

  @override
  String get savingsFormTargetHint => 'e.g. 100000';

  @override
  String get savingsFormTargetHelper => 'The total amount you want to reach.';

  @override
  String get savingsFormOpeningHint => '0';

  @override
  String get savingsFormOpeningHelper =>
      'Starting balance already set aside before tracking.';

  @override
  String get savingsFormOpeningInfoTitle => 'Already Saved (Opening Balance)';

  @override
  String get savingsFormOpeningInfoBody =>
      'This is money set aside for the goal before you started tracking. Future Save Deposits add on top, and Withdrawals subtract from it.';

  @override
  String get savingsFormOpeningInfoExample =>
      'Already saved ৳20,000 → enter 20000; later deposits add to it.';

  @override
  String get savingsFormTargetDateLabel => 'Target date';

  @override
  String get savingsFormTargetDateHelper =>
      'Used to calculate your required monthly savings pace.';

  @override
  String get savingsFormImpactReached => 'Goal already reached!';

  @override
  String get savingsFormImpactEnterTarget =>
      'Enter a target amount to see your monthly savings pace.';

  @override
  String get savingsFormImpactMonthly =>
      'Save about <amount>/month for <months> months to reach <goal>.';

  @override
  String get budgetFormSubtitle =>
      'Set a monthly spending cap per expense category; it resets on the 1st of every month.';

  @override
  String get budgetFormCategoryHelper =>
      'One budget cap per expense category, across all accounts.';

  @override
  String get budgetFormAmountHint => 'e.g. 15000';

  @override
  String get budgetFormAmountHelper =>
      'Drives monthly progress bars and OK / Watch / Over status alerts.';

  @override
  String get categoryFormSubtitle =>
      'Group transactions, monthly budgets, and report charts.';

  @override
  String get categoryFormPreviewPlaceholder => 'Category name';

  @override
  String get categoryFormNameHint => 'e.g. Coffee, Freelance, Medical';

  @override
  String get categoryFormNameHelperAdd =>
      'Shown on transactions, budgets, and report charts.';

  @override
  String get categoryFormNameHelperEdit =>
      'Renaming automatically updates past transactions, budgets, and recurring rules.';

  @override
  String get categoryFormKindHelper =>
      'Controls whether this category appears in Expense, Income, or both forms.';

  @override
  String get categoryFormIconHelper =>
      'The icon shown in activity rows and reports.';

  @override
  String get categoryFormColorLabel => 'Badge color';

  @override
  String get categoryFormColorHelper =>
      'Appears on badges, the expense donut chart, and budget bars.';

  @override
  String get iouFormSubtitle =>
      'Informal Pabo/Dibo tracking — it does NOT change your Cash or Bank balances.';

  @override
  String get iouFormDirectionLabel => 'Direction';

  @override
  String get iouFormPaboHelper =>
      'Pabo = money owed TO you, added to Total Pabo.';

  @override
  String get iouFormDiboHelper => 'Dibo = money YOU owe, added to Total Dibo.';

  @override
  String get iouFormPersonHint => 'e.g. Rahim, Office colleague';

  @override
  String get iouFormPersonHelper =>
      'Tap a recent person chip below to reuse the exact spelling.';

  @override
  String get iouFormAmountHint => '0';

  @override
  String get iouFormAmountHelper =>
      'Tap the quick + chips to add to the amount.';

  @override
  String get iouFormGivenDateLabel => 'Given date';

  @override
  String get iouFormTakenDateLabel => 'Taken date';

  @override
  String get iouFormGivenHelper =>
      'Records when the money actually changed hands.';

  @override
  String get iouFormDueLabel => 'Due date';

  @override
  String get iouFormDueHelper =>
      'Optional; triggers Overdue highlights and reminders.';

  @override
  String get iouFormPaidLabel => 'Paid date';

  @override
  String get iouFormPaidHelper => 'When this entry was settled.';

  @override
  String get iouFormNotesHint =>
      'e.g. Dinner split, bus fare, short-term borrow';

  @override
  String get iouFormImpact =>
      'Saving updates Pabo/Dibo totals only and does not alter Cash/Bank balances (use Quick Add to adjust accounts).';

  @override
  String get iouMarkPaidHelper =>
      'Settling marks this entry Paid without changing Cash/Bank balances.';

  @override
  String get iouPartial => 'Partial';

  @override
  String get iouAddPayment => 'Add Payment';

  @override
  String get iouPaymentHistory => 'Payment History';

  @override
  String get iouManagePayments => 'Manage Payments';

  @override
  String get iouPaidSoFar => 'Paid';

  @override
  String get iouRemaining => 'Remaining';

  @override
  String get iouPaymentDate => 'Payment Date';

  @override
  String get iouPaymentAmountLabel => 'Payment Amount';

  @override
  String get iouPaymentNotesHint => 'e.g. bKash, Cash, 1st installment';

  @override
  String get iouRecordPayment => 'Record Payment';

  @override
  String get iouFullRemaining => 'Full remaining';

  @override
  String get iouHalfRemaining => 'Half';

  @override
  String get iouNoPaymentsYet => 'No payments recorded yet.';

  @override
  String get iouPaymentImpact =>
      'Recording a payment updates Pabo/Dibo remaining balance only and does not alter Cash/Bank balances.';

  @override
  String get iouDeletePaymentTitle => 'Delete payment?';

  @override
  String get iouDeletePaymentConfirm =>
      'Removing this payment will add its amount back to the remaining balance.';

  @override
  String get iouReopenWithPaymentsTitle => 'Mark as unpaid?';

  @override
  String get iouReopenWithPaymentsBody =>
      'This entry has recorded payments. Marking unpaid will clear all recorded payments. To remove only one payment, open Payment History instead.';

  @override
  String get accountReconcileIntro =>
      'Reconciliation logs a neutral Balance Adjustment transaction today, so historical Net Worth and monthly Income/Expense stay untouched.';

  @override
  String get accountReconcileImpactNone =>
      'Matches current balance — no adjustment needed';

  @override
  String accountReconcileImpactAdjust(String delta) {
    return 'Will log Balance Adjustment: $delta';
  }

  @override
  String get csvImportTargetAccountHelper =>
      'All imported rows will be added to this account.';

  @override
  String get csvImportHeaderSubtitle =>
      'Skip row 1 if it contains column names (e.g. Date, Description, Amount).';

  @override
  String get csvImportSplitSubtitle =>
      'Turn ON if your bank CSV has separate withdrawal and deposit columns.';

  @override
  String get csvImportSplitInfoTitle => 'Signed Amount vs Debit/Credit';

  @override
  String get csvImportSplitInfoBody =>
      'Single Amount: one signed column where negative is an Expense and positive is Income. Split: two columns where withdrawals and deposits appear separately — turn this ON when your bank uses Debit/Credit columns.';

  @override
  String get csvImportSplitInfoExample =>
      'Split: Debit 500 (expense), Credit 1,200 (income).';

  @override
  String get csvImportDateHelper =>
      'Transaction date (supports DD/MM/YYYY, YYYY-MM-DD, etc.).';

  @override
  String get csvImportDescriptionHelper =>
      'Merchant or narration text (optional).';

  @override
  String get csvImportAmountHelper =>
      'Negative values import as Expense, positive as Income (unless Type column is set).';

  @override
  String get csvImportDebitHelper =>
      'Withdrawals or expenses taken out of the account.';

  @override
  String get csvImportCreditHelper =>
      'Deposits or income paid into the account.';

  @override
  String get csvImportTypeHelper =>
      'Overrides amount sign when values say Debit/Expense or Credit/Income.';

  @override
  String get csvImportCategoryHelper =>
      'Leave as None to auto-assign default categories.';

  @override
  String get authFullNameHint => 'e.g. Tanvir Ahmed';

  @override
  String get authFullNameHelper => 'Shown in your profile and settings';

  @override
  String get authEmailHint => 'name@example.com';

  @override
  String get authEmailHelper =>
      'Used for cloud sync sign-in and password recovery';

  @override
  String get authPasswordHelperRegister => 'At least 6 characters';

  @override
  String get authPasswordHelperSignIn => 'Enter your account password';

  @override
  String get authConfirmPasswordHelper => 'Re-enter your password to confirm';

  @override
  String get authOfflineCaption =>
      'Data stays on this device only. You can sign in anytime later to sync.';

  @override
  String get changePasswordCurrentHelper =>
      'Verifies your identity before updating';

  @override
  String get changePasswordNewHelper =>
      'Min 6 characters — mix uppercase, numbers & symbols for Strong';

  @override
  String get changePasswordConfirmHelper =>
      'Re-enter your new password to match';

  @override
  String get settingsTrackingStartHelper =>
      'Anchor date for opening balances & loan EMI counts';

  @override
  String get settingsLeadDaysSubtitle =>
      'Applies to EMI, credit card, recurring bill, and IOU due reminders.';

  @override
  String get settingsMainBankHelper =>
      'Used as default source account for income, transfers, EMIs, and savings';

  @override
  String get settingsPinStorageNote =>
      'Stored only on this device — not synced to cloud';

  @override
  String get settingsFullNameHelper =>
      'Displayed in your Profile and Sync screens';

  @override
  String get onboardingCashBalanceHelper =>
      'Money currently in your wallet — enter 0 if unsure';

  @override
  String get onboardingBankNameHelper =>
      'Primary = default account for salary, EMIs & savings; editable anytime';

  @override
  String get onboardingBankBalanceHelper =>
      'Current balance in this bank — 0 or negative overdraft is fine';

  @override
  String get onboardingWalletNameHelper =>
      'Name of your mobile wallet (editable anytime)';

  @override
  String get onboardingWalletHelper =>
      'Current balance in bKash, Nagad, or Rocket';
}
