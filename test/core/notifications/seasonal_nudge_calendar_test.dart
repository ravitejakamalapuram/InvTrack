// Seasonal nudges (#780): at most one calm, news-pegged nudge per rolling
// 30 days, computed purely from the calendar.
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/notifications/notification_constants.dart';
import 'package:inv_tracker/core/notifications/seasonal_nudge_calendar.dart';

void main() {
  SeasonalNudge rbi(int y, int m, int d) => SeasonalNudge(
    date: DateTime(y, m, d, 10),
    kind: SeasonalNudgeKind.rbiDecision,
  );
  SeasonalNudge fyEnd(int y, int m, int d) =>
      SeasonalNudge(date: DateTime(y, m, d, 10), kind: SeasonalNudgeKind.fyEnd);

  group('applyFrequencyCap', () {
    test('keeps candidates 30 or more days apart', () {
      final kept = SeasonalNudgeCalendar.applyFrequencyCap([
        rbi(2027, 2, 5),
        fyEnd(2027, 3, 28),
      ]);
      expect(kept.map((n) => n.date), [
        DateTime(2027, 2, 5, 10),
        DateTime(2027, 3, 28, 10),
      ]);
    });

    test('drops a candidate within 30 days of the previous kept one', () {
      final kept = SeasonalNudgeCalendar.applyFrequencyCap([
        rbi(2027, 2, 5),
        rbi(2027, 2, 20),
        fyEnd(2027, 3, 28),
      ]);
      expect(kept.map((n) => n.date), [
        DateTime(2027, 2, 5, 10),
        DateTime(2027, 3, 28, 10),
      ]);
    });

    test('exactly 30 days apart is kept, 29 is dropped', () {
      expect(
        SeasonalNudgeCalendar.applyFrequencyCap([
          rbi(2027, 2, 5),
          rbi(2027, 3, 7),
        ]),
        hasLength(2),
      );
      expect(
        SeasonalNudgeCalendar.applyFrequencyCap([
          rbi(2027, 2, 5),
          rbi(2027, 3, 6),
        ]),
        hasLength(1),
      );
    });

    test('is greedy by date whatever the input order', () {
      final kept = SeasonalNudgeCalendar.applyFrequencyCap([
        rbi(2027, 2, 20),
        rbi(2027, 2, 5),
      ]);
      expect(kept.single.date, DateTime(2027, 2, 5, 10));
    });

    test('a dropped candidate does not extend the window', () {
      // Feb 5 kept, Feb 20 dropped, Mar 10 is 33 days after Feb 5: kept.
      final kept = SeasonalNudgeCalendar.applyFrequencyCap([
        rbi(2027, 2, 5),
        rbi(2027, 2, 20),
        rbi(2027, 3, 10),
      ]);
      expect(kept.map((n) => n.date.day), [5, 10]);
    });
  });

  group('rbiDecisionDays', () {
    test('are off by default: the list is empty', () {
      // Owner review 2026-12-18: RBI nudges are generic news and need yearly
      // upkeep, so only the FY-end nudge ships. The machinery below is still
      // tested with explicit lists so a later release can turn them on.
      expect(SeasonalNudgeCalendar.rbiDecisionDays, isEmpty);
    });
  });

  const rbiDays = [(2027, 2, 5)];

  group('upcoming', () {
    test('by default only the FY-end nudge', () {
      final upcoming = SeasonalNudgeCalendar.upcoming(DateTime(2026, 12, 13));
      expect(upcoming.map((n) => (n.kind, n.date)), [
        (SeasonalNudgeKind.fyEnd, DateTime(2027, 3, 28, 10)),
      ]);
    });

    test('without FY end and without RBI days: nothing', () {
      expect(
        SeasonalNudgeCalendar.upcoming(
          DateTime(2026, 12, 13),
          includeFyEnd: false,
        ),
        isEmpty,
      );
    });

    test('without FY end: only the RBI nudge', () {
      final upcoming = SeasonalNudgeCalendar.upcoming(
        DateTime(2026, 12, 13),
        rbiDecisionDays: rbiDays,
        includeFyEnd: false,
      );
      expect(upcoming.map((n) => n.kind), [SeasonalNudgeKind.rbiDecision]);
    });

    test('RBI ids are by position in the result, not the calendar', () {
      final upcoming = SeasonalNudgeCalendar.upcoming(
        DateTime(2026, 12, 13),
        rbiDecisionDays: rbiDays,
      );
      expect(upcoming.first.notificationId, NotificationIds.seasonalRbiBase);
    });

    test('never more RBI nudges than seasonalRbiSlots', () {
      // 40 days, two months apart, so the 30-day cap drops none.
      final days = [
        for (var i = 0; i < 40; i++) (2030 + i ~/ 6, 1 + (i % 6) * 2, 5),
      ];
      final upcoming = SeasonalNudgeCalendar.upcoming(
        DateTime(2026, 12, 13),
        rbiDecisionDays: days,
        includeFyEnd: false,
      );
      expect(upcoming, hasLength(NotificationIds.seasonalRbiSlots));
      expect(upcoming.map((n) => n.notificationId), [
        for (var k = 0; k < NotificationIds.seasonalRbiSlots; k++)
          NotificationIds.seasonalRbiBase + k,
      ]);
    });

    test('with an RBI day: it comes before FY end, both at 10:00', () {
      final upcoming = SeasonalNudgeCalendar.upcoming(
        DateTime(2026, 12, 13),
        rbiDecisionDays: rbiDays,
      );
      expect(upcoming.map((n) => (n.kind, n.date)), [
        (SeasonalNudgeKind.rbiDecision, DateTime(2027, 2, 5, 10)),
        (SeasonalNudgeKind.fyEnd, DateTime(2027, 3, 28, 10)),
      ]);
    });

    test('only future dates: on the day itself after 10:00 is past', () {
      final upcoming = SeasonalNudgeCalendar.upcoming(
        DateTime(2026, 10, 7, 10, 30),
        rbiDecisionDays: const [(2026, 10, 7), (2026, 12, 4)],
      );
      expect(upcoming.first.date, DateTime(2026, 12, 4, 10));
    });

    test('after FY end the next FY end rolls to the next year', () {
      final upcoming = SeasonalNudgeCalendar.upcoming(DateTime(2027, 3, 29));
      expect(upcoming.single.kind, SeasonalNudgeKind.fyEnd);
      expect(upcoming.single.date, DateTime(2028, 3, 28, 10));
    });

    test('a nudge shown just before now still holds back one just after', () {
      // Feb 5 2027 was shown on Feb 5. A hypothetical RBI day on Feb 20 is
      // capped even when the app is opened on Feb 6, because the cap runs
      // over the whole calendar, not only the future part.
      final upcoming = SeasonalNudgeCalendar.upcoming(
        DateTime(2027, 2, 6),
        rbiDecisionDays: const [(2027, 2, 5), (2027, 2, 20)],
      );
      expect(upcoming.map((n) => n.kind), [SeasonalNudgeKind.fyEnd]);
    });

    test('copy is calm and carries no amounts or rate numbers', () {
      for (final n in SeasonalNudgeCalendar.upcoming(
        DateTime(2026, 12, 13),
        rbiDecisionDays: rbiDays,
      )) {
        expect('${n.title} ${n.body}', isNot(matches(RegExp(r'[₹%]'))));
        expect(n.body, isNot(matches(RegExp(r'\d'))));
      }
    });
  });
}
