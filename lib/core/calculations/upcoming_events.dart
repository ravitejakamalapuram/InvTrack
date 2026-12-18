import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

/// What kind of date an [UpcomingEvent] marks.
enum UpcomingEventKind {
  /// An open investment reaches its maturity date.
  maturity,

  /// A future-dated INCOME or RETURN payment is still to come. It is saved but does not
  /// count in any metric until its day (see `SettledCashFlows`).
  payout,
}

/// One dated entry in the maturity and payout calendar.
///
/// A projection of saved data, never a cash flow: it changes no metric.
class UpcomingEvent {
  /// The cash flow id for a payout, the investment id for a maturity.
  final String id;
  final UpcomingEventKind kind;
  final String investmentId;

  /// Date only (no time of day).
  final DateTime date;

  /// The saved amount in [currency] for a payout; null for a maturity, whose
  /// value is not known in advance. Never converted or summed.
  final double? amount;
  final String? currency;

  const UpcomingEvent({
    required this.id,
    required this.kind,
    required this.investmentId,
    required this.date,
    this.amount,
    this.currency,
  });
}

/// The calendar of dates that are still ahead, built from saved investments
/// and cash flows. Pure and UI-free so other surfaces (a home-screen widget)
/// can reuse it: [next] is the earliest upcoming event.
class UpcomingEvents {
  /// Maturities dated today or later and payouts dated after today, earliest
  /// first.
  final List<UpcomingEvent> upcoming;

  /// Maturities already past for investments still open: the user may want to
  /// close them or record the payout. Latest first.
  final List<UpcomingEvent> matured;

  const UpcomingEvents({required this.upcoming, required this.matured});

  UpcomingEvent? get next => upcoming.isEmpty ? null : upcoming.first;

  /// Only open, non-archived investments take part (archived ones are left out
  /// of everything, money rule 9). Dates compare as dates, not instants.
  /// [horizonDays] limits [upcoming] to that many days ahead; null keeps all.
  static UpcomingEvents build({
    required Iterable<InvestmentEntity> investments,
    required Iterable<CashFlowEntity> cashFlows,
    required DateTime today,
    int? horizonDays,
  }) {
    final day = _dateOnly(today);
    final limit = horizonDays == null
        ? null
        : DateTime(day.year, day.month, day.day + horizonDays);
    final live = {
      for (final i in investments)
        if (!i.isArchived && i.status == InvestmentStatus.open) i.id: i,
    };

    final upcoming = <UpcomingEvent>[];
    final matured = <UpcomingEvent>[];

    for (final inv in live.values) {
      final maturity = inv.calculatedMaturityDate;
      if (maturity == null) continue;
      final date = _dateOnly(maturity);
      final event = UpcomingEvent(
        id: inv.id,
        kind: UpcomingEventKind.maturity,
        investmentId: inv.id,
        date: date,
      );
      if (date.isBefore(day)) {
        matured.add(event);
      } else {
        upcoming.add(event);
      }
    }

    for (final flow in cashFlows) {
      if (flow.type != CashFlowType.income &&
          flow.type != CashFlowType.returnFlow) {
        continue;
      }
      if (!live.containsKey(flow.investmentId)) continue;
      // Strictly after today: a flow dated today already counts in the
      // returns (SettledCashFlows), so it is not "still to come".
      if (!_dateOnly(flow.date).isAfter(day)) continue;
      upcoming.add(
        UpcomingEvent(
          id: flow.id,
          kind: UpcomingEventKind.payout,
          investmentId: flow.investmentId,
          date: _dateOnly(flow.date),
          amount: flow.amount,
          currency: flow.currency,
        ),
      );
    }

    final bounded = limit == null
        ? upcoming
        : upcoming.where((e) => !e.date.isAfter(limit)).toList();
    // Stable order: date, then payouts before the maturity that closes them
    // out, then id.
    bounded.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      final byKind = b.kind.index.compareTo(a.kind.index);
      return byKind != 0 ? byKind : a.id.compareTo(b.id);
    });
    matured.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
    return UpcomingEvents(upcoming: bounded, matured: matured);
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
