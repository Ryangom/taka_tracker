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
