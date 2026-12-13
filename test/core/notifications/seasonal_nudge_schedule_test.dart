// Seasonal nudges (#780): INR-only, opt-out, low importance, capped.
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/notifications/notification_payload.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../mocks/mock_notification_service.dart';

void main() {
  late FakeFlutterLocalNotificationsPlugin plugin;

  setUp(() {
    tz_data.initializeTimeZones();
    SharedPreferences.setMockInitialValues({});
    plugin = FakeFlutterLocalNotificationsPlugin();
  });

  Future<NotificationService> build(DateTime now, {String? currency}) async {
    final service = NotificationService(
      plugin,
      await SharedPreferences.getInstance(),
      clock: () => now,
    );
    await service.initialize();
    // Tax reminders are on by default and replace the FY-end nudge; most
    // tests here want it, so switch them off (before the currency is set,
    // so nothing is scheduled yet).
    service.preferencesUid = 'a';
    await service.setTaxRemindersEnabled(false);
    service.baseCurrency = currency;
    return service;
  }

  Map<int, DateTime> scheduled() => {
    for (final n in plugin.scheduledNotifications)
      n.id: DateTime.fromMillisecondsSinceEpoch(
        n.scheduledDate.millisecondsSinceEpoch,
      ),
  };

  test('INR: schedules the next RBI day then FY end at 10:00, only future '
      'dates', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    await service.scheduleSeasonalNudges();

    expect(scheduled(), {
      NotificationIds.seasonalRbiBase: DateTime(2027, 2, 5, 10),
      NotificationIds.seasonalFyEnd: DateTime(2027, 3, 28, 10),
    });
  });

  test('uses the reserved ids, the seasonal channel, low importance and a '
      'private lock screen', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    await service.scheduleSeasonalNudges();

    expect(plugin.scheduledNotifications, hasLength(2));
    for (final n in plugin.scheduledNotifications) {
      expect(n.id, inInclusiveRange(2100, 2110));
      final android = n.notificationDetails!.android!;
      expect(android.channelId, NotificationChannels.seasonalNudges);
      expect(NotificationChannels.seasonalNudges, 'seasonal_nudges');
      expect(android.importance, Importance.low);
      expect(android.priority, Priority.low);
      expect(android.visibility, NotificationVisibility.private);
    }
  });

  test('copy and payload: calm, no amounts, taps open the dashboard', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    await service.scheduleSeasonalNudges();

    final byId = {for (final n in plugin.scheduledNotifications) n.id: n};
    final fy = byId[NotificationIds.seasonalFyEnd]!;
    expect(fy.title, 'The financial year ends in 3 days');
    expect(
      fy.body,
      'A good moment to update current values for your open investments.',
    );
    final rbi = byId[NotificationIds.seasonalRbiBase]!;
    expect(rbi.title, 'RBI announces its rate decision today');
    expect(
      rbi.body,
      'If you hold FDs or bonds, you may want to note when they renew.',
    );
    for (final n in byId.values) {
      expect(
        NotificationPayload.parse(n.payload!).type,
        NotificationPayloadType.seasonalNudge,
      );
    }
  });

  test('not INR: nothing scheduled and existing nudges are removed', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    await service.scheduleSeasonalNudges();
    expect(plugin.scheduledNotifications, hasLength(2));

    service.baseCurrency = 'USD';
    await service.scheduleSeasonalNudges();
    expect(plugin.scheduledNotifications, isEmpty);
  });

  test('no nudge until the base currency is known', () async {
    final service = await build(DateTime(2026, 12, 13, 12));
    await service.scheduleSeasonalNudges();
    expect(plugin.scheduledNotifications, isEmpty);
  });

  test('toggle off: nothing is scheduled', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    service.preferencesUid = 'a';
    expect(service.seasonalNudgesEnabled, isTrue, reason: 'default on');
    await service.setSeasonalNudgesEnabled(false);
    await service.scheduleSeasonalNudges();
    expect(plugin.scheduledNotifications, isEmpty);
  });

  test('toggled off cancels pending nudges; back on schedules them', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    service.preferencesUid = 'a';
    await service.scheduleSeasonalNudges();
    expect(plugin.scheduledNotifications, hasLength(2));

    await service.setSeasonalNudgesEnabled(false);
    expect(plugin.scheduledNotifications, isEmpty);
    expect(
      plugin.cancelledNotificationIds,
      containsAll([NotificationIds.seasonalFyEnd, 2101, 2106, 2110]),
    );

    await service.setSeasonalNudgesEnabled(true);
    expect(plugin.scheduledNotifications, hasLength(2));
  });

  test('tax reminders on: no FY-end nudge, RBI still scheduled', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    await service.setTaxRemindersEnabled(true);
    await service.scheduleSeasonalNudges();
    final nudges = Map.of(scheduled())..removeWhere((id, _) => id < 2100);
    expect(nudges, {NotificationIds.seasonalRbiBase: DateTime(2027, 2, 5, 10)});
  });

  test('tax reminders off: FY-end nudge is scheduled', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    service.preferencesUid = 'a';
    await service.setTaxRemindersEnabled(false);
    await service.scheduleSeasonalNudges();
    expect(scheduled(), {
      NotificationIds.seasonalRbiBase: DateTime(2027, 2, 5, 10),
      NotificationIds.seasonalFyEnd: DateTime(2027, 3, 28, 10),
    });
  });

  test('toggling tax reminders reschedules the nudges', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    service.preferencesUid = 'a';
    await service.setTaxRemindersEnabled(false);
    expect(scheduled().keys, contains(NotificationIds.seasonalFyEnd));
    await service.setTaxRemindersEnabled(true);
    expect(scheduled().keys, isNot(contains(NotificationIds.seasonalFyEnd)));
    expect(scheduled().keys, contains(NotificationIds.seasonalRbiBase));
  });

  test('app-wide reminders include the nudges', () async {
    final service = await build(DateTime(2026, 12, 13, 12), currency: 'INR');
    await service.scheduleAppWideReminders();
    expect(scheduled().keys, contains(NotificationIds.seasonalFyEnd));
  });

  test('the ids stay clear of every other fixed id', () {
    final others = [
      NotificationIds.weeklySummary,
      NotificationIds.monthlySummary,
      NotificationIds.incomeRemindersSummary,
      NotificationIds.maturityRemindersSummary,
      NotificationIds.taxReminder80C,
      NotificationIds.taxReminderITR,
      NotificationIds.weeklyCheckIn,
      NotificationIds.fySummary,
      NotificationIds.activationDay0,
      NotificationIds.activationDay14,
    ];
    expect(others.where((id) => id >= 2100 && id <= 2110), isEmpty);
    expect(NotificationIds.seasonalRbiBase, 2101);
    expect(NotificationIds.seasonalRbiSlots, 10);
  });
}
