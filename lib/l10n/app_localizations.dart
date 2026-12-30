import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('bn')
  ];

  /// Application name shown on app bar and launcher.
  ///
  /// In en, this message translates to:
  /// **'Taka Tracker'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get navActivity;

  /// No description provided for @navPlan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get navPlan;

  /// No description provided for @navMore.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get navMore;

  /// No description provided for @dashboardNetPosition.
  ///
  /// In en, this message translates to:
  /// **'Net Position'**
  String get dashboardNetPosition;

  /// No description provided for @dashboardSafeToSpend.
  ///
  /// In en, this message translates to:
  /// **'Safe to Spend'**
  String get dashboardSafeToSpend;

  /// No description provided for @dashboardAssets.
  ///
  /// In en, this message translates to:
  /// **'Assets'**
  String get dashboardAssets;

  /// No description provided for @dashboardLiabilities.
  ///
  /// In en, this message translates to:
  /// **'Liabilities'**
  String get dashboardLiabilities;

  /// No description provided for @dashboardCashAndBank.
  ///
  /// In en, this message translates to:
  /// **'Cash & Bank'**
  String get dashboardCashAndBank;

  /// No description provided for @dashboardCardOwed.
  ///
  /// In en, this message translates to:
  /// **'Credit Card Owed'**
  String get dashboardCardOwed;

  /// No description provided for @dashboardEmiOutstanding.
  ///
  /// In en, this message translates to:
  /// **'EMI Outstanding'**
  String get dashboardEmiOutstanding;

  /// No description provided for @dashboardSavings.
  ///
  /// In en, this message translates to:
  /// **'Savings'**
  String get dashboardSavings;

  /// No description provided for @dashboardThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This Month'**
  String get dashboardThisMonth;

  /// No description provided for @dashboardActionRequired.
  ///
  /// In en, this message translates to:
  /// **'Action Required'**
  String get dashboardActionRequired;

  /// No description provided for @dashboardRecentActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent Activity'**
  String get dashboardRecentActivity;

  /// No description provided for @dashboardSeeAll.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get dashboardSeeAll;

  /// No description provided for @quickAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick Add'**
  String get quickAddTitle;

  /// No description provided for @quickAddEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Transaction'**
  String get quickAddEditTitle;

  /// No description provided for @quickAddSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get quickAddSave;

  /// No description provided for @quickAddUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get quickAddUpdate;

  /// No description provided for @quickAddSaveAndAnother.
  ///
  /// In en, this message translates to:
  /// **'Save & add another'**
  String get quickAddSaveAndAnother;

  /// No description provided for @typeExpense.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get typeExpense;

  /// No description provided for @typeIncome.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get typeIncome;

  /// No description provided for @typeTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get typeTransfer;

  /// No description provided for @typeEmi.
  ///
  /// In en, this message translates to:
  /// **'EMI'**
  String get typeEmi;

  /// No description provided for @typeSavings.
  ///
  /// In en, this message translates to:
  /// **'Savings'**
  String get typeSavings;

  /// No description provided for @actionPay.
  ///
  /// In en, this message translates to:
  /// **'Pay'**
  String get actionPay;

  /// No description provided for @actionLog.
  ///
  /// In en, this message translates to:
  /// **'Log'**
  String get actionLog;

  /// No description provided for @actionSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get actionSkip;

  /// No description provided for @actionDeposit.
  ///
  /// In en, this message translates to:
  /// **'Deposit'**
  String get actionDeposit;

  /// No description provided for @actionWithdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get actionWithdraw;

  /// No description provided for @planTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get planTitle;

  /// No description provided for @tabLoans.
  ///
  /// In en, this message translates to:
  /// **'Loans'**
  String get tabLoans;

  /// No description provided for @tabSavings.
  ///
  /// In en, this message translates to:
  /// **'Savings'**
  String get tabSavings;

  /// No description provided for @tabBudget.
  ///
  /// In en, this message translates to:
  /// **'Budget'**
  String get tabBudget;

  /// No description provided for @moreTitle.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get moreTitle;

  /// No description provided for @moreAccounts.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get moreAccounts;

  /// No description provided for @moreReports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get moreReports;

  /// No description provided for @moreRecurring.
  ///
  /// In en, this message translates to:
  /// **'Recurring Bills & Salary'**
  String get moreRecurring;

  /// No description provided for @moreCategories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get moreCategories;

  /// No description provided for @moreSyncStatus.
  ///
  /// In en, this message translates to:
  /// **'Sync Status'**
  String get moreSyncStatus;

  /// No description provided for @moreBackupExport.
  ///
  /// In en, this message translates to:
  /// **'Backup & Export'**
  String get moreBackupExport;

  /// No description provided for @moreChangePassword.
  ///
  /// In en, this message translates to:
  /// **'Change Password'**
  String get moreChangePassword;

  /// No description provided for @moreSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get moreSettings;

  /// No description provided for @moreAssumptions.
  ///
  /// In en, this message translates to:
  /// **'Assumptions'**
  String get moreAssumptions;

  /// No description provided for @moreSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get moreSignOut;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsFormatting.
  ///
  /// In en, this message translates to:
  /// **'Formatting'**
  String get settingsFormatting;

  /// No description provided for @settingsPrivacySecurity.
  ///
  /// In en, this message translates to:
  /// **'Privacy & Security'**
  String get settingsPrivacySecurity;

  /// No description provided for @settingsAppLock.
  ///
  /// In en, this message translates to:
  /// **'App Lock'**
  String get settingsAppLock;

  /// No description provided for @settingsReminders.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get settingsReminders;

  /// No description provided for @backupExportTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup & Export'**
  String get backupExportTitle;

  /// No description provided for @backupExportExcel.
  ///
  /// In en, this message translates to:
  /// **'Export Excel (.xlsx)'**
  String get backupExportExcel;

  /// No description provided for @backupImportExcel.
  ///
  /// In en, this message translates to:
  /// **'Import Excel (.xlsx)'**
  String get backupImportExcel;

  /// No description provided for @backupExportPdf.
  ///
  /// In en, this message translates to:
  /// **'Monthly PDF Statement'**
  String get backupExportPdf;

  /// No description provided for @transactionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No transactions yet. Tap + to add one.'**
  String get transactionsEmpty;

  /// No description provided for @emptyLoans.
  ///
  /// In en, this message translates to:
  /// **'No active loans or EMIs.'**
  String get emptyLoans;

  /// No description provided for @emptySavings.
  ///
  /// In en, this message translates to:
  /// **'No savings goals yet.'**
  String get emptySavings;

  /// No description provided for @emptyBudgets.
  ///
  /// In en, this message translates to:
  /// **'No budgets set for this month.'**
  String get emptyBudgets;

  /// No description provided for @emptyRecurring.
  ///
  /// In en, this message translates to:
  /// **'No recurring bills or salary rules yet.'**
  String get emptyRecurring;

  /// No description provided for @syncWiredInPhase4.
  ///
  /// In en, this message translates to:
  /// **'Sync wired up in Phase 4'**
  String get syncWiredInPhase4;

  /// No description provided for @statusCleared.
  ///
  /// In en, this message translates to:
  /// **'Cleared'**
  String get statusCleared;

  /// No description provided for @statusOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get statusOverdue;

  /// No description provided for @statusDueSoon.
  ///
  /// In en, this message translates to:
  /// **'Due soon'**
  String get statusDueSoon;

  /// No description provided for @statusDueToday.
  ///
  /// In en, this message translates to:
  /// **'Due today'**
  String get statusDueToday;

  /// No description provided for @statusOnTrack.
  ///
  /// In en, this message translates to:
  /// **'On track'**
  String get statusOnTrack;

  /// No description provided for @statusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get statusActive;

  /// No description provided for @statusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get statusPaused;

  /// No description provided for @statusSynced.
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get statusSynced;

  /// No description provided for @statusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get statusOffline;

  /// No description provided for @budgetStatusNone.
  ///
  /// In en, this message translates to:
  /// **'-'**
  String get budgetStatusNone;

  /// No description provided for @budgetStatusOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get budgetStatusOk;

  /// No description provided for @budgetStatusWatch.
  ///
  /// In en, this message translates to:
  /// **'Watch'**
  String get budgetStatusWatch;

  /// No description provided for @budgetStatusOver.
  ///
  /// In en, this message translates to:
  /// **'Over'**
  String get budgetStatusOver;

  /// No description provided for @assumptionEmiMonthly.
  ///
  /// In en, this message translates to:
  /// **'Both ৳8,000 (Meghna) and ৳4,920 (bKash) are monthly EMIs. If bKash ৳4,920 is actually the total over 3 months, change the bKash EMI to ৳1,640.'**
  String get assumptionEmiMonthly;

  /// No description provided for @assumptionTotalExpenses.
  ///
  /// In en, this message translates to:
  /// **'The original Excel file\'s \'Total Expenses\' ৳31,132 = what falls due next cycle, not historical spending.'**
  String get assumptionTotalExpenses;

  /// Snack bar shown when back is pressed once on the root navigation shell.
  ///
  /// In en, this message translates to:
  /// **'Press back again to exit'**
  String get exitPrompt;

  /// Settings tile and picker title for the main bank account.
  ///
  /// In en, this message translates to:
  /// **'Main Bank Account'**
  String get mainBankAccount;

  /// No description provided for @mainBankNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get mainBankNotSet;

  /// No description provided for @mainBadge.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get mainBadge;

  /// No description provided for @paboDiboTitle.
  ///
  /// In en, this message translates to:
  /// **'Pabo / Dibo'**
  String get paboDiboTitle;

  /// No description provided for @paboDiboSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Track money given & borrowed (IOUs)'**
  String get paboDiboSubtitle;

  /// No description provided for @tabPaboDibo.
  ///
  /// In en, this message translates to:
  /// **'Pabo/Dibo'**
  String get tabPaboDibo;

  /// No description provided for @paboLabel.
  ///
  /// In en, this message translates to:
  /// **'Pabo (Owed to Me)'**
  String get paboLabel;

  /// No description provided for @diboLabel.
  ///
  /// In en, this message translates to:
  /// **'Dibo (I Owe)'**
  String get diboLabel;

  /// No description provided for @totalPabo.
  ///
  /// In en, this message translates to:
  /// **'Total Pabo'**
  String get totalPabo;

  /// No description provided for @totalDibo.
  ///
  /// In en, this message translates to:
  /// **'Total Dibo'**
  String get totalDibo;

  /// No description provided for @iouNet.
  ///
  /// In en, this message translates to:
  /// **'Net'**
  String get iouNet;

  /// No description provided for @iouMarkPaid.
  ///
  /// In en, this message translates to:
  /// **'Mark Paid'**
  String get iouMarkPaid;

  /// No description provided for @iouMarkUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Mark Unpaid'**
  String get iouMarkUnpaid;

  /// No description provided for @iouPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get iouPaid;

  /// No description provided for @iouUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get iouUnpaid;

  /// No description provided for @iouGivenOn.
  ///
  /// In en, this message translates to:
  /// **'Given'**
  String get iouGivenOn;

  /// No description provided for @iouTakenOn.
  ///
  /// In en, this message translates to:
  /// **'Taken'**
  String get iouTakenOn;

  /// No description provided for @iouPaidOn.
  ///
  /// In en, this message translates to:
  /// **'Paid on'**
  String get iouPaidOn;

  /// No description provided for @iouAddEntry.
  ///
  /// In en, this message translates to:
  /// **'Add Pabo / Dibo'**
  String get iouAddEntry;

  /// No description provided for @iouEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Pabo or Dibo entries'**
  String get iouEmptyTitle;

  /// No description provided for @iouEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Track who you gave money to or borrowed from.'**
  String get iouEmptyMessage;

  /// No description provided for @settingsBanglaDigits.
  ///
  /// In en, this message translates to:
  /// **'Bangla Digits (০১২৩৪৫৬৭৮৯)'**
  String get settingsBanglaDigits;

  /// No description provided for @settingsBanglaDigitsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Display currency numbers using Bengali numerals'**
  String get settingsBanglaDigitsSubtitle;

  /// No description provided for @settingsAccountsSection.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get settingsAccountsSection;

  /// No description provided for @settingsProfileSection.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get settingsProfileSection;

  /// No description provided for @settingsDataToolsSection.
  ///
  /// In en, this message translates to:
  /// **'Data Tools'**
  String get settingsDataToolsSection;

  /// No description provided for @moreFinanceSection.
  ///
  /// In en, this message translates to:
  /// **'Finance'**
  String get moreFinanceSection;

  /// No description provided for @moreSyncDataSection.
  ///
  /// In en, this message translates to:
  /// **'Sync & Data'**
  String get moreSyncDataSection;

  /// No description provided for @moreSecuritySection.
  ///
  /// In en, this message translates to:
  /// **'Security & Preferences'**
  String get moreSecuritySection;

  /// No description provided for @moreSetupWizard.
  ///
  /// In en, this message translates to:
  /// **'Setup Wizard'**
  String get moreSetupWizard;

  /// No description provided for @moreSetupWizardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Re-run accounts & preferences setup'**
  String get moreSetupWizardSubtitle;

  /// No description provided for @localOnlyModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Local-Only Mode'**
  String get localOnlyModeTitle;

  /// No description provided for @localOnlyModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stored on this device • Sign in anytime to sync'**
  String get localOnlyModeSubtitle;

  /// No description provided for @signInToSync.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signInToSync;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @continueOffline.
  ///
  /// In en, this message translates to:
  /// **'Continue Offline (Local Only)'**
  String get continueOffline;

  /// No description provided for @reportsTitle.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get reportsTitle;

  /// No description provided for @reportsMonthlyStatement.
  ///
  /// In en, this message translates to:
  /// **'Monthly Statement'**
  String get reportsMonthlyStatement;

  /// No description provided for @reportsCashFlowTrend.
  ///
  /// In en, this message translates to:
  /// **'Cash Flow Trend'**
  String get reportsCashFlowTrend;

  /// No description provided for @reportsExpenseBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Expense Breakdown'**
  String get reportsExpenseBreakdown;

  /// No description provided for @reportsNetWorthTrend.
  ///
  /// In en, this message translates to:
  /// **'Net Worth Trend'**
  String get reportsNetWorthTrend;

  /// No description provided for @accountsArchivedSection.
  ///
  /// In en, this message translates to:
  /// **'Archived Accounts'**
  String get accountsArchivedSection;

  /// No description provided for @accountsIncludeInNetWorth.
  ///
  /// In en, this message translates to:
  /// **'Include in Net Worth'**
  String get accountsIncludeInNetWorth;

  /// No description provided for @accountsRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get accountsRestore;

  /// No description provided for @backupImportFromDevice.
  ///
  /// In en, this message translates to:
  /// **'Import .xlsx from Device'**
  String get backupImportFromDevice;

  /// No description provided for @backupImportCsv.
  ///
  /// In en, this message translates to:
  /// **'Import Bank / bKash CSV'**
  String get backupImportCsv;

  /// No description provided for @servicesSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search features & services...'**
  String get servicesSearchHint;

  /// No description provided for @servicesQuickActionsSection.
  ///
  /// In en, this message translates to:
  /// **'Quick Actions'**
  String get servicesQuickActionsSection;

  /// No description provided for @servicesEmptySearch.
  ///
  /// In en, this message translates to:
  /// **'No matching services found'**
  String get servicesEmptySearch;

  /// No description provided for @servicesClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get servicesClearSearch;

  /// No description provided for @servicesTransactions.
  ///
  /// In en, this message translates to:
  /// **'Activity Ledger'**
  String get servicesTransactions;

  /// No description provided for @servicesTransactionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Search & filter all transactions'**
  String get servicesTransactionsSubtitle;

  /// No description provided for @actionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get actionAdd;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get actionDuplicate;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get actionClear;

  /// No description provided for @actionSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get actionSearch;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// No description provided for @actionUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get actionUndo;

  /// No description provided for @actionBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get actionBack;

  /// No description provided for @actionNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get actionNext;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// No description provided for @actionConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get actionConfirm;

  /// No description provided for @actionMoreInfo.
  ///
  /// In en, this message translates to:
  /// **'More info'**
  String get actionMoreInfo;

  /// No description provided for @actionGotIt.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get actionGotIt;

  /// No description provided for @labelAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get labelAll;

  /// No description provided for @labelAllStatus.
  ///
  /// In en, this message translates to:
  /// **'All Status'**
  String get labelAllStatus;

  /// No description provided for @labelToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get labelToday;

  /// No description provided for @labelYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get labelYesterday;

  /// No description provided for @labelOf.
  ///
  /// In en, this message translates to:
  /// **'of'**
  String get labelOf;

  /// No description provided for @labelIn.
  ///
  /// In en, this message translates to:
  /// **'In'**
  String get labelIn;

  /// No description provided for @labelOut.
  ///
  /// In en, this message translates to:
  /// **'Out'**
  String get labelOut;

  /// No description provided for @labelNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get labelNone;

  /// No description provided for @labelSyncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync Now'**
  String get labelSyncNow;

  /// No description provided for @labelSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get labelSyncing;

  /// No description provided for @labelSyncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get labelSyncFailed;

  /// No description provided for @labelSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Signed out'**
  String get labelSignedOut;

  /// No description provided for @labelNotSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get labelNotSignedIn;

  /// No description provided for @homeShowBalances.
  ///
  /// In en, this message translates to:
  /// **'Show balances'**
  String get homeShowBalances;

  /// No description provided for @homeHideBalances.
  ///
  /// In en, this message translates to:
  /// **'Hide balances'**
  String get homeHideBalances;

  /// No description provided for @homeSyncTooltip.
  ///
  /// In en, this message translates to:
  /// **'Sync with Supabase'**
  String get homeSyncTooltip;

  /// No description provided for @homePayEmi.
  ///
  /// In en, this message translates to:
  /// **'Pay EMI'**
  String get homePayEmi;

  /// No description provided for @homeExpenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get homeExpenses;

  /// No description provided for @homeDebtPaid.
  ///
  /// In en, this message translates to:
  /// **'Debt Paid'**
  String get homeDebtPaid;

  /// No description provided for @homeNetCashFlow.
  ///
  /// In en, this message translates to:
  /// **'Net cash flow:'**
  String get homeNetCashFlow;

  /// No description provided for @homeSavedPct.
  ///
  /// In en, this message translates to:
  /// **'Saved {pct}%'**
  String homeSavedPct(int pct);

  /// No description provided for @homeBudgetWatchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Budget watch — 80% or more used'**
  String get homeBudgetWatchSubtitle;

  /// No description provided for @txnSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search description, category, notes…'**
  String get txnSearchHint;

  /// No description provided for @txnNoTransactions.
  ///
  /// In en, this message translates to:
  /// **'No transactions'**
  String get txnNoTransactions;

  /// No description provided for @txnNoTransactionsHint.
  ///
  /// In en, this message translates to:
  /// **'Tap + to add one, or adjust your filters.'**
  String get txnNoTransactionsHint;

  /// No description provided for @txnAccountFilter.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get txnAccountFilter;

  /// No description provided for @txnCategoryFilter.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get txnCategoryFilter;

  /// No description provided for @txnAllAccounts.
  ///
  /// In en, this message translates to:
  /// **'All accounts'**
  String get txnAllAccounts;

  /// No description provided for @txnAllCategories.
  ///
  /// In en, this message translates to:
  /// **'All categories'**
  String get txnAllCategories;

  /// No description provided for @txnSavingsPlus.
  ///
  /// In en, this message translates to:
  /// **'Savings +'**
  String get txnSavingsPlus;

  /// No description provided for @txnSavingsMinus.
  ///
  /// In en, this message translates to:
  /// **'Savings -'**
  String get txnSavingsMinus;

  /// No description provided for @txnDeleted.
  ///
  /// In en, this message translates to:
  /// **'Transaction deleted'**
  String get txnDeleted;

  /// No description provided for @quickAddFromAccount.
  ///
  /// In en, this message translates to:
  /// **'From account'**
  String get quickAddFromAccount;

  /// No description provided for @quickAddToAccount.
  ///
  /// In en, this message translates to:
  /// **'To account'**
  String get quickAddToAccount;

  /// No description provided for @quickAddAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get quickAddAmount;

  /// No description provided for @quickAddCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get quickAddCategory;

  /// No description provided for @quickAddLoan.
  ///
  /// In en, this message translates to:
  /// **'Loan'**
  String get quickAddLoan;

  /// No description provided for @quickAddSavingsGoal.
  ///
  /// In en, this message translates to:
  /// **'Savings goal'**
  String get quickAddSavingsGoal;

  /// No description provided for @quickAddDescriptionOptional.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get quickAddDescriptionOptional;

  /// No description provided for @quickAddDescriptionHint.
  ///
  /// In en, this message translates to:
  /// **'Lunch, rickshaw, salary…'**
  String get quickAddDescriptionHint;

  /// No description provided for @quickAddNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get quickAddNotes;

  /// No description provided for @quickAddAmountError.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount greater than zero.'**
  String get quickAddAmountError;

  /// No description provided for @quickAddSavedSyncing.
  ///
  /// In en, this message translates to:
  /// **'Saved & syncing to Supabase'**
  String get quickAddSavedSyncing;

  /// No description provided for @planAddLoan.
  ///
  /// In en, this message translates to:
  /// **'Add Loan'**
  String get planAddLoan;

  /// No description provided for @planAddGoal.
  ///
  /// In en, this message translates to:
  /// **'Add Goal'**
  String get planAddGoal;

  /// No description provided for @planAddBudgetLine.
  ///
  /// In en, this message translates to:
  /// **'Add Budget Line'**
  String get planAddBudgetLine;

  /// No description provided for @loansTitle.
  ///
  /// In en, this message translates to:
  /// **'Loans & EMIs'**
  String get loansTitle;

  /// No description provided for @loansEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No loans'**
  String get loansEmptyTitle;

  /// No description provided for @loansEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add a loan to track EMIs and payoff.'**
  String get loansEmptyMessage;

  /// No description provided for @loansPaidProgress.
  ///
  /// In en, this message translates to:
  /// **'Paid {paid}/{total}'**
  String loansPaidProgress(int paid, int total);

  /// No description provided for @savingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Savings Goals'**
  String get savingsTitle;

  /// No description provided for @savingsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No goals'**
  String get savingsEmptyTitle;

  /// No description provided for @savingsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add a savings goal to start tracking.'**
  String get savingsEmptyMessage;

  /// No description provided for @savingsGoalReached.
  ///
  /// In en, this message translates to:
  /// **'Goal reached 🎉'**
  String get savingsGoalReached;

  /// No description provided for @budgetEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No budget lines'**
  String get budgetEmptyTitle;

  /// No description provided for @budgetEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add a category budget to start tracking.'**
  String get budgetEmptyMessage;

  /// No description provided for @budgetLoadStandard.
  ///
  /// In en, this message translates to:
  /// **'Load Standard BDT Categories'**
  String get budgetLoadStandard;

  /// No description provided for @budgetLoadedStandard.
  ///
  /// In en, this message translates to:
  /// **'Loaded standard BDT budget categories'**
  String get budgetLoadedStandard;

  /// No description provided for @budgetSpent.
  ///
  /// In en, this message translates to:
  /// **'Spent'**
  String get budgetSpent;

  /// No description provided for @budgetRemaining.
  ///
  /// In en, this message translates to:
  /// **'Remaining'**
  String get budgetRemaining;

  /// No description provided for @budgetOverBy.
  ///
  /// In en, this message translates to:
  /// **'Over by '**
  String get budgetOverBy;

  /// No description provided for @budgetLeft.
  ///
  /// In en, this message translates to:
  /// **'Left: '**
  String get budgetLeft;

  /// No description provided for @budgetTransactions.
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get budgetTransactions;

  /// No description provided for @budgetEditTooltip.
  ///
  /// In en, this message translates to:
  /// **'Edit budget'**
  String get budgetEditTooltip;

  /// No description provided for @iouSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search person or notes…'**
  String get iouSearchHint;

  /// No description provided for @iouCloseSearch.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get iouCloseSearch;

  /// No description provided for @iouNoMatchTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching entries'**
  String get iouNoMatchTitle;

  /// No description provided for @iouNoMatchMessage.
  ///
  /// In en, this message translates to:
  /// **'Try switching your Pabo / Dibo or status filter.'**
  String get iouNoMatchMessage;

  /// No description provided for @iouResetFilters.
  ///
  /// In en, this message translates to:
  /// **'Reset Filters'**
  String get iouResetFilters;

  /// No description provided for @iouSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Pabo / Dibo Summary'**
  String get iouSummaryTitle;

  /// No description provided for @iouOwedToMe.
  ///
  /// In en, this message translates to:
  /// **'Owed to Me'**
  String get iouOwedToMe;

  /// No description provided for @iouIOwe.
  ///
  /// In en, this message translates to:
  /// **'I Owe'**
  String get iouIOwe;

  /// No description provided for @iouNetFormula.
  ///
  /// In en, this message translates to:
  /// **'Net (Pabo − Dibo)'**
  String get iouNetFormula;

  /// No description provided for @iouPaboShort.
  ///
  /// In en, this message translates to:
  /// **'Pabo'**
  String get iouPaboShort;

  /// No description provided for @iouDiboShort.
  ///
  /// In en, this message translates to:
  /// **'Dibo'**
  String get iouDiboShort;

  /// No description provided for @iouMarkAsPaidTitle.
  ///
  /// In en, this message translates to:
  /// **'Mark as Paid'**
  String get iouMarkAsPaidTitle;

  /// No description provided for @iouConfirmPaid.
  ///
  /// In en, this message translates to:
  /// **'Confirm Paid'**
  String get iouConfirmPaid;

  /// No description provided for @appLockTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock Taka Tracker'**
  String get appLockTitle;

  /// No description provided for @appLockPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter your 4-digit PIN'**
  String get appLockPrompt;

  /// No description provided for @appLockWrongPin.
  ///
  /// In en, this message translates to:
  /// **'Incorrect PIN. Try again.'**
  String get appLockWrongPin;

  /// No description provided for @appLockBiometricTooltip.
  ///
  /// In en, this message translates to:
  /// **'Unlock with biometrics'**
  String get appLockBiometricTooltip;

  /// No description provided for @appLockDeleteDigit.
  ///
  /// In en, this message translates to:
  /// **'Delete digit'**
  String get appLockDeleteDigit;

  /// No description provided for @settingsThemeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme Mode'**
  String get settingsThemeMode;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsThemeDark;

  /// No description provided for @settingsDisplayLanguage.
  ///
  /// In en, this message translates to:
  /// **'Display Language'**
  String get settingsDisplayLanguage;

  /// No description provided for @settingsNumberGrouping.
  ///
  /// In en, this message translates to:
  /// **'Number Grouping'**
  String get settingsNumberGrouping;

  /// No description provided for @settingsGroupingSouthAsian.
  ///
  /// In en, this message translates to:
  /// **'South-Asian'**
  String get settingsGroupingSouthAsian;

  /// No description provided for @settingsGroupingWestern.
  ///
  /// In en, this message translates to:
  /// **'Western'**
  String get settingsGroupingWestern;

  /// No description provided for @settingsPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get settingsPreview;

  /// No description provided for @settingsDefaultPrivacyMode.
  ///
  /// In en, this message translates to:
  /// **'Default Privacy Mode'**
  String get settingsDefaultPrivacyMode;

  /// No description provided for @settingsDefaultPrivacySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Mask currency figures as ৳ ••••••'**
  String get settingsDefaultPrivacySubtitle;

  /// No description provided for @settingsAppLockTitle.
  ///
  /// In en, this message translates to:
  /// **'App Lock (Biometric / PIN)'**
  String get settingsAppLockTitle;

  /// No description provided for @settingsAppLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Require a 4-digit PIN or biometrics to open the app'**
  String get settingsAppLockSubtitle;

  /// No description provided for @settingsTrackingReminders.
  ///
  /// In en, this message translates to:
  /// **'Tracking & Reminders'**
  String get settingsTrackingReminders;

  /// No description provided for @settingsTrackingStartDate.
  ///
  /// In en, this message translates to:
  /// **'Tracking Start Date'**
  String get settingsTrackingStartDate;

  /// No description provided for @settingsEmiLeadDays.
  ///
  /// In en, this message translates to:
  /// **'EMI Reminder Lead Days'**
  String get settingsEmiLeadDays;

  /// No description provided for @settingsSameDay.
  ///
  /// In en, this message translates to:
  /// **'Same day (0 days)'**
  String get settingsSameDay;

  /// No description provided for @settingsUpcomingReminders.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Scheduled Reminders'**
  String get settingsUpcomingReminders;

  /// No description provided for @settingsNoReminders.
  ///
  /// In en, this message translates to:
  /// **'No upcoming EMI, card, bill, or IOU reminders'**
  String get settingsNoReminders;

  /// No description provided for @settingsEnableNotifications.
  ///
  /// In en, this message translates to:
  /// **'Enable Notifications'**
  String get settingsEnableNotifications;

  /// No description provided for @settingsSendTestReminder.
  ///
  /// In en, this message translates to:
  /// **'Send Test Reminder'**
  String get settingsSendTestReminder;

  /// No description provided for @settingsSetFullName.
  ///
  /// In en, this message translates to:
  /// **'Set Full Name'**
  String get settingsSetFullName;

  /// No description provided for @settingsEditFullName.
  ///
  /// In en, this message translates to:
  /// **'Edit Full Name'**
  String get settingsEditFullName;

  /// No description provided for @settingsFullName.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get settingsFullName;

  /// No description provided for @settingsClearCacheTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear Local Cache & Re-sync'**
  String get settingsClearCacheTitle;

  /// No description provided for @settingsClearCacheSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reset local SQLite rows and pull a fresh copy from Supabase'**
  String get settingsClearCacheSubtitle;

  /// No description provided for @settingsClearAndResync.
  ///
  /// In en, this message translates to:
  /// **'Clear & Re-sync'**
  String get settingsClearAndResync;

  /// No description provided for @settingsAddBank.
  ///
  /// In en, this message translates to:
  /// **'Add Bank'**
  String get settingsAddBank;

  /// No description provided for @moreAccountsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Wallets, banks & cards'**
  String get moreAccountsSubtitle;

  /// No description provided for @moreLoansSubtitle.
  ///
  /// In en, this message translates to:
  /// **'EMIs & payoff schedule'**
  String get moreLoansSubtitle;

  /// No description provided for @moreSavingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Goals & projections'**
  String get moreSavingsSubtitle;

  /// No description provided for @moreBudgetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly limits vs spend'**
  String get moreBudgetSubtitle;

  /// No description provided for @moreRecurringSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Bills & salary rules'**
  String get moreRecurringSubtitle;

  /// No description provided for @moreCategoriesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Custom icons & tags'**
  String get moreCategoriesSubtitle;

  /// No description provided for @moreReportsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Charts & statements'**
  String get moreReportsSubtitle;

  /// No description provided for @moreSyncStatusSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Cloud status & history'**
  String get moreSyncStatusSubtitle;

  /// No description provided for @moreSyncNowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Push & pull latest changes'**
  String get moreSyncNowSubtitle;

  /// No description provided for @moreBackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Excel (.xlsx), CSV & PDF'**
  String get moreBackupSubtitle;

  /// No description provided for @moreAssumptionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'EMI & accounting rules'**
  String get moreAssumptionsSubtitle;

  /// No description provided for @moreSettingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Theme, language, lock & alerts'**
  String get moreSettingsSubtitle;

  /// No description provided for @moreChangePasswordSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Password & device sessions'**
  String get moreChangePasswordSubtitle;

  /// No description provided for @moreSignOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get moreSignOutTitle;

  /// No description provided for @moreSignOutMessage.
  ///
  /// In en, this message translates to:
  /// **'Local cached data on this device will be cleared. Your synced records remain safely stored in your Supabase account.'**
  String get moreSignOutMessage;

  /// No description provided for @moreFooter.
  ///
  /// In en, this message translates to:
  /// **'Taka Tracker • Personal Finance (BDT)'**
  String get moreFooter;

  /// No description provided for @syncHistory.
  ///
  /// In en, this message translates to:
  /// **'Sync History'**
  String get syncHistory;

  /// No description provided for @syncAutoSync.
  ///
  /// In en, this message translates to:
  /// **'Auto-sync'**
  String get syncAutoSync;

  /// No description provided for @syncAutoSyncSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Automatically sync local changes when back online'**
  String get syncAutoSyncSubtitle;

  /// No description provided for @syncStatusUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Synced & up to date'**
  String get syncStatusUpToDate;

  /// No description provided for @syncStatusReady.
  ///
  /// In en, this message translates to:
  /// **'Ready to sync'**
  String get syncStatusReady;

  /// No description provided for @syncStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Last sync failed'**
  String get syncStatusFailed;

  /// No description provided for @syncStatusConflicts.
  ///
  /// In en, this message translates to:
  /// **'Synced with conflicts'**
  String get syncStatusConflicts;

  /// No description provided for @syncNoHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'No sync history yet'**
  String get syncNoHistoryTitle;

  /// No description provided for @syncNoHistoryMessage.
  ///
  /// In en, this message translates to:
  /// **'Tap Sync Now to run your first cloud sync.'**
  String get syncNoHistoryMessage;

  /// No description provided for @backupExcelTitle.
  ///
  /// In en, this message translates to:
  /// **'Excel Workbook Backup (.xlsx)'**
  String get backupExcelTitle;

  /// No description provided for @backupExcelSubtitle.
  ///
  /// In en, this message translates to:
  /// **'9-sheet portable backup with lossless paisa precision'**
  String get backupExcelSubtitle;

  /// No description provided for @backupExportShare.
  ///
  /// In en, this message translates to:
  /// **'Export & Share .xlsx'**
  String get backupExportShare;

  /// No description provided for @backupSaveLocal.
  ///
  /// In en, this message translates to:
  /// **'Save Local Backup'**
  String get backupSaveLocal;

  /// No description provided for @backupPickCsv.
  ///
  /// In en, this message translates to:
  /// **'Pick CSV File'**
  String get backupPickCsv;

  /// No description provided for @backupRestoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore / Merge from .xlsx Backup'**
  String get backupRestoreTitle;

  /// No description provided for @backupRestoreSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Preview row counts and safely merge newer records'**
  String get backupRestoreSubtitle;

  /// No description provided for @backupPdfTitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly Financial Statement (PDF)'**
  String get backupPdfTitle;

  /// No description provided for @backupPreviewPrintPdf.
  ///
  /// In en, this message translates to:
  /// **'Preview / Print PDF'**
  String get backupPreviewPrintPdf;

  /// No description provided for @backupSharePdf.
  ///
  /// In en, this message translates to:
  /// **'Share PDF'**
  String get backupSharePdf;

  /// No description provided for @accountsTotalAssets.
  ///
  /// In en, this message translates to:
  /// **'Total Assets'**
  String get accountsTotalAssets;

  /// No description provided for @accountsCardOwed.
  ///
  /// In en, this message translates to:
  /// **'Card Owed'**
  String get accountsCardOwed;

  /// No description provided for @accountsExcludedNetWorth.
  ///
  /// In en, this message translates to:
  /// **'Excluded from Net Worth'**
  String get accountsExcludedNetWorth;

  /// No description provided for @accountsPayBill.
  ///
  /// In en, this message translates to:
  /// **'Pay Bill'**
  String get accountsPayBill;

  /// No description provided for @accountsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No accounts yet'**
  String get accountsEmptyTitle;

  /// No description provided for @accountsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add an account to start tracking money.'**
  String get accountsEmptyMessage;

  /// No description provided for @accountsAddAccount.
  ///
  /// In en, this message translates to:
  /// **'Add Account'**
  String get accountsAddAccount;

  /// No description provided for @accountCurrentBalance.
  ///
  /// In en, this message translates to:
  /// **'Current Balance'**
  String get accountCurrentBalance;

  /// No description provided for @accountArchived.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get accountArchived;

  /// No description provided for @accountReconcile.
  ///
  /// In en, this message translates to:
  /// **'Reconcile'**
  String get accountReconcile;

  /// No description provided for @accountNoActivity.
  ///
  /// In en, this message translates to:
  /// **'This account has no activity yet.'**
  String get accountNoActivity;

  /// No description provided for @accountEditTooltip.
  ///
  /// In en, this message translates to:
  /// **'Edit account'**
  String get accountEditTooltip;

  /// No description provided for @accountNotFound.
  ///
  /// In en, this message translates to:
  /// **'Account not found'**
  String get accountNotFound;

  /// No description provided for @accountNotFoundMessage.
  ///
  /// In en, this message translates to:
  /// **'It may have been deleted.'**
  String get accountNotFoundMessage;

  /// No description provided for @accountHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'History ({count})'**
  String accountHistoryTitle(int count);

  /// No description provided for @accountRestored.
  ///
  /// In en, this message translates to:
  /// **'Restored {name}.'**
  String accountRestored(String name);

  /// No description provided for @accountBalanceMatches.
  ///
  /// In en, this message translates to:
  /// **'Balance already matches — no change.'**
  String get accountBalanceMatches;

  /// No description provided for @accountReconciledSyncing.
  ///
  /// In en, this message translates to:
  /// **'Balance reconciled & syncing'**
  String get accountReconciledSyncing;

  /// No description provided for @accountReconcileTitle.
  ///
  /// In en, this message translates to:
  /// **'Reconcile balance'**
  String get accountReconcileTitle;

  /// No description provided for @accountReconcileAmountOwed.
  ///
  /// In en, this message translates to:
  /// **'Current amount owed (৳)'**
  String get accountReconcileAmountOwed;

  /// No description provided for @accountReconcileActualBalance.
  ///
  /// In en, this message translates to:
  /// **'Actual balance'**
  String get accountReconcileActualBalance;

  /// No description provided for @accountReconcileCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current: {amount}'**
  String accountReconcileCurrent(String amount);

  /// No description provided for @accountReconcileOwedHelper.
  ///
  /// In en, this message translates to:
  /// **'Enter what the statement says you owe (0 or more)'**
  String get accountReconcileOwedHelper;

  /// No description provided for @accountReconcileZeroHelper.
  ///
  /// In en, this message translates to:
  /// **'You can also enter 0'**
  String get accountReconcileZeroHelper;

  /// No description provided for @accountReconcileInvalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount.'**
  String get accountReconcileInvalidAmount;

  /// No description provided for @accountReconcileNegativeOwed.
  ///
  /// In en, this message translates to:
  /// **'Enter 0 or a positive amount owed.'**
  String get accountReconcileNegativeOwed;

  /// No description provided for @categoriesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No categories'**
  String get categoriesEmptyTitle;

  /// No description provided for @categoriesEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add a category to organize transactions.'**
  String get categoriesEmptyMessage;

  /// No description provided for @categoriesSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get categoriesSystem;

  /// No description provided for @categoriesCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get categoriesCustom;

  /// No description provided for @categoriesBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get categoriesBoth;

  /// No description provided for @recurringEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No recurring rules'**
  String get recurringEmptyTitle;

  /// No description provided for @recurringEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Add a bill or salary to automate tracking.'**
  String get recurringEmptyMessage;

  /// No description provided for @recurringDueNow.
  ///
  /// In en, this message translates to:
  /// **'Due now'**
  String get recurringDueNow;

  /// No description provided for @recurringUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get recurringUpcoming;

  /// No description provided for @reportsExportPdf.
  ///
  /// In en, this message translates to:
  /// **'Export Monthly PDF'**
  String get reportsExportPdf;

  /// No description provided for @reportsTrendRange.
  ///
  /// In en, this message translates to:
  /// **'Trend range'**
  String get reportsTrendRange;

  /// No description provided for @reportsDebtPaid.
  ///
  /// In en, this message translates to:
  /// **'Debt Paid'**
  String get reportsDebtPaid;

  /// No description provided for @reportsNetCashFlow.
  ///
  /// In en, this message translates to:
  /// **'Net Cash Flow'**
  String get reportsNetCashFlow;

  /// No description provided for @reportsSavedNet.
  ///
  /// In en, this message translates to:
  /// **'Saved Net'**
  String get reportsSavedNet;

  /// No description provided for @reportsLeftAfterSavings.
  ///
  /// In en, this message translates to:
  /// **'Left After Savings'**
  String get reportsLeftAfterSavings;

  /// No description provided for @reportsSavingsRate.
  ///
  /// In en, this message translates to:
  /// **'Savings Rate'**
  String get reportsSavingsRate;

  /// No description provided for @authTagline.
  ///
  /// In en, this message translates to:
  /// **'Offline-first BDT finance synced to your Supabase account'**
  String get authTagline;

  /// No description provided for @authCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get authCreateAccount;

  /// No description provided for @authEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmail;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm Password'**
  String get authConfirmPassword;

  /// No description provided for @authResetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get authResetPassword;

  /// No description provided for @authSendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send Reset Link'**
  String get authSendResetLink;

  /// No description provided for @changePasswordAccountSecurity.
  ///
  /// In en, this message translates to:
  /// **'Account Security'**
  String get changePasswordAccountSecurity;

  /// No description provided for @changePasswordCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current Password'**
  String get changePasswordCurrent;

  /// No description provided for @changePasswordNew.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get changePasswordNew;

  /// No description provided for @changePasswordConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm New Password'**
  String get changePasswordConfirm;

  /// No description provided for @changePasswordSignOutOthers.
  ///
  /// In en, this message translates to:
  /// **'Sign out other devices'**
  String get changePasswordSignOutOthers;

  /// No description provided for @changePasswordSignOutOthersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Revoke active sessions on your other phones'**
  String get changePasswordSignOutOthersSubtitle;

  /// No description provided for @changePasswordUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update Password'**
  String get changePasswordUpdate;

  /// No description provided for @onboardingSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip Setup'**
  String get onboardingSkip;

  /// No description provided for @onboardingPreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get onboardingPreferences;

  /// No description provided for @onboardingBudgets.
  ///
  /// In en, this message translates to:
  /// **'Budgets'**
  String get onboardingBudgets;

  /// No description provided for @onboardingFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish & Go to Dashboard'**
  String get onboardingFinish;

  /// No description provided for @onboardingWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Taka Tracker'**
  String get onboardingWelcome;

  /// No description provided for @onboardingLivePreview.
  ///
  /// In en, this message translates to:
  /// **'Live Preview'**
  String get onboardingLivePreview;

  /// No description provided for @onboardingSetupAccounts.
  ///
  /// In en, this message translates to:
  /// **'Set Up Your Accounts (BDT)'**
  String get onboardingSetupAccounts;

  /// No description provided for @onboardingBudgetStarter.
  ///
  /// In en, this message translates to:
  /// **'Monthly Budget Starter'**
  String get onboardingBudgetStarter;

  /// No description provided for @assumptionsHeading.
  ///
  /// In en, this message translates to:
  /// **'How Taka Tracker Calculates Your Numbers'**
  String get assumptionsHeading;

  /// No description provided for @assumptionsIntro.
  ///
  /// In en, this message translates to:
  /// **'Every figure is derived deterministically from your accounts, loans, goals, and transactions. Active tracking start date: {date}.'**
  String assumptionsIntro(String date);

  /// No description provided for @assumptionsEmiTitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly EMIs'**
  String get assumptionsEmiTitle;

  /// No description provided for @assumptionsEmiBody.
  ///
  /// In en, this message translates to:
  /// **'Each loan is treated as a monthly EMI installment. Remaining installments decrease by 1 for each linked Debt Payment transaction on or after your Tracking Start Date. If an EMI amount actually covers several months, edit the loan to record the correct monthly installment.'**
  String get assumptionsEmiBody;

  /// No description provided for @assumptionsCycleTitle.
  ///
  /// In en, this message translates to:
  /// **'Cycle Obligations vs Historical Expenses'**
  String get assumptionsCycleTitle;

  /// No description provided for @assumptionsCycleBody.
  ///
  /// In en, this message translates to:
  /// **'Safe-to-Spend deducts upcoming next-cycle obligations (credit card owed, EMIs due within 30 days, and recurring bills due within 30 days) from your liquid Cash & Bank balance. That next-cycle total is separate from historical monthly expenses shown in Activity, Budget, and Reports.'**
  String get assumptionsCycleBody;

  /// No description provided for @assumptionsTrackingTitle.
  ///
  /// In en, this message translates to:
  /// **'Tracking Start Date & Opening Balances'**
  String get assumptionsTrackingTitle;

  /// No description provided for @assumptionsTrackingBody.
  ///
  /// In en, this message translates to:
  /// **'Each account starts from its Opening Balance on the Tracking Start Date (credit cards use a negative opening balance for amount currently owed). Current balances, loan installments paid, and dashboard snapshots reconcile from that anchor forward.'**
  String get assumptionsTrackingBody;

  /// No description provided for @assumptionsTransferTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfer Neutrality'**
  String get assumptionsTransferTitle;

  /// No description provided for @assumptionsTransferBody.
  ///
  /// In en, this message translates to:
  /// **'Transfers between your own accounts (such as Bank → Cash, Bank → mobile wallet, or paying off a Credit Card bill from Bank) adjust both account balances accurately without inflating monthly Income or Expense totals.'**
  String get assumptionsTransferBody;

  /// No description provided for @assumptionsEditLoans.
  ///
  /// In en, this message translates to:
  /// **'Edit Loans'**
  String get assumptionsEditLoans;

  /// No description provided for @assumptionsEditAccounts.
  ///
  /// In en, this message translates to:
  /// **'Edit Accounts'**
  String get assumptionsEditAccounts;

  /// No description provided for @assumptionsChangeStartDate.
  ///
  /// In en, this message translates to:
  /// **'Change Start Date'**
  String get assumptionsChangeStartDate;

  /// No description provided for @appLockTooManyAttempts.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in {seconds}s.'**
  String appLockTooManyAttempts(int seconds);

  /// No description provided for @breakdownTitle.
  ///
  /// In en, this message translates to:
  /// **'How this is calculated'**
  String get breakdownTitle;

  /// No description provided for @breakdownCardOverpayment.
  ///
  /// In en, this message translates to:
  /// **'Card Overpayment Credit'**
  String get breakdownCardOverpayment;

  /// No description provided for @breakdownEarmarkedSavings.
  ///
  /// In en, this message translates to:
  /// **'Earmarked Savings'**
  String get breakdownEarmarkedSavings;

  /// No description provided for @breakdownEmiCommitments.
  ///
  /// In en, this message translates to:
  /// **'EMI Commitments'**
  String get breakdownEmiCommitments;

  /// No description provided for @breakdownEmiCommitmentsNote.
  ///
  /// In en, this message translates to:
  /// **'Remaining scheduled installments'**
  String get breakdownEmiCommitmentsNote;

  /// No description provided for @breakdownSafeToSpendTitle.
  ///
  /// In en, this message translates to:
  /// **'Safe to Spend (30 days)'**
  String get breakdownSafeToSpendTitle;

  /// No description provided for @breakdownEmisDue30d.
  ///
  /// In en, this message translates to:
  /// **'EMIs Due (overdue + 30d)'**
  String get breakdownEmisDue30d;

  /// No description provided for @breakdownRecurringBills30d.
  ///
  /// In en, this message translates to:
  /// **'Recurring Bills (overdue + 30d)'**
  String get breakdownRecurringBills30d;

  /// No description provided for @breakdownSavingsExcludedNote.
  ///
  /// In en, this message translates to:
  /// **'Earmarked savings goals are excluded from Safe to Spend.'**
  String get breakdownSavingsExcludedNote;

  /// No description provided for @breakdownViewAssumptions.
  ///
  /// In en, this message translates to:
  /// **'View Tracking Assumptions'**
  String get breakdownViewAssumptions;

  /// No description provided for @settingsAppUpdatesSection.
  ///
  /// In en, this message translates to:
  /// **'App & Updates'**
  String get settingsAppUpdatesSection;

  /// No description provided for @settingsCheckForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for Updates'**
  String get settingsCheckForUpdates;

  /// No description provided for @settingsCurrentVersion.
  ///
  /// In en, this message translates to:
  /// **'Current version: {version}'**
  String settingsCurrentVersion(String version);

  /// No description provided for @settingsUpdateAvailableSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Update available: {version}'**
  String settingsUpdateAvailableSubtitle(String version);

  /// No description provided for @settingsUpdatesAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'In-app updates are available on Android'**
  String get settingsUpdatesAndroidOnly;

  /// No description provided for @updateUpToDate.
  ///
  /// In en, this message translates to:
  /// **'You\'re on the latest version ({version}).'**
  String updateUpToDate(String version);

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not check for updates.'**
  String get updateCheckFailed;

  /// No description provided for @updateDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Available'**
  String get updateDialogTitle;

  /// No description provided for @updateWhatsNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get updateWhatsNew;

  /// No description provided for @updateNoReleaseNotes.
  ///
  /// In en, this message translates to:
  /// **'Bug fixes and performance improvements.'**
  String get updateNoReleaseNotes;

  /// No description provided for @updateButtonNow.
  ///
  /// In en, this message translates to:
  /// **'Update Now'**
  String get updateButtonNow;

  /// No description provided for @updateButtonLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateButtonLater;

  /// No description provided for @updateButtonSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip this version'**
  String get updateButtonSkip;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading update…'**
  String get updateDownloading;

  /// No description provided for @updateReadyToInstall.
  ///
  /// In en, this message translates to:
  /// **'Download complete. Tap Install if the prompt didn\'t open.'**
  String get updateReadyToInstall;

  /// No description provided for @updateButtonInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get updateButtonInstall;

  /// No description provided for @updateButtonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get updateButtonRetry;

  /// No description provided for @updateInstallPermissionHint.
  ///
  /// In en, this message translates to:
  /// **'If prompted, allow Taka Tracker to install apps from this source.'**
  String get updateInstallPermissionHint;

  /// No description provided for @quickAddSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Record a transaction and instantly update your account balances.'**
  String get quickAddSubtitle;

  /// No description provided for @quickAddTypeHelpExpense.
  ///
  /// In en, this message translates to:
  /// **'Deducts from your account and counts toward monthly spending & budgets.'**
  String get quickAddTypeHelpExpense;

  /// No description provided for @quickAddTypeHelpIncome.
  ///
  /// In en, this message translates to:
  /// **'Adds to your account and counts toward monthly income.'**
  String get quickAddTypeHelpIncome;

  /// No description provided for @quickAddTypeHelpTransfer.
  ///
  /// In en, this message translates to:
  /// **'Moves money between your accounts without changing monthly income or expense.'**
  String get quickAddTypeHelpTransfer;

  /// No description provided for @quickAddTypeHelpEmi.
  ///
  /// In en, this message translates to:
  /// **'Deducts from your account and counts as 1 paid installment on the linked loan.'**
  String get quickAddTypeHelpEmi;

  /// No description provided for @quickAddTypeHelpSavings.
  ///
  /// In en, this message translates to:
  /// **'Moves money between your account and a savings goal (earmarked out of Safe-to-Spend).'**
  String get quickAddTypeHelpSavings;

  /// No description provided for @quickAddAmountHelper.
  ///
  /// In en, this message translates to:
  /// **'+৳ chips add to the current amount; typing or tapping updates the live preview.'**
  String get quickAddAmountHelper;

  /// No description provided for @quickAddFromAccountHelper.
  ///
  /// In en, this message translates to:
  /// **'Money leaves this account.'**
  String get quickAddFromAccountHelper;

  /// No description provided for @quickAddToAccountHelper.
  ///
  /// In en, this message translates to:
  /// **'Money arrives in this account.'**
  String get quickAddToAccountHelper;

  /// No description provided for @quickAddTransferFromHelper.
  ///
  /// In en, this message translates to:
  /// **'The transfer leaves this account.'**
  String get quickAddTransferFromHelper;

  /// No description provided for @quickAddTransferToHelper.
  ///
  /// In en, this message translates to:
  /// **'The transfer arrives in this account.'**
  String get quickAddTransferToHelper;

  /// No description provided for @quickAddCategoryHelper.
  ///
  /// In en, this message translates to:
  /// **'Powers your monthly Budgets and Reports.'**
  String get quickAddCategoryHelper;

  /// No description provided for @quickAddLoanHelper.
  ///
  /// In en, this message translates to:
  /// **'Auto-fills the monthly EMI and counts as 1 paid installment.'**
  String get quickAddLoanHelper;

  /// No description provided for @quickAddSavingsHelper.
  ///
  /// In en, this message translates to:
  /// **'Deposit earmarks savings from Safe-to-Spend; Withdraw returns money to your account.'**
  String get quickAddSavingsHelper;

  /// No description provided for @quickAddSavingsGoalHelper.
  ///
  /// In en, this message translates to:
  /// **'Savings for this goal are earmarked out of Safe-to-Spend.'**
  String get quickAddSavingsGoalHelper;

  /// No description provided for @quickAddTransactionDate.
  ///
  /// In en, this message translates to:
  /// **'Transaction Date'**
  String get quickAddTransactionDate;

  /// No description provided for @quickAddDateHelper.
  ///
  /// In en, this message translates to:
  /// **'Decides which month\'s budget and report this entry belongs to; EMIs count on or after your Tracking Start Date.'**
  String get quickAddDateHelper;

  /// No description provided for @quickAddDescriptionHelper.
  ///
  /// In en, this message translates to:
  /// **'Leave blank to show the Category, or <Loan> EMI for loan payments.'**
  String get quickAddDescriptionHelper;

  /// No description provided for @quickAddNotesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Receipt #, shop name, or memo'**
  String get quickAddNotesHint;

  /// No description provided for @quickAddNotesHelper.
  ///
  /// In en, this message translates to:
  /// **'Searchable in Activity.'**
  String get quickAddNotesHelper;

  /// No description provided for @quickAddImpactEnterAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount to preview how this entry changes your balances.'**
  String get quickAddImpactEnterAmount;

  /// No description provided for @quickAddImpactChooseAccount.
  ///
  /// In en, this message translates to:
  /// **'Pick an account to preview how this entry changes your balances.'**
  String get quickAddImpactChooseAccount;

  /// No description provided for @quickAddImpactChooseToAccount.
  ///
  /// In en, this message translates to:
  /// **'Pick a destination account to preview the transfer.'**
  String get quickAddImpactChooseToAccount;

  /// No description provided for @quickAddImpactExpense.
  ///
  /// In en, this message translates to:
  /// **'{account} -{amount} • counts toward {category}'**
  String quickAddImpactExpense(String account, String amount, String category);

  /// No description provided for @quickAddImpactExpenseNoCategory.
  ///
  /// In en, this message translates to:
  /// **'{account} -{amount} • counts toward monthly spending'**
  String quickAddImpactExpenseNoCategory(String account, String amount);

  /// No description provided for @quickAddImpactIncome.
  ///
  /// In en, this message translates to:
  /// **'{account} +{amount} • counts toward monthly income'**
  String quickAddImpactIncome(String account, String amount);

  /// No description provided for @quickAddImpactTransfer.
  ///
  /// In en, this message translates to:
  /// **'{from} -{amount} → {to} +{amount} • neutral to monthly spend'**
  String quickAddImpactTransfer(String from, String amount, String to);

  /// No description provided for @quickAddImpactEmi.
  ///
  /// In en, this message translates to:
  /// **'{account} -{amount} • 1 paid installment on {loan}'**
  String quickAddImpactEmi(String account, String amount, String loan);

  /// No description provided for @quickAddImpactEmiNoLoan.
  ///
  /// In en, this message translates to:
  /// **'{account} -{amount} • counts as 1 paid installment'**
  String quickAddImpactEmiNoLoan(String account, String amount);

  /// No description provided for @quickAddImpactSavingsDeposit.
  ///
  /// In en, this message translates to:
  /// **'{account} -{amount} → {goal} • earmarked out of Safe-to-Spend'**
  String quickAddImpactSavingsDeposit(
      String account, String amount, String goal);

  /// No description provided for @quickAddImpactSavingsDepositNoGoal.
  ///
  /// In en, this message translates to:
  /// **'{account} -{amount} • earmarked out of Safe-to-Spend'**
  String quickAddImpactSavingsDepositNoGoal(String account, String amount);

  /// No description provided for @quickAddImpactSavingsWithdrawal.
  ///
  /// In en, this message translates to:
  /// **'{account} +{amount} ← {goal} • returns to Safe-to-Spend'**
  String quickAddImpactSavingsWithdrawal(
      String account, String amount, String goal);

  /// No description provided for @quickAddImpactSavingsWithdrawalNoGoal.
  ///
  /// In en, this message translates to:
  /// **'{account} +{amount} • returns to Safe-to-Spend'**
  String quickAddImpactSavingsWithdrawalNoGoal(String account, String amount);

  /// No description provided for @accountFormAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Account'**
  String get accountFormAddTitle;

  /// No description provided for @accountFormEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Account'**
  String get accountFormEditTitle;

  /// No description provided for @accountFormSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Balance = Opening Balance + Money In − Money Out'**
  String get accountFormSubtitle;

  /// No description provided for @accountFormNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. BRAC Bank, Cash, bKash'**
  String get accountFormNameHint;

  /// No description provided for @accountFormNameHelperAdd.
  ///
  /// In en, this message translates to:
  /// **'Use a clear name you\'ll recognize in pickers.'**
  String get accountFormNameHelperAdd;

  /// No description provided for @accountFormNameHelperEdit.
  ///
  /// In en, this message translates to:
  /// **'Renaming automatically updates linked transactions.'**
  String get accountFormNameHelperEdit;

  /// No description provided for @accountFormTypeCashHelper.
  ///
  /// In en, this message translates to:
  /// **'Liquid cash in hand. Counts toward Cash & Bank.'**
  String get accountFormTypeCashHelper;

  /// No description provided for @accountFormTypeBankHelper.
  ///
  /// In en, this message translates to:
  /// **'Liquid money in a bank account. Counts toward Cash & Bank.'**
  String get accountFormTypeBankHelper;

  /// No description provided for @accountFormTypeWalletHelper.
  ///
  /// In en, this message translates to:
  /// **'Liquid money in a mobile wallet. Counts toward Cash & Bank.'**
  String get accountFormTypeWalletHelper;

  /// No description provided for @accountFormTypeCardHelper.
  ///
  /// In en, this message translates to:
  /// **'Tracks the amount you owe, credit limit and payment reminders. Never auto-picked as a default.'**
  String get accountFormTypeCardHelper;

  /// No description provided for @accountFormOpeningBalanceHelper.
  ///
  /// In en, this message translates to:
  /// **'Starting balance on your Tracking Start Date; negative means overdraft.'**
  String get accountFormOpeningBalanceHelper;

  /// No description provided for @accountFormCardOwedHelper.
  ///
  /// In en, this message translates to:
  /// **'What you currently owe on this card; enter a positive amount.'**
  String get accountFormCardOwedHelper;

  /// No description provided for @accountFormBalanceInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'Opening Balance & Tracking Start Date'**
  String get accountFormBalanceInfoTitle;

  /// No description provided for @accountFormBalanceInfoBody.
  ///
  /// In en, this message translates to:
  /// **'This is the account\'s balance on your Tracking Start Date. Enter a negative amount if the account was overdrawn.'**
  String get accountFormBalanceInfoBody;

  /// No description provided for @accountFormBalanceInfoExample.
  ///
  /// In en, this message translates to:
  /// **'Tracking starts 1 Jan with ৳5,000 in the bank → enter 5000.'**
  String get accountFormBalanceInfoExample;

  /// No description provided for @accountFormCardInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'Credit Card Amount Owed'**
  String get accountFormCardInfoTitle;

  /// No description provided for @accountFormCardInfoBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the positive amount you currently owe. It is stored as a negative balance, reducing Net Position and Safe-to-Spend.'**
  String get accountFormCardInfoBody;

  /// No description provided for @accountFormCardInfoExample.
  ///
  /// In en, this message translates to:
  /// **'You owe ৳18,212 → enter 18212.'**
  String get accountFormCardInfoExample;

  /// No description provided for @accountFormCreditLimitHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 150000'**
  String get accountFormCreditLimitHint;

  /// No description provided for @accountFormCreditLimitHelper.
  ///
  /// In en, this message translates to:
  /// **'Unlocks Credit Utilization % and Available Credit.'**
  String get accountFormCreditLimitHelper;

  /// No description provided for @accountFormStatementDayHelper.
  ///
  /// In en, this message translates to:
  /// **'Bill closing day for this card.'**
  String get accountFormStatementDayHelper;

  /// No description provided for @accountFormDueDayHelper.
  ///
  /// In en, this message translates to:
  /// **'Triggers card-due reminders and Safe-to-Spend alerts.'**
  String get accountFormDueDayHelper;

  /// No description provided for @accountFormNotesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Last 4 digits, branch, or note'**
  String get accountFormNotesHint;

  /// No description provided for @accountFormCardImpact.
  ///
  /// In en, this message translates to:
  /// **'Owed balance reduces Net Position and Safe-to-Spend.'**
  String get accountFormCardImpact;

  /// No description provided for @loanFormSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Track monthly EMIs, and let Taka Tracker count down installments automatically as you log payments.'**
  String get loanFormSubtitle;

  /// No description provided for @loanFormNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Car Loan, iPhone EMI, bKash Loan'**
  String get loanFormNameHint;

  /// No description provided for @loanFormNameHelper.
  ///
  /// In en, this message translates to:
  /// **'Used to link EMI transactions; renaming updates linked payments.'**
  String get loanFormNameHelper;

  /// No description provided for @loanFormEmiHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 8000'**
  String get loanFormEmiHint;

  /// No description provided for @loanFormEmiHelper.
  ///
  /// In en, this message translates to:
  /// **'This is a single month\'s installment (not the total principal) and prefills the Quick Add EMI amount.'**
  String get loanFormEmiHelper;

  /// No description provided for @loanFormInstallmentsHelper.
  ///
  /// In en, this message translates to:
  /// **'Anchored to your Tracking Start Date and automatically decreases by 1 whenever you log a linked EMI transaction.'**
  String get loanFormInstallmentsHelper;

  /// No description provided for @loanFormInstallmentsInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'Installments Remaining'**
  String get loanFormInstallmentsInfoTitle;

  /// No description provided for @loanFormInstallmentsInfoBody.
  ///
  /// In en, this message translates to:
  /// **'This countdown starts from your Tracking Start Date. Each linked EMI payment logged in Quick Add reduces it by 1 automatically, so don\'t manually decrement after paying.'**
  String get loanFormInstallmentsInfoBody;

  /// No description provided for @loanFormInstallmentsInfoExample.
  ///
  /// In en, this message translates to:
  /// **'12 installments left, 1 deducted per EMI payment → after 3 payments it shows 9.'**
  String get loanFormInstallmentsInfoExample;

  /// No description provided for @loanFormFinalDueLabel.
  ///
  /// In en, this message translates to:
  /// **'Final due'**
  String get loanFormFinalDueLabel;

  /// No description provided for @loanFormFirstDueLabel.
  ///
  /// In en, this message translates to:
  /// **'First due date'**
  String get loanFormFirstDueLabel;

  /// No description provided for @loanFormFirstDueCaption.
  ///
  /// In en, this message translates to:
  /// **'Subsequent due dates advance monthly (clamped to month-end) and drive due-soon and overdue reminders.'**
  String get loanFormFirstDueCaption;

  /// No description provided for @loanFormNotesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Bank/lender name, loan account #, or terms'**
  String get loanFormNotesHint;

  /// No description provided for @recurringFormAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Recurring'**
  String get recurringFormAddTitle;

  /// No description provided for @recurringFormEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Recurring'**
  String get recurringFormEditTitle;

  /// No description provided for @recurringFormSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Automate recurring bills and salary so they are logged with one tap — or automatically when due.'**
  String get recurringFormSubtitle;

  /// No description provided for @recurringFormTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Rule type'**
  String get recurringFormTypeLabel;

  /// No description provided for @recurringFormTypeExpenseHelper.
  ///
  /// In en, this message translates to:
  /// **'Expense rules due within 30 days reduce Safe-to-Spend.'**
  String get recurringFormTypeExpenseHelper;

  /// No description provided for @recurringFormTypeIncomeHelper.
  ///
  /// In en, this message translates to:
  /// **'Income rules track expected salary and other inflows.'**
  String get recurringFormTypeIncomeHelper;

  /// No description provided for @recurringFormTitleHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. House Rent, Internet Bill, Salary'**
  String get recurringFormTitleHint;

  /// No description provided for @recurringFormTitleHelper.
  ///
  /// In en, this message translates to:
  /// **'Used as the transaction description when logged.'**
  String get recurringFormTitleHelper;

  /// No description provided for @recurringFormAmountHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 15000'**
  String get recurringFormAmountHint;

  /// No description provided for @recurringFormAmountHelper.
  ///
  /// In en, this message translates to:
  /// **'Default amount logged each cycle.'**
  String get recurringFormAmountHelper;

  /// No description provided for @recurringFormCategoryHelper.
  ///
  /// In en, this message translates to:
  /// **'Auto-filtered by Expense/Income and applied when logged.'**
  String get recurringFormCategoryHelper;

  /// No description provided for @recurringFormFromAccount.
  ///
  /// In en, this message translates to:
  /// **'From account'**
  String get recurringFormFromAccount;

  /// No description provided for @recurringFormToAccount.
  ///
  /// In en, this message translates to:
  /// **'To account'**
  String get recurringFormToAccount;

  /// No description provided for @recurringFormAccountExpenseHelper.
  ///
  /// In en, this message translates to:
  /// **'This account is debited each time the rule is logged.'**
  String get recurringFormAccountExpenseHelper;

  /// No description provided for @recurringFormAccountIncomeHelper.
  ///
  /// In en, this message translates to:
  /// **'This account is credited each time the rule is logged.'**
  String get recurringFormAccountIncomeHelper;

  /// No description provided for @recurringFormFrequencyHelper.
  ///
  /// In en, this message translates to:
  /// **'Weekly = +7 days, Monthly = +1 month, Yearly = +1 year.'**
  String get recurringFormFrequencyHelper;

  /// No description provided for @recurringFormDayOfMonthHint.
  ///
  /// In en, this message translates to:
  /// **'1–31'**
  String get recurringFormDayOfMonthHint;

  /// No description provided for @recurringFormDayOfMonthHelper.
  ///
  /// In en, this message translates to:
  /// **'Optional anchor day; keeps monthly and yearly rules from drifting.'**
  String get recurringFormDayOfMonthHelper;

  /// No description provided for @recurringFormDayInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'Day of Month (Anchoring)'**
  String get recurringFormDayInfoTitle;

  /// No description provided for @recurringFormDayInfoBody.
  ///
  /// In en, this message translates to:
  /// **'This day keeps the rule on the same date each cycle. Short months are clamped, then the original day is restored on the next month.'**
  String get recurringFormDayInfoBody;

  /// No description provided for @recurringFormDayInfoExample.
  ///
  /// In en, this message translates to:
  /// **'Day 31 → 31 Jan, 28 Feb, 31 Mar — no permanent drift.'**
  String get recurringFormDayInfoExample;

  /// No description provided for @recurringFormNextDueLabel.
  ///
  /// In en, this message translates to:
  /// **'Next due date'**
  String get recurringFormNextDueLabel;

  /// No description provided for @recurringFormNextDueHelper.
  ///
  /// In en, this message translates to:
  /// **'The next date this rule will be logged; advances automatically after each log.'**
  String get recurringFormNextDueHelper;

  /// No description provided for @recurringFormAutoLog.
  ///
  /// In en, this message translates to:
  /// **'Auto-log when due'**
  String get recurringFormAutoLog;

  /// No description provided for @recurringFormAutoLogOnSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Automatically logs the transaction when you open the app on/after the due date.'**
  String get recurringFormAutoLogOnSubtitle;

  /// No description provided for @recurringFormAutoLogOffSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shows a 1-tap Log button in Action Required instead.'**
  String get recurringFormAutoLogOffSubtitle;

  /// No description provided for @recurringFormImpactEnterDetails.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount and pick an account to preview this schedule.'**
  String get recurringFormImpactEnterDetails;

  /// No description provided for @recurringFormImpactExpense.
  ///
  /// In en, this message translates to:
  /// **'<amount> leaves <account> on <date>, then repeats <frequency>.'**
  String get recurringFormImpactExpense;

  /// No description provided for @recurringFormImpactIncome.
  ///
  /// In en, this message translates to:
  /// **'<amount> arrives in <account> on <date>, then repeats <frequency>.'**
  String get recurringFormImpactIncome;

  /// No description provided for @savingsFormEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Goal'**
  String get savingsFormEditTitle;

  /// No description provided for @savingsFormSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set a savings goal. Earmarked savings are excluded from Safe-to-Spend so your goal stays protected.'**
  String get savingsFormSubtitle;

  /// No description provided for @savingsFormNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Emergency Fund, Laptop, Hajj Fund'**
  String get savingsFormNameHint;

  /// No description provided for @savingsFormTargetHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 100000'**
  String get savingsFormTargetHint;

  /// No description provided for @savingsFormTargetHelper.
  ///
  /// In en, this message translates to:
  /// **'The total amount you want to reach.'**
  String get savingsFormTargetHelper;

  /// No description provided for @savingsFormOpeningHint.
  ///
  /// In en, this message translates to:
  /// **'0'**
  String get savingsFormOpeningHint;

  /// No description provided for @savingsFormOpeningHelper.
  ///
  /// In en, this message translates to:
  /// **'Starting balance already set aside before tracking.'**
  String get savingsFormOpeningHelper;

  /// No description provided for @savingsFormOpeningInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'Already Saved (Opening Balance)'**
  String get savingsFormOpeningInfoTitle;

  /// No description provided for @savingsFormOpeningInfoBody.
  ///
  /// In en, this message translates to:
  /// **'This is money set aside for the goal before you started tracking. Future Save Deposits add on top, and Withdrawals subtract from it.'**
  String get savingsFormOpeningInfoBody;

  /// No description provided for @savingsFormOpeningInfoExample.
  ///
  /// In en, this message translates to:
  /// **'Already saved ৳20,000 → enter 20000; later deposits add to it.'**
  String get savingsFormOpeningInfoExample;

  /// No description provided for @savingsFormTargetDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Target date'**
  String get savingsFormTargetDateLabel;

  /// No description provided for @savingsFormTargetDateHelper.
  ///
  /// In en, this message translates to:
  /// **'Used to calculate your required monthly savings pace.'**
  String get savingsFormTargetDateHelper;

  /// No description provided for @savingsFormImpactReached.
  ///
  /// In en, this message translates to:
  /// **'Goal already reached!'**
  String get savingsFormImpactReached;

  /// No description provided for @savingsFormImpactEnterTarget.
  ///
  /// In en, this message translates to:
  /// **'Enter a target amount to see your monthly savings pace.'**
  String get savingsFormImpactEnterTarget;

  /// No description provided for @savingsFormImpactMonthly.
  ///
  /// In en, this message translates to:
  /// **'Save about <amount>/month for <months> months to reach <goal>.'**
  String get savingsFormImpactMonthly;

  /// No description provided for @budgetFormSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set a monthly spending cap per expense category; it resets on the 1st of every month.'**
  String get budgetFormSubtitle;

  /// No description provided for @budgetFormCategoryHelper.
  ///
  /// In en, this message translates to:
  /// **'One budget cap per expense category, across all accounts.'**
  String get budgetFormCategoryHelper;

  /// No description provided for @budgetFormAmountHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 15000'**
  String get budgetFormAmountHint;

  /// No description provided for @budgetFormAmountHelper.
  ///
  /// In en, this message translates to:
  /// **'Drives monthly progress bars and OK / Watch / Over status alerts.'**
  String get budgetFormAmountHelper;

  /// No description provided for @categoryFormSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Group transactions, monthly budgets, and report charts.'**
  String get categoryFormSubtitle;

  /// No description provided for @categoryFormPreviewPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Category name'**
  String get categoryFormPreviewPlaceholder;

  /// No description provided for @categoryFormNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Coffee, Freelance, Medical'**
  String get categoryFormNameHint;

  /// No description provided for @categoryFormNameHelperAdd.
  ///
  /// In en, this message translates to:
  /// **'Shown on transactions, budgets, and report charts.'**
  String get categoryFormNameHelperAdd;

  /// No description provided for @categoryFormNameHelperEdit.
  ///
  /// In en, this message translates to:
  /// **'Renaming automatically updates past transactions, budgets, and recurring rules.'**
  String get categoryFormNameHelperEdit;

  /// No description provided for @categoryFormKindHelper.
  ///
  /// In en, this message translates to:
  /// **'Controls whether this category appears in Expense, Income, or both forms.'**
  String get categoryFormKindHelper;

  /// No description provided for @categoryFormIconHelper.
  ///
  /// In en, this message translates to:
  /// **'The icon shown in activity rows and reports.'**
  String get categoryFormIconHelper;

  /// No description provided for @categoryFormColorLabel.
  ///
  /// In en, this message translates to:
  /// **'Badge color'**
  String get categoryFormColorLabel;

  /// No description provided for @categoryFormColorHelper.
  ///
  /// In en, this message translates to:
  /// **'Appears on badges, the expense donut chart, and budget bars.'**
  String get categoryFormColorHelper;

  /// No description provided for @iouFormSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Informal Pabo/Dibo tracking — it does NOT change your Cash or Bank balances.'**
  String get iouFormSubtitle;

  /// No description provided for @iouFormDirectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get iouFormDirectionLabel;

  /// No description provided for @iouFormPaboHelper.
  ///
  /// In en, this message translates to:
  /// **'Pabo = money owed TO you, added to Total Pabo.'**
  String get iouFormPaboHelper;

  /// No description provided for @iouFormDiboHelper.
  ///
  /// In en, this message translates to:
  /// **'Dibo = money YOU owe, added to Total Dibo.'**
  String get iouFormDiboHelper;

  /// No description provided for @iouFormPersonHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Rahim, Office colleague'**
  String get iouFormPersonHint;

  /// No description provided for @iouFormPersonHelper.
  ///
  /// In en, this message translates to:
  /// **'Tap a recent person chip below to reuse the exact spelling.'**
  String get iouFormPersonHelper;

  /// No description provided for @iouFormAmountHint.
  ///
  /// In en, this message translates to:
  /// **'0'**
  String get iouFormAmountHint;

  /// No description provided for @iouFormAmountHelper.
  ///
  /// In en, this message translates to:
  /// **'Tap the quick + chips to add to the amount.'**
  String get iouFormAmountHelper;

  /// No description provided for @iouFormGivenDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Given date'**
  String get iouFormGivenDateLabel;

  /// No description provided for @iouFormTakenDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Taken date'**
  String get iouFormTakenDateLabel;

  /// No description provided for @iouFormGivenHelper.
  ///
  /// In en, this message translates to:
  /// **'Records when the money actually changed hands.'**
  String get iouFormGivenHelper;

  /// No description provided for @iouFormDueLabel.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get iouFormDueLabel;

  /// No description provided for @iouFormDueHelper.
  ///
  /// In en, this message translates to:
  /// **'Optional; triggers Overdue highlights and reminders.'**
  String get iouFormDueHelper;

  /// No description provided for @iouFormPaidLabel.
  ///
  /// In en, this message translates to:
  /// **'Paid date'**
  String get iouFormPaidLabel;

  /// No description provided for @iouFormPaidHelper.
  ///
  /// In en, this message translates to:
  /// **'When this entry was settled.'**
  String get iouFormPaidHelper;

  /// No description provided for @iouFormNotesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Dinner split, bus fare, short-term borrow'**
  String get iouFormNotesHint;

  /// No description provided for @iouFormImpact.
  ///
  /// In en, this message translates to:
  /// **'Saving updates Pabo/Dibo totals only and does not alter Cash/Bank balances (use Quick Add to adjust accounts).'**
  String get iouFormImpact;

  /// No description provided for @iouMarkPaidHelper.
  ///
  /// In en, this message translates to:
  /// **'Settling marks this entry Paid without changing Cash/Bank balances.'**
  String get iouMarkPaidHelper;

  /// No description provided for @iouPartial.
  ///
  /// In en, this message translates to:
  /// **'Partial'**
  String get iouPartial;

  /// No description provided for @iouAddPayment.
  ///
  /// In en, this message translates to:
  /// **'Add Payment'**
  String get iouAddPayment;

  /// No description provided for @iouPaymentHistory.
  ///
  /// In en, this message translates to:
  /// **'Payment History'**
  String get iouPaymentHistory;

  /// No description provided for @iouManagePayments.
  ///
  /// In en, this message translates to:
  /// **'Manage Payments'**
  String get iouManagePayments;

  /// No description provided for @iouPaidSoFar.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get iouPaidSoFar;

  /// No description provided for @iouRemaining.
  ///
  /// In en, this message translates to:
  /// **'Remaining'**
  String get iouRemaining;

  /// No description provided for @iouPaymentDate.
  ///
  /// In en, this message translates to:
  /// **'Payment Date'**
  String get iouPaymentDate;

  /// No description provided for @iouPaymentAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Payment Amount'**
  String get iouPaymentAmountLabel;

  /// No description provided for @iouPaymentNotesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. bKash, Cash, 1st installment'**
  String get iouPaymentNotesHint;

  /// No description provided for @iouRecordPayment.
  ///
  /// In en, this message translates to:
  /// **'Record Payment'**
  String get iouRecordPayment;

  /// No description provided for @iouFullRemaining.
  ///
  /// In en, this message translates to:
  /// **'Full remaining'**
  String get iouFullRemaining;

  /// No description provided for @iouHalfRemaining.
  ///
  /// In en, this message translates to:
  /// **'Half'**
  String get iouHalfRemaining;

  /// No description provided for @iouNoPaymentsYet.
  ///
  /// In en, this message translates to:
  /// **'No payments recorded yet.'**
  String get iouNoPaymentsYet;

  /// No description provided for @iouPaymentImpact.
  ///
  /// In en, this message translates to:
  /// **'Recording a payment updates Pabo/Dibo remaining balance only and does not alter Cash/Bank balances.'**
  String get iouPaymentImpact;

  /// No description provided for @iouDeletePaymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete payment?'**
  String get iouDeletePaymentTitle;

  /// No description provided for @iouDeletePaymentConfirm.
  ///
  /// In en, this message translates to:
  /// **'Removing this payment will add its amount back to the remaining balance.'**
  String get iouDeletePaymentConfirm;

  /// No description provided for @iouReopenWithPaymentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Mark as unpaid?'**
  String get iouReopenWithPaymentsTitle;

  /// No description provided for @iouReopenWithPaymentsBody.
  ///
  /// In en, this message translates to:
  /// **'This entry has recorded payments. Marking unpaid will clear all recorded payments. To remove only one payment, open Payment History instead.'**
  String get iouReopenWithPaymentsBody;

  /// No description provided for @accountReconcileIntro.
  ///
  /// In en, this message translates to:
  /// **'Reconciliation logs a neutral Balance Adjustment transaction today, so historical Net Worth and monthly Income/Expense stay untouched.'**
  String get accountReconcileIntro;

  /// No description provided for @accountReconcileImpactNone.
  ///
  /// In en, this message translates to:
  /// **'Matches current balance — no adjustment needed'**
  String get accountReconcileImpactNone;

  /// No description provided for @accountReconcileImpactAdjust.
  ///
  /// In en, this message translates to:
  /// **'Will log Balance Adjustment: {delta}'**
  String accountReconcileImpactAdjust(String delta);

  /// No description provided for @csvImportTargetAccountHelper.
  ///
  /// In en, this message translates to:
  /// **'All imported rows will be added to this account.'**
  String get csvImportTargetAccountHelper;

  /// No description provided for @csvImportHeaderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Skip row 1 if it contains column names (e.g. Date, Description, Amount).'**
  String get csvImportHeaderSubtitle;

  /// No description provided for @csvImportSplitSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Turn ON if your bank CSV has separate withdrawal and deposit columns.'**
  String get csvImportSplitSubtitle;

  /// No description provided for @csvImportSplitInfoTitle.
  ///
  /// In en, this message translates to:
  /// **'Signed Amount vs Debit/Credit'**
  String get csvImportSplitInfoTitle;

  /// No description provided for @csvImportSplitInfoBody.
  ///
  /// In en, this message translates to:
  /// **'Single Amount: one signed column where negative is an Expense and positive is Income. Split: two columns where withdrawals and deposits appear separately — turn this ON when your bank uses Debit/Credit columns.'**
  String get csvImportSplitInfoBody;

  /// No description provided for @csvImportSplitInfoExample.
  ///
  /// In en, this message translates to:
  /// **'Split: Debit 500 (expense), Credit 1,200 (income).'**
  String get csvImportSplitInfoExample;

  /// No description provided for @csvImportDateHelper.
  ///
  /// In en, this message translates to:
  /// **'Transaction date (supports DD/MM/YYYY, YYYY-MM-DD, etc.).'**
  String get csvImportDateHelper;

  /// No description provided for @csvImportDescriptionHelper.
  ///
  /// In en, this message translates to:
  /// **'Merchant or narration text (optional).'**
  String get csvImportDescriptionHelper;

  /// No description provided for @csvImportAmountHelper.
  ///
  /// In en, this message translates to:
  /// **'Negative values import as Expense, positive as Income (unless Type column is set).'**
  String get csvImportAmountHelper;

  /// No description provided for @csvImportDebitHelper.
  ///
  /// In en, this message translates to:
  /// **'Withdrawals or expenses taken out of the account.'**
  String get csvImportDebitHelper;

  /// No description provided for @csvImportCreditHelper.
  ///
  /// In en, this message translates to:
  /// **'Deposits or income paid into the account.'**
  String get csvImportCreditHelper;

  /// No description provided for @csvImportTypeHelper.
  ///
  /// In en, this message translates to:
  /// **'Overrides amount sign when values say Debit/Expense or Credit/Income.'**
  String get csvImportTypeHelper;

  /// No description provided for @csvImportCategoryHelper.
  ///
  /// In en, this message translates to:
  /// **'Leave as None to auto-assign default categories.'**
  String get csvImportCategoryHelper;

  /// No description provided for @authFullNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Tanvir Ahmed'**
  String get authFullNameHint;

  /// No description provided for @authFullNameHelper.
  ///
  /// In en, this message translates to:
  /// **'Shown in your profile and settings'**
  String get authFullNameHelper;

  /// No description provided for @authEmailHint.
  ///
  /// In en, this message translates to:
  /// **'name@example.com'**
  String get authEmailHint;

  /// No description provided for @authEmailHelper.
  ///
  /// In en, this message translates to:
  /// **'Used for cloud sync sign-in and password recovery'**
  String get authEmailHelper;

  /// No description provided for @authPasswordHelperRegister.
  ///
  /// In en, this message translates to:
  /// **'At least 6 characters'**
  String get authPasswordHelperRegister;

  /// No description provided for @authPasswordHelperSignIn.
  ///
  /// In en, this message translates to:
  /// **'Enter your account password'**
  String get authPasswordHelperSignIn;

  /// No description provided for @authConfirmPasswordHelper.
  ///
  /// In en, this message translates to:
  /// **'Re-enter your password to confirm'**
  String get authConfirmPasswordHelper;

  /// No description provided for @authOfflineCaption.
  ///
  /// In en, this message translates to:
  /// **'Data stays on this device only. You can sign in anytime later to sync.'**
  String get authOfflineCaption;

  /// No description provided for @changePasswordCurrentHelper.
  ///
  /// In en, this message translates to:
  /// **'Verifies your identity before updating'**
  String get changePasswordCurrentHelper;

  /// No description provided for @changePasswordNewHelper.
  ///
  /// In en, this message translates to:
  /// **'Min 6 characters — mix uppercase, numbers & symbols for Strong'**
  String get changePasswordNewHelper;

  /// No description provided for @changePasswordConfirmHelper.
  ///
  /// In en, this message translates to:
  /// **'Re-enter your new password to match'**
  String get changePasswordConfirmHelper;

  /// No description provided for @settingsTrackingStartHelper.
  ///
  /// In en, this message translates to:
  /// **'Anchor date for opening balances & loan EMI counts'**
  String get settingsTrackingStartHelper;

  /// No description provided for @settingsLeadDaysSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Applies to EMI, credit card, recurring bill, and IOU due reminders.'**
  String get settingsLeadDaysSubtitle;

  /// No description provided for @settingsMainBankHelper.
  ///
  /// In en, this message translates to:
  /// **'Used as default source account for income, transfers, EMIs, and savings'**
  String get settingsMainBankHelper;

  /// No description provided for @settingsPinStorageNote.
  ///
  /// In en, this message translates to:
  /// **'Stored only on this device — not synced to cloud'**
  String get settingsPinStorageNote;

  /// No description provided for @settingsFullNameHelper.
  ///
  /// In en, this message translates to:
  /// **'Displayed in your Profile and Sync screens'**
  String get settingsFullNameHelper;

  /// No description provided for @onboardingCashBalanceHelper.
  ///
  /// In en, this message translates to:
  /// **'Money currently in your wallet — enter 0 if unsure'**
  String get onboardingCashBalanceHelper;

  /// No description provided for @onboardingBankNameHelper.
  ///
  /// In en, this message translates to:
  /// **'Primary = default account for salary, EMIs & savings; editable anytime'**
  String get onboardingBankNameHelper;

  /// No description provided for @onboardingBankBalanceHelper.
  ///
  /// In en, this message translates to:
  /// **'Current balance in this bank — 0 or negative overdraft is fine'**
  String get onboardingBankBalanceHelper;

  /// No description provided for @onboardingWalletNameHelper.
  ///
  /// In en, this message translates to:
  /// **'Name of your mobile wallet (editable anytime)'**
  String get onboardingWalletNameHelper;

  /// No description provided for @onboardingWalletHelper.
  ///
  /// In en, this message translates to:
  /// **'Current balance in bKash, Nagad, or Rocket'**
  String get onboardingWalletHelper;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
