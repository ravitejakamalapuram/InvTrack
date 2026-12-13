/// The calendar behind the seasonal nudges: calm, news-pegged notes for
/// India (INR) users.
///
/// Two kinds exist, and no others:
/// - the financial year ends (28 March, 10:00 local, three days before it
///   ends on 31 March);
/// - an RBI Monetary Policy Committee decision day (10:00 local).
///
/// To avoid notification fatigue (#780) at most one nudge is scheduled in any
/// rolling 30 days. The cap is a pure function of the calendar, so it is the
/// same whenever the app is opened, and needs no stored state: the nudges are
/// rescheduled on app start like the tax reminders.
///
/// The copy never carries an amount, a name or a rate figure, and gives no
/// advice.
library;

import 'package:inv_tracker/core/notifications/notification_constants.dart';

/// What a seasonal nudge is about.
enum SeasonalNudgeKind {
  /// The Indian financial year is about to end.
  fyEnd,

  /// The RBI announces its rate decision today.
  rbiDecision,
}

/// One nudge: when it fires and what it is about.
class SeasonalNudge {
  /// The local date and time the nudge fires.
  final DateTime date;
  final SeasonalNudgeKind kind;

  /// Position of an RBI nudge among the RBI nudges returned by
  /// [SeasonalNudgeCalendar.upcoming], so each one has its own notification
  /// id ([NotificationIds.seasonalRbiBase] + this).
  final int rbiIndex;

  const SeasonalNudge({
    required this.date,
    required this.kind,
    this.rbiIndex = 0,
  });

  int get notificationId => switch (kind) {
    SeasonalNudgeKind.fyEnd => NotificationIds.seasonalFyEnd,
    SeasonalNudgeKind.rbiDecision => NotificationIds.seasonalRbiBase + rbiIndex,
  };

  String get title => switch (kind) {
    SeasonalNudgeKind.fyEnd => 'The financial year ends in 3 days',
    SeasonalNudgeKind.rbiDecision => 'RBI announces its rate decision today',
  };

  String get body => switch (kind) {
    SeasonalNudgeKind.fyEnd =>
      'A good moment to update current values for your open investments.',
    SeasonalNudgeKind.rbiDecision =>
      'If you hold FDs or bonds, you may want to note when they renew.',
  };

  /// Payload for a tap; opens the dashboard.
  String get payloadKey => switch (kind) {
    SeasonalNudgeKind.fyEnd => 'fy_end',
    SeasonalNudgeKind.rbiDecision => 'rbi',
  };
}

class SeasonalNudgeCalendar {
  const SeasonalNudgeCalendar._();

  /// Hour of the day (local) every nudge fires.
  static const int hour = 10;

  /// No two nudges within this many days of each other.
  static const int minGapDays = 30;

  /// RBI Monetary Policy Committee decision days (year, month, day): the last
  /// day of each meeting, FY2026-27.
  /// Source: rbi.org.in press release prid=62422.
  ///
  /// MAINTENANCE: the FY2027-28 schedule is not published yet. When the RBI
  /// releases it, append the new days. Any number is fine: only the next
  /// [NotificationIds.seasonalRbiSlots] upcoming ones are scheduled. Until
  /// then only the FY-end nudge is scheduled after 5 February 2027.
  static const List<(int, int, int)> rbiDecisionDays = [
    (2026, 4, 8),
    (2026, 6, 5),
    (2026, 8, 5),
    (2026, 10, 7),
    (2026, 12, 4),
    (2027, 2, 5),
  ];

  /// Keeps candidates greedily by date: a candidate less than [minGapDays]
  /// days after the previously kept one is dropped. Days are compared as
  /// calendar dates, so the hour of day does not matter.
  static List<SeasonalNudge> applyFrequencyCap(
    Iterable<SeasonalNudge> candidates,
  ) {
    final sorted = [...candidates]..sort((a, b) => a.date.compareTo(b.date));
    final kept = <SeasonalNudge>[];
    for (final c in sorted) {
      if (kept.isNotEmpty &&
          _daysBetween(kept.last.date, c.date) < minGapDays) {
        continue;
      }
      kept.add(c);
    }
    return kept;
  }

  /// The nudges to schedule after [now], oldest first.
  ///
  /// The cap runs over the whole calendar (including days already past), so a
  /// nudge that was shown a few days ago still holds back one that follows
  /// it, whatever day the app was opened. Only dates after [now] are
  /// returned.
  ///
  /// RBI nudges get their notification id by position in the result, and at
  /// most [NotificationIds.seasonalRbiSlots] are returned. With
  /// [includeFyEnd] false (the 80C tax reminder on 24 March already marks the
  /// year end) no FY-end nudge is returned.
  static List<SeasonalNudge> upcoming(
    DateTime now, {
    bool includeFyEnd = true,
    List<(int, int, int)> rbiDecisionDays =
        SeasonalNudgeCalendar.rbiDecisionDays,
  }) {
    final candidates = <SeasonalNudge>[
      for (var i = 0; i < rbiDecisionDays.length; i++)
        SeasonalNudge(
          date: DateTime(
            rbiDecisionDays[i].$1,
            rbiDecisionDays[i].$2,
            rbiDecisionDays[i].$3,
            hour,
          ),
          kind: SeasonalNudgeKind.rbiDecision,
        ),
      // 28 March of the year before, this year and next: enough to hold back
      // an RBI day and to find the next one after [now].
      if (includeFyEnd)
        for (final year in [now.year - 1, now.year, now.year + 1])
          SeasonalNudge(
            date: DateTime(year, 3, 28, hour),
            kind: SeasonalNudgeKind.fyEnd,
          ),
    ];
    final capped = applyFrequencyCap(candidates);
    // Only the next FY end is scheduled (one id), never a later year's.
    var fyEndSeen = false;
    var rbiCount = 0;
    final result = <SeasonalNudge>[];
    for (final n in capped.where((n) => n.date.isAfter(now))) {
      if (n.kind == SeasonalNudgeKind.fyEnd) {
        if (fyEndSeen) continue;
        fyEndSeen = true;
      }
      if (n.kind == SeasonalNudgeKind.rbiDecision) {
        if (rbiCount >= NotificationIds.seasonalRbiSlots) continue;
        result.add(
          SeasonalNudge(date: n.date, kind: n.kind, rbiIndex: rbiCount++),
        );
        continue;
      }
      result.add(n);
    }
    return result;
  }

  static int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
