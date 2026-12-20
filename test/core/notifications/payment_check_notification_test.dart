// #1311: a future-dated payment waits for the user to confirm it arrived. The
// app asks at 09:00 on the payment's day, then again 1 and 3 days later, until
// the payment is confirmed or deleted. The text names the investment and never
// an amount (privacy mode hides amounts, and a notification outlives it).
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/notifications/handlers/investment_notification_handler.dart';
import 'package:inv_tracker/core/notifications/notification_constants.dart';
import 'package:inv_tracker/core/notifications/notification_payload.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../mocks/mock_notification_service.dart';

void main() {
  group('when it asks', () {
    final day = DateTime(2026, 12, 25);

    List<DateTime> times(DateTime now) => [
      for (final t in InvestmentNotificationHandler.paymentCheckTimes(day, now))
        t.at,
    ];

    test('09:00 on the day, then +1 and +3 days', () {
      expect(times(DateTime(2026, 12, 20)), [
        DateTime(2026, 12, 25, 9),
        DateTime(2026, 12, 26, 9),
        DateTime(2026, 12, 28, 9),
      ]);
    });

    test('a time already past is skipped', () {
      expect(times(DateTime(2026, 12, 25, 10)), [
        DateTime(2026, 12, 26, 9),
        DateTime(2026, 12, 28, 9),
      ]);
    });

    test('after the last reminder there is nothing more to schedule', () {
      expect(times(DateTime(2026, 12, 30)), isEmpty);
    });
  });

  group('payload', () {
    test('opens the investment, marked as a payment check', () {
      final parsed = NotificationPayload.parse(
        NotificationPayload.paymentCheck('inv-1'),
      );

      expect(parsed.type, NotificationPayloadType.investmentDetail);
      expect(parsed.investmentId, 'inv-1');
      expect(parsed.params['source'], 'payment_check');
    });
  });

  group('ids', () {
    test('stay in their own range, one per payment and step', () async {
      SharedPreferences.setMockInitialValues({});
      NotificationIdSlots.bind(await SharedPreferences.getInstance());
      final ids = {
        for (var i = 0; i < 100; i++)
          for (var step = 0; step < 3; step++)
            NotificationIds.paymentCheck('flow-$i', step),
      };

      expect(ids, hasLength(300));
      expect(ids.every(NotificationIds.isPaymentCheckId), isTrue);
    });
  });

  group('scheduling', () {
    late FakeFlutterLocalNotificationsPlugin plugin;
    late NotificationService service;
    late SharedPreferences prefs;
    final now = DateTime(2026, 12, 20, 12);

    setUp(() async {
      tz_data.initializeTimeZones();
      plugin = FakeFlutterLocalNotificationsPlugin();
      plugin.now = () => now.add(const Duration(milliseconds: 1));
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      service = NotificationService(plugin, prefs, clock: () => now);
    });

    AwaitingPayment payment(String flow, DateTime date) => AwaitingPayment(
      flowId: flow,
      investmentId: 'inv-1',
      investmentName: 'Acme FD',
      date: date,
    );

    List<FakeScheduledNotification> pending() => plugin.scheduledNotifications
        .where((n) => NotificationIds.isPaymentCheckId(n.id))
        .toList();

    test('schedules three reminders with no amount in the text', () async {
      await service.syncPaymentChecks([payment('f1', DateTime(2026, 12, 25))]);

      final p = pending();
      expect(p, hasLength(3));
      for (final n in p) {
        expect(n.payload, NotificationPayload.paymentCheck('inv-1'));
        expect(n.title, contains('Acme FD'));
        expect('${n.title} ${n.body}', isNot(matches(RegExp(r'[0-9₹$]'))));
      }
    });

    test(
      'a payment that is confirmed or deleted stops its reminders',
      () async {
        await service.syncPaymentChecks([
          payment('f1', DateTime(2026, 12, 25)),
        ]);
        expect(pending(), hasLength(3));

        await service.syncPaymentChecks(const []);

        expect(pending(), isEmpty);
      },
    );

    test('syncing again does not duplicate', () async {
      final list = [payment('f1', DateTime(2026, 12, 25))];
      await service.syncPaymentChecks(list);
      await service.syncPaymentChecks(list);

      expect(pending(), hasLength(3));
    });

    test(
      'cancelling every investment reminder removes the checks too',
      () async {
        await service.syncPaymentChecks([
          payment('f1', DateTime(2026, 12, 25)),
        ]);
        expect(pending(), hasLength(3));

        await service.cancelInvestmentReminders();

        expect(pending(), isEmpty);
      },
    );

    test('nothing is scheduled when income reminders are turned off', () async {
      await service.setIncomeRemindersEnabled(false);

      await service.syncPaymentChecks([payment('f1', DateTime(2026, 12, 25))]);

      expect(pending(), isEmpty);
    });
  });
}
