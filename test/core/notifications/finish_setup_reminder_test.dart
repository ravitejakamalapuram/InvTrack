// A40 (#783): an investment created without an amount gets one nudge 24 hours
// later ("Finish setting up <name>"). The first cash flow, closing, archiving
// or deleting the investment, or a sign-out removes it; a re-sync keeps it for
// an investment that still has no cash flow; imports never get one.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/notifications/notification_payload.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../mocks/mock_notification_service.dart';

void main() {
  late FakeFlutterLocalNotificationsPlugin plugin;
  late NotificationService service;
  late SharedPreferences prefs;
  late DateTime fakeNow;

  final createdAt = DateTime(2026, 12, 13, 10, 30);
  const id = 'inv-new';

  setUp(() async {
    tz_data.initializeTimeZones();
    fakeNow = createdAt;
    plugin = FakeFlutterLocalNotificationsPlugin();
    plugin.now = () => fakeNow.add(const Duration(milliseconds: 1));
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    service = NotificationService(plugin, prefs, clock: () => fakeNow);
  });

  InvestmentEntity investment(
    String investmentId, {
    DateTime? created,
    InvestmentStatus status = InvestmentStatus.open,
    bool archived = false,
  }) => InvestmentEntity(
    id: investmentId,
    name: 'Acme FD',
    type: InvestmentType.fixedDeposit,
    status: status,
    createdAt: created ?? createdAt,
    updatedAt: created ?? createdAt,
    currency: 'INR',
    isArchived: archived,
  );

  List<FakeScheduledNotification> pendingSetup() => plugin
      .scheduledNotifications
      .where((n) => NotificationIds.isFinishSetupReminderId(n.id))
      .toList();

  Future<void> schedule([DateTime? created]) =>
      service.scheduleFinishSetupReminder(
        investmentId: id,
        investmentName: 'Acme FD',
        createdAt: created ?? createdAt,
      );

  group('ids', () {
    test('1,000 investments get 1,000 different ids in the setup range', () {
      final ids = {
        for (var i = 0; i < 1000; i++)
          NotificationIds.finishSetupReminder('inv-$i'),
      };
      expect(ids, hasLength(1000));
      expect(ids.every(NotificationIds.isFinishSetupReminderId), isTrue);
    });

    test('never overlap the income, maturity, milestone or goal ranges', () {
      final setup = NotificationIds.finishSetupReminder(id);
      final others = [
        NotificationIds.incomeReminder(id),
        NotificationIds.maturityReminder7Days(id),
        NotificationIds.maturityReminder1Day(id),
        NotificationIds.milestone(id, 10),
        NotificationIds.goalMilestone(id, 100),
        NotificationIds.goalAtRisk(id),
        NotificationIds.goalStale(id),
        NotificationIds.activationDay14,
        NotificationIds.weeklyCheckIn,
      ];
      expect(others.contains(setup), isFalse);
      for (final other in others) {
        expect(NotificationIds.isFinishSetupReminderId(other), isFalse);
      }
      expect(NotificationIds.isIncomeReminderId(setup), isFalse);
      expect(NotificationIds.isMaturityReminderId(setup), isFalse);
    });
  });

  group('payload', () {
    test('round-trips to the investment detail screen', () {
      final parsed = NotificationPayload.parse(
        NotificationPayload.finishSetup(id),
      );
      expect(parsed.type, NotificationPayloadType.investmentDetail);
      expect(parsed.investmentId, id);
      expect(parsed.params['source'], 'finish_setup');
    });
  });

  group('scheduling', () {
    test(
      'fires exactly 24 hours after creation, on the activation channel',
      () async {
        await schedule();

        final pending = pendingSetup();
        expect(pending, hasLength(1));
        final n = pending.single;
        expect(n.id, NotificationIds.finishSetupReminder(id));
        expect(
          DateTime.fromMillisecondsSinceEpoch(
            n.scheduledDate.millisecondsSinceEpoch,
          ),
          createdAt.add(const Duration(hours: 24)),
        );
        expect(n.title, 'Finish setting up Acme FD');
        expect(n.body, contains('Acme FD'));
        expect(n.payload, NotificationPayload.finishSetup(id));
        expect(
          n.notificationDetails!.android!.channelId,
          NotificationChannels.activation,
        );
      },
    );

    test('is skipped once createdAt + 24 h has passed', () async {
      fakeNow = createdAt.add(const Duration(hours: 24, minutes: 1));
      await schedule();
      expect(pendingSetup(), isEmpty);
    });

    test('is skipped when activation nudges are turned off', () async {
      await service.setActivationNotificationsEnabled(false);
      await schedule();
      expect(pendingSetup(), isEmpty);
    });

    test('cancel removes it', () async {
      await schedule();
      await service.cancelFinishSetupReminder(id);
      expect(pendingSetup(), isEmpty);
    });
  });

  group('re-sync of all reminders', () {
    test(
      'keeps the reminder of an investment that still has no cash flow',
      () async {
        await schedule();
        plugin.scheduledNotifications.clear(); // e.g. wiped by a reboot

        await service.rescheduleAllNotifications(
          [investment(id)],
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {},
        );

        final pending = pendingSetup();
        expect(pending, hasLength(1));
        expect(
          DateTime.fromMillisecondsSinceEpoch(
            pending.single.scheduledDate.millisecondsSinceEpoch,
          ),
          createdAt.add(const Duration(hours: 24)),
        );
      },
    );

    test('drops it once the investment has a cash flow', () async {
      await schedule();
      await service.rescheduleAllNotifications(
        [investment(id)],
        lastIncomeDates: const {},
        investmentIdsWithCashFlows: const {id},
      );
      expect(pendingSetup(), isEmpty);
    });

    test('drops it when the investment is closed, archived or gone', () async {
      // A tracked entry missing from the snapshot is kept for 10 minutes.
      fakeNow = createdAt.add(const Duration(minutes: 11));
      for (final list in [
        [investment(id, status: InvestmentStatus.closed)],
        [investment(id, archived: true)],
        <InvestmentEntity>[],
      ]) {
        await schedule();
        await service.rescheduleAllNotifications(
          list,
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {},
        );
        expect(pendingSetup(), isEmpty);
      }
    });

    test('does not create one for an investment it was never asked about '
        '(an imported one)', () async {
      await service.rescheduleAllNotifications(
        [investment('imported')],
        lastIncomeDates: const {},
        investmentIdsWithCashFlows: const {},
      );
      expect(pendingSetup(), isEmpty);
    });

    test('leaves it alone while cash flows are unknown', () async {
      await schedule();
      await service.rescheduleAllNotifications([
        investment(id),
      ], lastIncomeDates: const {});
      expect(pendingSetup(), hasLength(1));
    });
  });

  group('serialised changes and the activation switch', () {
    test(
      'a sync held mid-loop does not lose a nudge scheduled meanwhile',
      () async {
        await schedule();
        final hold = Completer<void>();
        plugin.holdSchedules = hold;

        final sync = service.rescheduleAllNotifications(
          [investment(id)],
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {},
        );
        await Future<void>.delayed(Duration.zero);
        final scheduled = service.scheduleFinishSetupReminder(
          investmentId: 'inv-other',
          investmentName: 'Other FD',
          createdAt: createdAt,
        );
        await Future<void>.delayed(Duration.zero);
        hold.complete();
        await Future.wait([sync, scheduled]);

        final ids = pendingSetup().map((n) => n.id).toSet();
        expect(ids, contains(NotificationIds.finishSetupReminder('inv-other')));
        expect(ids, contains(NotificationIds.finishSetupReminder(id)));
        // Still tracked: a later sync that knows about it keeps it.
        plugin.scheduledNotifications.clear();
        await service.rescheduleAllNotifications(
          [investment(id), investment('inv-other')],
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {},
        );
        expect(pendingSetup(), hasLength(2));
      },
    );

    test(
      'keeps a fresh entry missing from the snapshot, drops an old one',
      () async {
        await schedule();
        fakeNow = createdAt.add(const Duration(minutes: 9));
        await service.rescheduleAllNotifications(
          <InvestmentEntity>[],
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {},
        );
        expect(pendingSetup(), hasLength(1));
        fakeNow = createdAt.add(const Duration(minutes: 11));
        await service.rescheduleAllNotifications(
          <InvestmentEntity>[],
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {},
        );
        expect(pendingSetup(), isEmpty);
      },
    );

    test(
      'turning activation nudges off cancels them and forgets the map',
      () async {
        await schedule();
        await service.setActivationNotificationsEnabled(false);
        expect(pendingSetup(), isEmpty);
        expect(
          prefs.getString(NotificationPrefsKeys.finishSetupNudges),
          isNull,
        );
      },
    );

    test(
      'a sync while activation nudges are off cancels and forgets them',
      () async {
        await schedule();
        await prefs.setBool(
          NotificationPrefsKeys.activationNotificationsEnabled,
          false,
        );
        await service.rescheduleAllNotifications(
          [investment(id)],
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {},
        );
        expect(pendingSetup(), isEmpty);
        expect(
          prefs.getString(NotificationPrefsKeys.finishSetupNudges),
          isNull,
        );
      },
    );

    test('cancelling an untracked investment touches nothing', () async {
      await service.cancelFinishSetupReminder('never-tracked');
      expect(plugin.cancelledNotificationIds, isEmpty);
    });

    test(
      'one entry failing to schedule does not stop the others or the save',
      () async {
        await schedule();
        await service.scheduleFinishSetupReminder(
          investmentId: 'inv-b',
          investmentName: 'B FD',
          createdAt: createdAt,
        );
        plugin.scheduledNotifications.clear();
        plugin.failingScheduleIds.add(NotificationIds.finishSetupReminder(id));
        await service.rescheduleAllNotifications(
          [investment(id), investment('inv-b'), investment('inv-gone')],
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {'inv-gone'},
        );
        expect(pendingSetup().map((n) => n.id), [
          NotificationIds.finishSetupReminder('inv-b'),
        ]);
        // The failed one stays tracked for the next sync.
        plugin.failingScheduleIds.clear();
        await service.rescheduleAllNotifications(
          [investment(id), investment('inv-b')],
          lastIncomeDates: const {},
          investmentIdsWithCashFlows: const {},
        );
        expect(pendingSetup(), hasLength(2));
      },
    );

    test('a sync reschedules with the renamed investment name', () async {
      await schedule();
      await service.rescheduleAllNotifications(
        [investment(id).copyWith(name: 'Renamed FD')],
        lastIncomeDates: const {},
        investmentIdsWithCashFlows: const {},
      );
      final n = pendingSetup().single;
      expect(n.title, 'Finish setting up Renamed FD');
      expect(n.body, contains('Renamed FD'));
    });
  });

  test('cancelAll and cancelInvestmentReminders remove it', () async {
    await schedule();
    await service.cancelInvestmentReminders();
    expect(pendingSetup(), isEmpty);

    await schedule();
    await service.cancelAll();
    expect(pendingSetup(), isEmpty);
    // Forgotten too: a later sync must not bring it back.
    await service.rescheduleAllNotifications(
      [investment(id)],
      lastIncomeDates: const {},
      investmentIdsWithCashFlows: const {},
    );
    expect(pendingSetup(), isEmpty);
  });
}
