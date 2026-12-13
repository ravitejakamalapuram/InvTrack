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
    test('are the six published FY2026-27 MPC decision days', () {
      expect(SeasonalNudgeCalendar.rbiDecisionDays, hasLength(6));
      expect(SeasonalNudgeCalendar.rbiDecisionDays.first, (2026, 4, 8));
      expect(SeasonalNudgeCalendar.rbiDecisionDays.last, (2027, 2, 5));
    });

    test('fit the reserved notification id range', () {
      expect(
        SeasonalNudgeCalendar.rbiDecisionDays.length,
        lessThanOrEqualTo(NotificationIds.seasonalRbiSlots),
      );
    });
  });

  group('upcoming', () {
    test('from 13 Dec 2026: the Feb RBI day then FY end, at 10:00', () {
      final upcoming = SeasonalNudgeCalendar.upcoming(DateTime(2026, 12, 13));
      expect(upcoming.map((n) => (n.kind, n.date)), [
        (SeasonalNudgeKind.rbiDecision, DateTime(2027, 2, 5, 10)),
        (SeasonalNudgeKind.fyEnd, DateTime(2027, 3, 28, 10)),
      ]);
    });

    test('only future dates: on the day itself after 10:00 is past', () {
      final upcoming = SeasonalNudgeCalendar.upcoming(
        DateTime(2026, 10, 7, 10, 30),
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
      for (final n in SeasonalNudgeCalendar.upcoming(DateTime(2026, 12, 13))) {
        expect('${n.title} ${n.body}', isNot(matches(RegExp(r'[₹%]'))));
        expect(n.body, isNot(matches(RegExp(r'\d'))));
      }
    });
  });
}
