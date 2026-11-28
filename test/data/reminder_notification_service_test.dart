import 'package:flutter_test/flutter_test.dart';
import 'package:taka_tracker/data/notifications/reminder_notification_service.dart';
import 'package:taka_tracker/domain/entities/entities.dart';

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
  });

  group('ReminderNotificationService', () {
    test('handles missing platform plugin cleanly in unit tests', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final service = ReminderNotificationService();

      await service.initialize();
      final permitted = await service.requestPermissions();
      expect(permitted, isA<bool>());

      final reminders = ReminderPlan.compute(
        loans: [meghnaLoan()],
        accounts: [cityVisaCard()],
        txns: const [],
        trackingStart: trackingStart,
        leadDays: 3,
        now: now,
      );

      await service.syncReminders(reminders);
      await service.sendTestReminder();
      await service.cancelAll();
    });
  });
}
