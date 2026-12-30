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

enum ReminderKind { emi, creditCard, recurring, iou, budget, todo }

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

  bool sameScheduleAs(ScheduledReminder other) {
    return id == other.id &&
        kind == other.kind &&
        title == other.title &&
        body == other.body &&
        scheduledAt.toUtc() == other.scheduledAt.toUtc() &&
        dueDate.toUtc() == other.dueDate.toUtc();
  }
}

class ReminderSyncDiff {
  const ReminderSyncDiff({required this.toCancel, required this.toSchedule});

  final List<int> toCancel;
  final List<ScheduledReminder> toSchedule;

  bool get isEmpty => toCancel.isEmpty && toSchedule.isEmpty;
}

class ReminderPlan {
  const ReminderPlan._();

  static const List<String> _bnMonths = [
    'জানুয়ারি',
    'ফেব্রুয়ারি',
    'মার্চ',
    'এপ্রিল',
    'মে',
    'জুন',
    'জুলাই',
    'আগস্ট',
    'সেপ্টেম্বর',
    'অক্টোবর',
    'নভেম্বর',
    'ডিসেম্বর',
  ];

  static ReminderSyncDiff diff(
    Iterable<ScheduledReminder> previous,
    Iterable<ScheduledReminder> next,
  ) {
    final prevById = <int, ScheduledReminder>{
      for (final item in previous) item.id: item,
    };
    final nextIds = <int>{};
    final toSchedule = <ScheduledReminder>[];

    for (final item in next) {
      nextIds.add(item.id);
      final prev = prevById[item.id];
      if (prev == null || !prev.sameScheduleAs(item)) {
        toSchedule.add(item);
      }
    }

    final toCancel = <int>[
      for (final id in prevById.keys)
        if (!nextIds.contains(id)) id,
    ];

    return ReminderSyncDiff(toCancel: toCancel, toSchedule: toSchedule);
  }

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
    Iterable<TodoTaskView> todos = const [],
    String grouping = 'en_IN',
    String localeCode = 'en',
    bool banglaDigits = false,
  }) {
    final safeLead = leadDays.clamp(0, 30);
    const loanCalc = LoanCalculator();
    const accCalc = AccountCalculator();
    final dateFmt = DateFormat('d MMM yyyy');
    final timeFmt = DateFormat('h:mm a');
    final isBangla = localeCode == 'bn';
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
        banglaDigits: banglaDigits,
      );
      final dateStr = _formatDate(
        next,
        dateFmt,
        isBangla: isBangla,
        banglaDigits: banglaDigits,
      );
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.emi, loan.id),
          kind: ReminderKind.emi,
          title: isBangla
              ? '${loan.name} ইএমআই শীঘ্রই পরিশোধযোগ্য'
              : '${loan.name} EMI due soon',
          body: isBangla
              ? '$dateStr তারিখে $amountStr পরিশোধ করতে হবে'
              : '$amountStr due on $dateStr',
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

      final amountStr = MoneyFormat.takaWhole(
        owed,
        grouping: grouping,
        banglaDigits: banglaDigits,
      );
      final dateStr = _formatDate(
        due,
        dateFmt,
        isBangla: isBangla,
        banglaDigits: banglaDigits,
      );
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.creditCard, account.id),
          kind: ReminderKind.creditCard,
          title: isBangla
              ? '${account.name} বিল শীঘ্রই পরিশোধযোগ্য'
              : '${account.name} bill due soon',
          body: isBangla
              ? '$amountStr বকেয়া — $dateStr তারিখে পরিশোধযোগ্য'
              : '$amountStr owed — due on $dateStr',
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

      final amountStr = MoneyFormat.takaWhole(
        rule.amount,
        grouping: grouping,
        banglaDigits: banglaDigits,
      );
      final dateStr = _formatDate(
        rule.nextDueDate,
        dateFmt,
        isBangla: isBangla,
        banglaDigits: banglaDigits,
      );
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.recurring, rule.id),
          kind: ReminderKind.recurring,
          title: isBangla
              ? '${rule.title} বিল শীঘ্রই পরিশোধযোগ্য'
              : '${rule.title} bill due soon',
          body: isBangla
              ? '$dateStr তারিখে $amountStr পরিশোধযোগ্য'
              : '$amountStr due on $dateStr',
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

      final amountStr = MoneyFormat.takaWhole(
        iou.remainingAmount,
        grouping: grouping,
        banglaDigits: banglaDigits,
      );
      final dateStr = _formatDate(
        due,
        dateFmt,
        isBangla: isBangla,
        banglaDigits: banglaDigits,
      );
      final title = isBangla
          ? (iou.isPabo
              ? '${iou.personName}-এর কাছ থেকে $amountStr পাবো'
              : '${iou.personName}-কে $amountStr দিবো')
          : (iou.isPabo
              ? 'Collect $amountStr from ${iou.personName}'
              : 'Repay $amountStr to ${iou.personName}');
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.iou, iou.id),
          kind: ReminderKind.iou,
          title: title,
          body: isBangla ? 'নির্ধারিত তারিখ: $dateStr' : 'Due on $dateStr',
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
      final rawPct = (item.pctUsed * 100).round().toString();
      final pctStr =
          banglaDigits ? MoneyFormat.toBanglaDigits(rawPct) : rawPct;
      final title = isBangla
          ? (item.pctUsed >= 1.0
              ? '${item.line.category} বাজেট সীমা অতিক্রম করেছে'
              : '${item.line.category} বাজেটের $pctStr% খরচ হয়েছে')
          : (item.pctUsed >= 1.0
              ? '${item.line.category} budget exceeded'
              : '${item.line.category} budget at $pctStr%');
      final spentStr = MoneyFormat.takaWhole(
        item.spent,
        grouping: grouping,
        banglaDigits: banglaDigits,
      );
      final budgetStr = MoneyFormat.takaWhole(
        item.line.monthlyBudget,
        grouping: grouping,
        banglaDigits: banglaDigits,
      );
      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.budget, item.line.id),
          kind: ReminderKind.budget,
          title: title,
          body: isBangla
              ? 'এই মাসে $budgetStr-এর মধ্যে $spentStr খরচ হয়েছে'
              : '$spentStr of $budgetStr spent this month',
          scheduledAt: scheduledAt,
          dueDate: dueDate,
        ),
      );
    }

    for (final task in todos) {
      final rawDue = task.dueDate;
      if (task.isDone || rawDue == null) continue;

      final minuteOfDay = task.dueTimeMinutes?.clamp(0, 1439);
      final hour = minuteOfDay != null ? minuteOfDay ~/ 60 : 9;
      final minute = minuteOfDay != null ? minuteOfDay % 60 : 0;

      final scheduledAt = now.isUtc
          ? DateTime.utc(rawDue.year, rawDue.month, rawDue.day, hour, minute)
          : DateTime(rawDue.year, rawDue.month, rawDue.day, hour, minute);
      if (!scheduledAt.isAfter(now)) continue;

      final dueDate = now.isUtc
          ? DateTime.utc(rawDue.year, rawDue.month, rawDue.day)
          : DateTime(rawDue.year, rawDue.month, rawDue.day);
      final dateStr = _formatDate(
        dueDate,
        dateFmt,
        isBangla: isBangla,
        banglaDigits: banglaDigits,
      );
      final rawTime = timeFmt.format(DateTime(2000, 1, 1, hour, minute));
      final timeStr =
          banglaDigits ? MoneyFormat.toBanglaDigits(rawTime) : rawTime;
      final whenStr = minuteOfDay != null ? '$dateStr, $timeStr' : dateStr;
      final notes = task.notes?.trim();
      final dueLabel = isBangla ? 'নির্ধারিত: $whenStr' : 'Due $whenStr';
      final body =
          (notes != null && notes.isNotEmpty) ? '$dueLabel — $notes' : dueLabel;

      reminders.add(
        ScheduledReminder(
          id: _stableId(ReminderKind.todo, task.id),
          kind: ReminderKind.todo,
          title:
              isBangla ? 'করণীয়: ${task.title}' : 'To-Do due: ${task.title}',
          body: body,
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

  static String _formatDate(
    DateTime date,
    DateFormat enFmt, {
    required bool isBangla,
    required bool banglaDigits,
  }) {
    final raw = isBangla
        ? '${date.day} ${_bnMonths[date.month - 1]} ${date.year}'
        : enFmt.format(date);
    return banglaDigits ? MoneyFormat.toBanglaDigits(raw) : raw;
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

abstract class NotificationSchedulerClient {
  Future<bool?> initialize(InitializationSettings settings);
  Future<bool> requestPermissions();
  Future<void> cancel(int id);
  Future<void> cancelAll();
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    required AndroidScheduleMode androidScheduleMode,
    required UILocalNotificationDateInterpretation
        uiLocalNotificationDateInterpretation,
  });
  Future<void> show(
    int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
  );
}

class _FlutterLocalNotificationsClient implements NotificationSchedulerClient {
  _FlutterLocalNotificationsClient(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<bool?> initialize(InitializationSettings settings) {
    return _plugin.initialize(settings);
  }

  @override
  Future<bool> requestPermissions() async {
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
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    required AndroidScheduleMode androidScheduleMode,
    required UILocalNotificationDateInterpretation
        uiLocalNotificationDateInterpretation,
  }) {
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduledDate,
      notificationDetails,
      androidScheduleMode: androidScheduleMode,
      uiLocalNotificationDateInterpretation:
          uiLocalNotificationDateInterpretation,
    );
  }

  @override
  Future<void> show(
    int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
  ) {
    return _plugin.show(id, title, body, notificationDetails);
  }
}

class ReminderNotificationService {
  ReminderNotificationService({
    FlutterLocalNotificationsPlugin? plugin,
    NotificationSchedulerClient? client,
  }) : _client = client ??
            _FlutterLocalNotificationsClient(
              plugin ?? FlutterLocalNotificationsPlugin(),
            );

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

  final NotificationSchedulerClient _client;
  final Map<int, ScheduledReminder> _syncedById = <int, ScheduledReminder>{};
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
      await _client.initialize(settings);
    } on MissingPluginException {
      // Safe no-op in tests and unsupported environments.
    } on PlatformException {
      // Ignore platform initialization failures gracefully.
    }
  }

  Future<bool> requestPermissions() async {
    try {
      return await _client.requestPermissions();
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> syncReminders(List<ScheduledReminder> reminders) async {
    final diff = ReminderPlan.diff(_syncedById.values, reminders);
    if (diff.isEmpty) return;

    _ensureTimeZonesInitialized();

    for (final id in diff.toCancel) {
      try {
        await _client.cancel(id);
        _syncedById.remove(id);
      } on MissingPluginException {
        _syncedById.remove(id);
        return;
      } on PlatformException {
        // Ignore platform errors; retain entry so a future sync can retry.
      }
    }

    for (final reminder in diff.toSchedule) {
      final scheduledDate = _toTzDateTime(reminder.scheduledAt);
      try {
        await _client.zonedSchedule(
          reminder.id,
          reminder.title,
          reminder.body,
          scheduledDate,
          _notificationDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        _syncedById[reminder.id] = reminder;
      } on MissingPluginException {
        return;
      } on PlatformException {
        // Skip scheduling failure on unsupported/restricted devices.
      }
    }
  }

  Future<void> cancelAll() async {
    _syncedById.clear();
    try {
      await _client.cancelAll();
    } on MissingPluginException {
      // Safe no-op in tests.
    } on PlatformException {
      // Ignore platform errors.
    }
  }

  Future<void> sendTestReminder() async {
    try {
      await _client.show(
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
