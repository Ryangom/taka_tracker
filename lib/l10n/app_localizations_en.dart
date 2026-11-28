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
  String get quickAddTitle => 'Quick Add';

  @override
  String get quickAddSave => 'Save';

  @override
  String get quickAddSaveAndAnother => 'Save & add another';

  @override
  String get dashboardNetPosition => 'Net Position';

  @override
  String get dashboardCashAndBank => 'Cash & Bank';

  @override
  String get dashboardCardOwed => 'Credit Card Owed';

  @override
  String get dashboardEmiOutstanding => 'EMI Outstanding';

  @override
  String get dashboardSavings => 'Savings';

  @override
  String get transactionsEmpty => 'No transactions yet. Tap + to add one.';

  @override
  String get syncWiredInPhase4 => 'Sync wired up in Phase 4';

  @override
  String get statusCleared => 'Cleared';

  @override
  String get statusOverdue => 'Overdue';

  @override
  String get statusDueSoon => 'Due soon';

  @override
  String get statusOnTrack => 'On track';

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
}
