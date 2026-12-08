import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/notifications/reminder_notification_service.dart';
import 'package:taka_tracker/domain/calculators/budget_calculator.dart';
import 'package:taka_tracker/domain/entities/entities.dart';
import 'package:taka_tracker/presentation/providers.dart' show BudgetWatchItem;
import 'package:timezone/timezone.dart' as tz;

class _FakeSchedulerClient implements NotificationSchedulerClient {
  final List<int> cancelledIds = [];
  int cancelAllCalls = 0;
  final List<({int id, String? title, String? body, tz.TZDateTime scheduledAt})>
      scheduled = [];
  final List<({int id, String? title, String? body})> shown = [];

  void resetCounts() {
    cancelledIds.clear();
    cancelAllCalls = 0;
    scheduled.clear();
    shown.clear();
  }

  @override
  Future<bool?> initialize(InitializationSettings settings) async => true;

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
  }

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
  }) async {
    scheduled.add(
      (
        id: id,
        title: title,
        body: body,
        scheduledAt: scheduledDate,
      ),
    );
  }

  @override
  Future<void> show(
    int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
  ) async {
    shown.add((id: id, title: title, body: body));
  }
}

void main() {
  final trackingStart = DateTime(2026, 11, 28);
  final now = DateTime(2026, 11, 28, 8);

  LoanView meghnaLoan({int installmentsRemaining = 12}) {
    return LoanView(
      id: 'loan-meghna',
      name: 'Meghna',
      monthlyEmi: 2500000, // ৳25,000
      firstDueDate: DateTime(2026, 12, 8),
      installmentsRemainingAtStart: installmentsRemaining,
    );
  }

  AccountView cityVisaCard({
    int openingBalance = -1821200, // ৳18,212 owed
    int? dueDay = 15,
  }) {
    return AccountView(
      id: 'acc-city-visa',
      name: 'City Visa',
      type: AccountType.creditCard,
      openingBalance: openingBalance,
      creditLimit: 5000000,
      dueDay: dueDay,
    );
  }

  group('ReminderPlan.compute', () {
    test(
      'schedules Meghna loan 3 days prior at 09:00',
      () {
        final reminders = ReminderPlan.compute(
          loans: [meghnaLoan()],
          accounts: const [],
          txns: const [],
          trackingStart: trackingStart,
          leadDays: 3,
          now: now,
        );

        expect(reminders, hasLength(1));
        final reminder = reminders.single;
        expect(reminder.kind, ReminderKind.emi);
        expect(reminder.id, greaterThan(0));
        expect(reminder.id, lessThanOrEqualTo(0x7fffffff));
        expect(reminder.scheduledAt, DateTime(2026, 12, 5, 9));
        expect(reminder.dueDate, DateTime(2026, 12, 8));
        expect(reminder.title, 'Meghna EMI due soon');
        expect(reminder.body, '৳25,000 due on 8 Dec 2026');
      },
    );

    test(
      'advances Meghna reminder to 2027-01-05 09:00 after 1 debtPayment',
      () {
        final payment = TxnView(
          id: 'txn-1',
          date: DateTime(2026, 12, 5),
          type: TransactionType.debtPayment,
          category: 'Loan EMI',
          accountFrom: 'Salary Bank',
          amount: 2500000,
          linkedTo: 'Meghna',
        );

        final reminders = ReminderPlan.compute(
          loans: [meghnaLoan()],
          accounts: const [],
          txns: [payment],
          trackingStart: trackingStart,
          leadDays: 3,
          now: now,
        );

        expect(reminders, hasLength(1));
        final reminder = reminders.single;
        expect(reminder.kind, ReminderKind.emi);
        expect(reminder.scheduledAt, DateTime(2027, 1, 5, 9));
        expect(reminder.dueDate, DateTime(2027, 1, 8));
        expect(reminder.body, '৳25,000 due on 8 Jan 2027');
      },
    );

    test('skips cleared loan when all installments are paid', () {
      final payments = [
        TxnView(
          id: 'txn-1',
          date: DateTime(2026, 12, 8),
          type: TransactionType.debtPayment,
          category: 'Loan EMI',
          accountFrom: 'Salary Bank',
          amount: 2500000,
          linkedTo: 'Meghna',
        ),
        TxnView(
          id: 'txn-2',
          date: DateTime(2027, 1, 8),
          type: TransactionType.debtPayment,
          category: 'Loan EMI',
          accountFrom: 'Salary Bank',
          amount: 2500000,
          linkedTo: 'Meghna',
        ),
      ];

      final reminders = ReminderPlan.compute(
        loans: [meghnaLoan(installmentsRemaining: 2)],
        accounts: const [],
        txns: payments,
        trackingStart: trackingStart,
        leadDays: 3,
        now: now,
      );

      expect(reminders, isEmpty);
    });

    test(
      'schedules credit card bill reminder 3 days prior when balance is owed and skips when owed is 0',
      () {
        final owedReminders = ReminderPlan.compute(
          loans: const [],
          accounts: [cityVisaCard()],
          txns: const [],
          trackingStart: trackingStart,
          leadDays: 3,
          now: now,
        );

        expect(owedReminders, hasLength(1));
        final reminder = owedReminders.single;
        expect(reminder.kind, ReminderKind.creditCard);
        expect(reminder.id, greaterThan(0));
        expect(reminder.id, lessThanOrEqualTo(0x7fffffff));
        expect(reminder.scheduledAt, DateTime(2026, 12, 12, 9));
        expect(reminder.dueDate, DateTime(2026, 12, 15));
        expect(reminder.title, 'City Visa bill due soon');
        expect(reminder.body, '৳18,212 owed — due on 15 Dec 2026');

        final zeroOwedReminders = ReminderPlan.compute(
          loans: const [],
          accounts: [cityVisaCard(openingBalance: 0)],
          txns: const [],
          trackingStart: trackingStart,
          leadDays: 3,
          now: now,
        );

        expect(zeroOwedReminders, isEmpty);
      },
    );

    test('skips reminders whose scheduledAt is in the past or equal to now', () {
      // Meghna scheduledAt would be 2026-12-05 09:00; City Visa 2026-12-12 09:00.
      final pastNow = DateTime(2026, 12, 5, 9);
      final reminders = ReminderPlan.compute(
        loans: [meghnaLoan()],
        accounts: [cityVisaCard()],
        txns: const [],
        trackingStart: trackingStart,
        leadDays: 3,
        now: pastNow,
      );

      expect(reminders, hasLength(1));
      expect(reminders.single.kind, ReminderKind.creditCard);
      expect(reminders.single.scheduledAt, DateTime(2026, 12, 12, 9));

      final afterBoth = DateTime(2026, 12, 13, 10);
      final noneLeft = ReminderPlan.compute(
        loans: [meghnaLoan()],
        accounts: [cityVisaCard()],
        txns: const [],
        trackingStart: trackingStart,
        leadDays: 3,
        now: afterBoth,
      );
      expect(noneLeft, isEmpty);
    });

    test('sorts chronologically, preserves UTC, and clamps leadDays to 0..30', () {
      final utcNow = DateTime.utc(2026, 11, 28, 8);
      final reminders = ReminderPlan.compute(
        loans: [meghnaLoan()],
        accounts: [cityVisaCard()],
        txns: const [],
        trackingStart: DateTime.utc(2026, 11, 28),
        leadDays: -5,
        now: utcNow,
      );

      expect(reminders, hasLength(2));
      expect(reminders[0].kind, ReminderKind.emi);
      expect(reminders[0].scheduledAt, DateTime.utc(2026, 12, 8, 9));
      expect(reminders[0].scheduledAt.isUtc, isTrue);
      expect(reminders[1].kind, ReminderKind.creditCard);
      expect(reminders[1].scheduledAt, DateTime.utc(2026, 12, 15, 9));
      expect(reminders[1].scheduledAt.isUtc, isTrue);
    });

    test(
      'schedules recurring expense bill reminders and skips recurring income rules',
      () {
        final internetBill = RecurringRuleView(
          id: 'rec-internet',
          title: 'Broadband',
          type: TransactionType.expense,
          category: 'Utilities',
          accountFrom: 'bKash',
          amount: 120000, // ৳1,200
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2026, 12, 10),
        );
        final salary = RecurringRuleView(
          id: 'rec-salary',
          title: 'Monthly Salary',
          type: TransactionType.income,
          category: 'Salary',
          accountFrom: 'Salary Bank',
          amount: 10000000,
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2026, 12, 10),
        );

        final reminders = ReminderPlan.compute(
          loans: const [],
          accounts: const [],
          txns: const [],
          recurringRules: [internetBill, salary],
          trackingStart: trackingStart,
          leadDays: 3,
          now: now,
        );

        expect(reminders, hasLength(1));
        final reminder = reminders.single;
        expect(reminder.kind, ReminderKind.recurring);
        expect(reminder.id, greaterThan(0));
        expect(reminder.scheduledAt, DateTime(2026, 12, 7, 9));
        expect(reminder.dueDate, DateTime(2026, 12, 10));
        expect(reminder.title, 'Broadband bill due soon');
        expect(reminder.body, '৳1,200 due on 10 Dec 2026');
      },
    );

    test(
      'schedules IOU reminders for unpaid Pabo & Dibo with due dates and skips paid or undated',
      () {
        final pabo = IouView(
          id: 'iou-pabo',
          direction: IouDirection.pabo,
          personName: 'Rahim',
          amount: 500000, // ৳5,000
          givenDate: DateTime(2026, 11, 20),
          dueDate: DateTime(2026, 12, 6),
        );
        final dibo = IouView(
          id: 'iou-dibo',
          direction: IouDirection.dibo,
          personName: 'Karim',
          amount: 300000, // ৳3,000
          givenDate: DateTime(2026, 11, 20),
          dueDate: DateTime(2026, 12, 9),
        );
        final paid = IouView(
          id: 'iou-paid',
          direction: IouDirection.pabo,
          personName: 'Anika',
          amount: 200000,
          givenDate: DateTime(2026, 11, 20),
          dueDate: DateTime(2026, 12, 7),
          isPaid: true,
        );
        final undated = IouView(
          id: 'iou-undated',
          direction: IouDirection.dibo,
          personName: 'Sadia',
          amount: 150000,
          givenDate: DateTime(2026, 11, 20),
        );

        final reminders = ReminderPlan.compute(
          loans: const [],
          accounts: const [],
          txns: const [],
          ious: [dibo, pabo, paid, undated],
          trackingStart: trackingStart,
          leadDays: 3,
          now: now,
        );

        expect(reminders, hasLength(2));
        expect(reminders[0].kind, ReminderKind.iou);
        expect(reminders[0].scheduledAt, DateTime(2026, 12, 3, 9));
        expect(reminders[0].dueDate, DateTime(2026, 12, 6));
        expect(reminders[0].title, 'Collect ৳5,000 from Rahim');
        expect(reminders[0].body, 'Due on 6 Dec 2026');

        expect(reminders[1].kind, ReminderKind.iou);
        expect(reminders[1].scheduledAt, DateTime(2026, 12, 6, 9));
        expect(reminders[1].dueDate, DateTime(2026, 12, 9));
        expect(reminders[1].title, 'Repay ৳3,000 to Karim');
        expect(reminders[1].body, 'Due on 9 Dec 2026');
      },
    );

    test(
      'schedules budget alerts for >= 80% and >= 100% usage with deterministic timing',
      () {
        const safeItem = BudgetWatchItem(
          line: BudgetLineView(
            id: 'b-ok',
            category: 'Transport',
            monthlyBudget: 500000,
          ),
          spent: 350000,
          status: BudgetStatus.ok,
          pctUsed: 0.70,
        );
        const watchItem = BudgetWatchItem(
          line: BudgetLineView(
            id: 'b-watch',
            category: 'Food',
            monthlyBudget: 1000000, // ৳10,000
          ),
          spent: 850000, // ৳8,500
          status: BudgetStatus.watch,
          pctUsed: 0.85,
        );
        const exceededItem = BudgetWatchItem(
          line: BudgetLineView(
            id: 'b-over',
            category: 'Shopping',
            monthlyBudget: 500000, // ৳5,000
          ),
          spent: 620000, // ৳6,200
          status: BudgetStatus.over,
          pctUsed: 1.24,
        );

        // Before 20:00 -> scheduled at 20:00 same day
        final morningReminders = ReminderPlan.compute(
          loans: const [],
          accounts: const [],
          txns: const [],
          budgetWatch: const [safeItem, watchItem, exceededItem],
          trackingStart: trackingStart,
          leadDays: 3,
          now: now, // 2026-11-28 08:00
        );

        expect(morningReminders, hasLength(2));
        final byTitle = {for (final r in morningReminders) r.title: r};
        expect(byTitle.containsKey('Food budget at 85%'), isTrue);
        expect(byTitle.containsKey('Shopping budget exceeded'), isTrue);

        final foodAlert = byTitle['Food budget at 85%']!;
        expect(foodAlert.kind, ReminderKind.budget);
        expect(foodAlert.scheduledAt, DateTime(2026, 11, 28, 20));
        expect(foodAlert.body, '৳8,500 of ৳10,000 spent this month');

        final shopAlert = byTitle['Shopping budget exceeded']!;
        expect(shopAlert.kind, ReminderKind.budget);
        expect(shopAlert.scheduledAt, DateTime(2026, 11, 28, 20));
        expect(shopAlert.body, '৳6,200 of ৳5,000 spent this month');

        // At/after 20:00 -> scheduled at 09:00 next day (preserving UTC)
        final lateUtc = DateTime.utc(2026, 11, 28, 20, 30);
        final eveningReminders = ReminderPlan.compute(
          loans: const [],
          accounts: const [],
          txns: const [],
          budgetWatch: const [watchItem],
          trackingStart: DateTime.utc(2026, 11, 28),
          leadDays: 3,
          now: lateUtc,
        );

        expect(eveningReminders, hasLength(1));
        expect(eveningReminders.single.scheduledAt, DateTime.utc(2026, 11, 29, 9));
        expect(eveningReminders.single.scheduledAt.isUtc, isTrue);
      },
    );

    test(
      'computes localized Bangla titles and bodies with Bangla digits for all 5 reminder kinds',
      () {
        final internetBill = RecurringRuleView(
          id: 'rec-internet',
          title: 'Broadband',
          type: TransactionType.expense,
          category: 'Utilities',
          accountFrom: 'bKash',
          amount: 120000, // ৳1,200
          frequency: RecurringFrequency.monthly,
          nextDueDate: DateTime(2026, 12, 10),
        );
        final pabo = IouView(
          id: 'iou-pabo',
          direction: IouDirection.pabo,
          personName: 'Rahim',
          amount: 500000, // ৳5,000
          givenDate: DateTime(2026, 11, 20),
          dueDate: DateTime(2026, 12, 6),
        );
        final dibo = IouView(
          id: 'iou-dibo',
          direction: IouDirection.dibo,
          personName: 'Karim',
          amount: 300000, // ৳3,000
          givenDate: DateTime(2026, 11, 20),
          dueDate: DateTime(2026, 12, 9),
        );
        const watchItem = BudgetWatchItem(
          line: BudgetLineView(
            id: 'b-watch',
            category: 'Food',
            monthlyBudget: 1000000, // ৳10,000
          ),
          spent: 850000, // ৳8,500
          status: BudgetStatus.watch,
          pctUsed: 0.85,
        );
        const exceededItem = BudgetWatchItem(
          line: BudgetLineView(
            id: 'b-over',
            category: 'Shopping',
            monthlyBudget: 500000, // ৳5,000
          ),
          spent: 620000, // ৳6,200
          status: BudgetStatus.over,
          pctUsed: 1.24,
        );

        final reminders = ReminderPlan.compute(
          loans: [meghnaLoan()],
          accounts: [cityVisaCard()],
          txns: const [],
          recurringRules: [internetBill],
          ious: [pabo, dibo],
          budgetWatch: const [watchItem, exceededItem],
          trackingStart: trackingStart,
          leadDays: 3,
          now: now,
          localeCode: 'bn',
          banglaDigits: true,
        );

        expect(reminders, hasLength(7));

        final emi = reminders.firstWhere((r) => r.kind == ReminderKind.emi);
        expect(emi.title, contains('ইএমআই'));
        expect(emi.body, contains('৳২৫,০০০'));
        expect(emi.body, contains('৮ ডিসেম্বর ২০২৬'));

        final card =
            reminders.firstWhere((r) => r.kind == ReminderKind.creditCard);
        expect(card.title, contains('বিল'));
        expect(card.body, contains('৳১৮,২১২'));
        expect(card.body, contains('১৫ ডিসেম্বর ২০২৬'));

        final recurring =
            reminders.firstWhere((r) => r.kind == ReminderKind.recurring);
        expect(recurring.title, contains('Broadband'));
        expect(recurring.title, contains('বিল'));
        expect(recurring.body, contains('৳১,২০০'));
        expect(recurring.body, contains('১০ ডিসেম্বর ২০২৬'));

        final ious = reminders.where((r) => r.kind == ReminderKind.iou).toList();
        expect(ious, hasLength(2));
        final paboReminder = ious.firstWhere((r) => r.title.contains('Rahim'));
        expect(paboReminder.title, contains('৳৫,০০০'));
        expect(paboReminder.title, contains('পাবো'));
        expect(paboReminder.body, contains('৬ ডিসেম্বর ২০২৬'));

        final diboReminder = ious.firstWhere((r) => r.title.contains('Karim'));
        expect(diboReminder.title, contains('৳৩,০০০'));
        expect(diboReminder.title, contains('দিবো'));
        expect(diboReminder.body, contains('৯ ডিসেম্বর ২০২৬'));

        final budgets =
            reminders.where((r) => r.kind == ReminderKind.budget).toList();
        expect(budgets, hasLength(2));
        final watchReminder =
            budgets.firstWhere((r) => r.title.contains('Food'));
        expect(watchReminder.title, contains('৮৫%'));
        expect(watchReminder.body, contains('৳৮,৫০০'));
        expect(watchReminder.body, contains('৳১০,০০০'));

        final overReminder =
            budgets.firstWhere((r) => r.title.contains('Shopping'));
        expect(overReminder.title, contains('বাজেট'));
        expect(overReminder.title, contains('অতিক্রম'));
        expect(overReminder.body, contains('৳৬,২০০'));
        expect(overReminder.body, contains('৳৫,০০০'));
      },
    );
  });

  group('ReminderPlan.diff', () {
    ScheduledReminder makeReminder(
      int id, {
      String title = 'Title',
      String body = 'Body',
      DateTime? scheduledAt,
      DateTime? dueDate,
    }) {
      return ScheduledReminder(
        id: id,
        kind: ReminderKind.emi,
        title: title,
        body: body,
        scheduledAt: scheduledAt ?? DateTime(2026, 12, 5, 9),
        dueDate: dueDate ?? DateTime(2026, 12, 8),
      );
    }

    test('returns empty diff when lists have identical schedules', () {
      final a = [makeReminder(1), makeReminder(2, title: 'Card')];
      final b = [makeReminder(1), makeReminder(2, title: 'Card')];

      final diff = ReminderPlan.diff(a, b);
      expect(diff.isEmpty, isTrue);
      expect(diff.toCancel, isEmpty);
      expect(diff.toSchedule, isEmpty);
    });

    test('identifies added, updated, and removed reminders', () {
      final prev = [
        makeReminder(1, title: 'Unchanged'),
        makeReminder(2, title: 'Old title'),
        makeReminder(3, title: 'Removed'),
      ];
      final next = [
        makeReminder(1, title: 'Unchanged'),
        makeReminder(2, title: 'New title'),
        makeReminder(4, title: 'Added'),
      ];

      final diff = ReminderPlan.diff(prev, next);
      expect(diff.isEmpty, isFalse);
      expect(diff.toCancel, [3]);
      expect(diff.toSchedule.map((r) => r.id).toList(), [2, 4]);
    });
  });

  group('ReminderNotificationService', () {
    test('handles missing platform plugin cleanly in unit tests', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final service = ReminderNotificationService();

      await service.initialize();
      final permitted = await service.requestPermissions();
      expect(permitted, isA<bool>());

      final liveNow = DateTime.now();
      final futureLoan = LoanView(
        id: 'loan-meghna',
        name: 'Meghna',
        monthlyEmi: 2500000,
        firstDueDate: liveNow.add(const Duration(days: 10)),
        installmentsRemainingAtStart: 12,
      );
      final reminders = ReminderPlan.compute(
        loans: [futureLoan],
        accounts: const [],
        txns: const [],
        trackingStart: liveNow.subtract(const Duration(days: 30)),
        leadDays: 3,
        now: liveNow,
      );

      await service.syncReminders(reminders);
      await service.sendTestReminder();
      await service.cancelAll();
    });

    test(
      'syncReminders is diff-based: no-op on identical list, cancels only removed, reschedules only updated',
      () async {
        final fake = _FakeSchedulerClient();
        final service = ReminderNotificationService(client: fake);

        final emi = ScheduledReminder(
          id: 101,
          kind: ReminderKind.emi,
          title: 'Meghna EMI due soon',
          body: '৳25,000 due on 8 Dec 2026',
          scheduledAt: DateTime(2026, 12, 5, 9),
          dueDate: DateTime(2026, 12, 8),
        );
        final card = ScheduledReminder(
          id: 202,
          kind: ReminderKind.creditCard,
          title: 'City Visa bill due soon',
          body: '৳18,212 owed — due on 15 Dec 2026',
          scheduledAt: DateTime(2026, 12, 12, 9),
          dueDate: DateTime(2026, 12, 15),
        );

        // 1. Initial sync schedules both without calling cancelAll.
        await service.syncReminders([emi, card]);
        expect(fake.cancelAllCalls, 0);
        expect(fake.cancelledIds, isEmpty);
        expect(fake.scheduled.map((s) => s.id), [101, 202]);

        // 2. Syncing the exact same list again does 0 cancels and 0 schedules.
        fake.resetCounts();
        await service.syncReminders([emi, card]);
        expect(fake.cancelAllCalls, 0);
        expect(fake.cancelledIds, isEmpty);
        expect(fake.scheduled, isEmpty);

        // 3. Removing 1 of 2 reminders cancels only that 1 ID.
        fake.resetCounts();
        await service.syncReminders([emi]);
        expect(fake.cancelAllCalls, 0);
        expect(fake.cancelledIds, [202]);
        expect(fake.scheduled, isEmpty);

        // 4. Updating 1 reminder reschedules only that 1 ID.
        fake.resetCounts();
        final updatedEmi = ScheduledReminder(
          id: 101,
          kind: ReminderKind.emi,
          title: 'Meghna EMI due soon',
          body: '৳26,000 due on 8 Dec 2026',
          scheduledAt: DateTime(2026, 12, 5, 9),
          dueDate: DateTime(2026, 12, 8),
        );
        await service.syncReminders([updatedEmi]);
        expect(fake.cancelAllCalls, 0);
        expect(fake.cancelledIds, isEmpty);
        expect(fake.scheduled.map((s) => s.id), [101]);
        expect(fake.scheduled.single.body, '৳26,000 due on 8 Dec 2026');

        // 5. cancelAll clears tracked reminders so next sync schedules again.
        fake.resetCounts();
        await service.cancelAll();
        expect(fake.cancelAllCalls, 1);
        await service.syncReminders([updatedEmi]);
        expect(fake.scheduled.map((s) => s.id), [101]);
      },
    );
  });

  group('ReminderPlan.compute todos', () {
    test('schedules active timed and time-less todos and skips done/past/noDate',
        () {
      final reminders = ReminderPlan.compute(
        loans: const [],
        accounts: const [],
        txns: const [],
        trackingStart: trackingStart,
        leadDays: 3,
        now: now, // 2026-11-28 08:00
        todos: [
          TodoTaskView(
            id: 'todo-timed',
            title: 'Pay electric bill',
            notes: 'DESCO app',
            dueDate: DateTime.utc(2026, 11, 29),
            dueTimeMinutes: 14 * 60 + 30, // 2:30 PM
          ),
          TodoTaskView(
            id: 'todo-timeless',
            title: 'Call bank',
            dueDate: DateTime.utc(2026, 11, 30),
          ),
          TodoTaskView(
            id: 'todo-done',
            title: 'Already finished',
            dueDate: DateTime.utc(2026, 12, 1),
            isDone: true,
          ),
          TodoTaskView(
            id: 'todo-past',
            title: 'Earlier today',
            dueDate: DateTime.utc(2026, 11, 28),
            dueTimeMinutes: 7 * 60, // 07:00 < 08:00
          ),
          const TodoTaskView(
            id: 'todo-nodate',
            title: 'Backlog task',
          ),
        ],
      );

      expect(reminders, hasLength(2));
      expect(reminders[0].kind, ReminderKind.todo);
      expect(reminders[0].title, 'To-Do due: Pay electric bill');
      expect(reminders[0].scheduledAt, DateTime(2026, 11, 29, 14, 30));
      expect(reminders[0].body, contains('DESCO app'));

      expect(reminders[1].kind, ReminderKind.todo);
      expect(reminders[1].title, 'To-Do due: Call bank');
      expect(reminders[1].scheduledAt, DateTime(2026, 11, 30, 9, 0));
    });
  });
}
