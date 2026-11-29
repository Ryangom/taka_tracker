import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/calculators/account_calculator.dart';
import '../../domain/calculators/loan_calculator.dart';
import '../../domain/calculators/money_format.dart';
import '../../domain/entities/entities.dart';
import '../../presentation/providers.dart' show BudgetWatchItem;

enum ReminderKind { emi, creditCard, recurring, iou, budget }

class ScheduledReminder {
  const ScheduledReminder({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.scheduledAt,
    required this.dueDate,
  });

  final int id; // stable positive 31-bit int derived from entity id
  final ReminderKind kind;
  final String title;
  final String body;
  final DateTime scheduledAt; // 09:00 local/UTC on (dueDate - leadDays)
  final DateTime dueDate;
}

class ReminderPlan {
  const ReminderPlan._();

  static List<ScheduledReminder> compute({
    required Iterable<LoanView> loans,
    required Iterable<AccountView> accounts,
    required Iterable<TxnView> txns,
    required DateTime trackingStart,
    required int leadDays,
    required DateTime now,
    Iterable<RecurringRuleView> recurringRules = const [],
    Iterable<IouView> ious = const [],
    Iterable<BudgetWatchItem> budgetWatch = const [],
    String grouping = 'en_IN',
  }) {
    final safeLead = leadDays.clamp(0, 30);
    const loanCalc = LoanCalculator();
    const accCalc = AccountCalculator();
    final dateFmt = DateFormat('d MMM yyyy');
    final reminders = <ScheduledReminder>[];

    for (final loan in loans) {
      final paid = loanCalc.paid(loan, txns, trackingStart);
      final next = loanCalc.nextDue(loan, paid);
      if (next == null) continue;

      final scheduledAt = _scheduledAt(next, safeLead, isUtc: now.isUtc);
      if (!scheduledAt.isAfter(now)) continue;

      final amountStr = MoneyFormat.takaWhole(
        loan.monthlyEmi,
        grouping: grouping,
      );
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.emi, loan.id),
          kind: ReminderKind.emi,
          title: '${loan.name} EMI due soon',
          body: '$amountStr due on ${dateFmt.format(next)}',
          scheduledAt: scheduledAt,
          dueDate: next,
        ),
      );
    }

    for (final account in accounts) {
      if (!account.type.isCreditCard || account.dueDay == null) continue;

      final owed = accCalc.cardOwed(account, txns);
      if (owed <= 0) continue;

      final due = accCalc.nextCardDueDate(account, now);
      if (due == null) continue;

      final scheduledAt = _scheduledAt(due, safeLead, isUtc: now.isUtc);
      if (!scheduledAt.isAfter(now)) continue;

      final amountStr = MoneyFormat.takaWhole(owed, grouping: grouping);
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.creditCard, account.id),
          kind: ReminderKind.creditCard,
          title: '${account.name} bill due soon',
          body: '$amountStr owed — due on ${dateFmt.format(due)}',
          scheduledAt: scheduledAt,
          dueDate: due,
        ),
      );
    }

    for (final rule in recurringRules) {
      if (!rule.isExpense) continue;

      final scheduledAt = _scheduledAt(
        rule.nextDueDate,
        safeLead,
        isUtc: now.isUtc,
      );
      if (!scheduledAt.isAfter(now)) continue;

      final amountStr = MoneyFormat.takaWhole(rule.amount, grouping: grouping);
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.recurring, rule.id),
          kind: ReminderKind.recurring,
          title: '${rule.title} bill due soon',
          body: '$amountStr due on ${dateFmt.format(rule.nextDueDate)}',
          scheduledAt: scheduledAt,
          dueDate: rule.nextDueDate,
        ),
      );
    }

    for (final iou in ious) {
      final due = iou.dueDate;
      if (iou.isPaid || due == null) continue;

      final scheduledAt = _scheduledAt(due, safeLead, isUtc: now.isUtc);
      if (!scheduledAt.isAfter(now)) continue;

      final amountStr = MoneyFormat.takaWhole(iou.amount, grouping: grouping);
      final title = iou.isPabo
          ? 'Collect $amountStr from ${iou.personName}'
          : 'Repay $amountStr to ${iou.personName}';
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.iou, iou.id),
          kind: ReminderKind.iou,
          title: title,
          body: 'Due on ${dateFmt.format(due)}',
          scheduledAt: scheduledAt,
          dueDate: due,
        ),
      );
    }

    for (final item in budgetWatch) {
      if (item.pctUsed < 0.8) continue;

      final scheduledAt = _nextBudgetAlertTime(now);
      final dueDate = now.isUtc
          ? DateTime.utc(scheduledAt.year, scheduledAt.month, scheduledAt.day)
          : DateTime(scheduledAt.year, scheduledAt.month, scheduledAt.day);
      final title = item.pctUsed >= 1.0
          ? '${item.line.category} budget exceeded'
          : '${item.line.category} budget at ${(item.pctUsed * 100).round()}%';
      final spentStr = MoneyFormat.takaWhole(item.spent, grouping: grouping);
      final budgetStr = MoneyFormat.takaWhole(
        item.line.monthlyBudget,
        grouping: grouping,
      );
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.budget, item.line.id),
          kind: ReminderKind.budget,
          title: title,
          body: '$spentStr of $budgetStr spent this month',
          scheduledAt: scheduledAt,
          dueDate: dueDate,
        ),
      );
    }

    reminders.sort((a, b) {
      final cmp = a.scheduledAt.compareTo(b.scheduledAt);
      if (cmp != 0) return cmp;
      return a.id.compareTo(b.id);
    });
    return reminders;
  }

  static DateTime _nextBudgetAlertTime(DateTime now) {
    final todayEvening = now.isUtc
        ? DateTime.utc(now.year, now.month, now.day, 20)
        : DateTime(now.year, now.month, now.day, 20);
    if (now.isBefore(todayEvening)) {
      return todayEvening;
    }
    final tomorrow = DateTime.utc(now.year, now.month, now.day)
        .add(const Duration(days: 1));
    return now.isUtc
        ? DateTime.utc(tomorrow.year, tomorrow.month, tomorrow.day, 9)
        : DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9);
  }

  static DateTime _scheduledAt(
    DateTime dueDate,
    int safeLead, {
    required bool isUtc,
  }) {
    final remindDay = DateTime.utc(dueDate.year, dueDate.month, dueDate.day)
        .subtract(Duration(days: safeLead));
    return isUtc
        ? DateTime.utc(remindDay.year, remindDay.month, remindDay.day, 9)
        : DateTime(remindDay.year, remindDay.month, remindDay.day, 9);
  }

  /// Stable positive 31-bit integer ID derived via FNV-1a from kind + entity id.
  static int _stableId(ReminderKind kind, String entityId) {
    final key = '${kind.name}:$entityId';
    var hash = 0x811c9dc5;
    for (final codeUnit in key.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final id = hash & 0x7fffffff;
    return id == 0 ? 1 : id;
  }
}

class ReminderNotificationService {
  ReminderNotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _channelId = 'taka_tracker_reminders';
  static const String _channelName = 'Payment Reminders';
  static const String _channelDescription =
      'Upcoming loan EMI and credit card bill reminders';
  static const int _testNotificationId = 999999;

  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
  );

  final FlutterLocalNotificationsPlugin _plugin;
  bool _timeZonesInitialized = false;

  void _ensureTimeZonesInitialized() {
    if (_timeZonesInitialized) return;
    try {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
      _timeZonesInitialized = true;
    } catch (_) {
      // Fallback safely if timezone database fails to load.
    }
  }

  Future<void> initialize() async {
    _ensureTimeZonesInitialized();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
      macOS: DarwinInitializationSettings(),
    );
    try {
      await _plugin.initialize(settings);
    } on MissingPluginException {
      // Safe no-op in tests and unsupported environments.
    } on PlatformException {
      // Ignore platform initialization failures gracefully.
    }
  }

  Future<bool> requestPermissions() async {
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        final granted = await android.requestNotificationsPermission();
        return granted ?? true;
      }

      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final granted = await ios.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }

      final macos = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      if (macos != null) {
        final granted = await macos.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }

      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> syncReminders(List<ScheduledReminder> reminders) async {
    _ensureTimeZonesInitialized();
    await cancelAll();

    for (final reminder in reminders) {
      final scheduledDate = _toTzDateTime(reminder.scheduledAt);
      try {
        await _plugin.zonedSchedule(
          reminder.id,
          reminder.title,
          reminder.body,
          scheduledDate,
          _notificationDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } on MissingPluginException {
        return;
      } on PlatformException {
        // Skip scheduling failure on unsupported/restricted devices.
      }
    }
  }

  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } on MissingPluginException {
      // Safe no-op in tests.
    } on PlatformException {
      // Ignore platform errors.
    }
  }

  Future<void> sendTestReminder() async {
    try {
      await _plugin.show(
        _testNotificationId,
        'Taka Tracker Reminder Test',
        'EMI and credit card due-date reminders are enabled.',
        _notificationDetails,
      );
    } on MissingPluginException {
      // Safe no-op in tests.
    } on PlatformException {
      // Ignore platform errors.
    }
  }

  tz.TZDateTime _toTzDateTime(DateTime dt) {
    if (dt.isUtc) {
      return tz.TZDateTime.from(dt, tz.local);
    }
    return tz.TZDateTime(
      tz.local,
      dt.year,
      dt.month,
      dt.day,
      dt.hour,
      dt.minute,
      dt.second,
    );
  }
}
