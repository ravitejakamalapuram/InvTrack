import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/calculations/valuation_snapshot_selector.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

/// The portfolio's value on one day, still in each investment's own
/// currency: amounts in different currencies are never added here (money
/// rule 2). The caller converts [totalsByCurrency] to the base currency.
class PortfolioValuePoint {
  /// Date-only: a month end, or the as-of day for the last point.
  final DateTime date;

  /// Whether this is the as-of day (today) rather than a month end.
  final bool isToday;

  /// Sum of the known values, per currency. Never treat it as the total
  /// when [missingCount] is not zero.
  final Map<String, double> totalsByCurrency;

  /// Investments held that day.
  final int heldCount;

  /// Investments held that day with no value. A point with any is a gap,
  /// never a partial total.
  final int missingCount;

  /// Whether any value is an estimate (accrued interest or outstanding
  /// principal) rather than one the user entered.
  final bool isEstimate;

  const PortfolioValuePoint({
    required this.date,
    required this.isToday,
    required this.totalsByCurrency,
    required this.heldCount,
    required this.missingCount,
    required this.isEstimate,
  });

  /// Whether the total is known: every investment held had a value. A day
  /// when nothing was held is known, and its value is zero.
  bool get isComplete => missingCount == 0;
}

/// The portfolio's value at each month end, then today: the history behind
/// the "Portfolio value over time" chart. One implementation (money rule 3);
/// each investment is valued by [CurrentValueCalculator.valuationOnDay], so
/// the last point is valued like the Overview's current value.
abstract final class PortfolioValueHistory {
  /// Months of history at most, so a very old first cash flow cannot make
  /// the chart (or the work behind it) unbounded.
  static const maxMonths = 120;

  /// Points from the month of the first cash flow or dated value up to
  /// [asOf]: the last day of each month before the month of [asOf], then
  /// [asOf] itself. Empty when nothing was ever held.
  ///
  /// Archived investments are left out (money rule 9), as are cash flows
  /// dated after [asOf]. [snapshots] are the dated valuations by investment
  /// id.
  static List<PortfolioValuePoint> build({
    required List<InvestmentEntity> investments,
    required List<CashFlowEntity> cashFlows,
    required DateTime asOf,
    Map<String, List<InvestmentValuationSnapshot>> snapshots = const {},
  }) {
    final today = _dateOnly(asOf);
    final included = [
      for (final i in investments)
        if (!i.isArchived) i,
    ];
    final ids = {for (final i in included) i.id};
    final flowsBy = <String, List<CashFlowEntity>>{};
    DateTime? first;
    for (final cf in cashFlows) {
      if (!ids.contains(cf.investmentId)) continue;
      final d = _dateOnly(cf.date);
      if (d.isAfter(today)) continue;
      flowsBy.putIfAbsent(cf.investmentId, () => []).add(cf);
      if (first == null || d.isBefore(first)) first = d;
    }
    for (final i in included) {
      for (final s
          in snapshots[i.id] ?? const <InvestmentValuationSnapshot>[]) {
        if (!ValuationSnapshotSelector.applies(s, i.id, i.currency)) continue;
        final d = _dateOnly(s.effectiveDate);
        if (d.isAfter(today)) continue;
        if (first == null || d.isBefore(first)) first = d;
      }
    }
    if (first == null) return const [];

    final days = dates(from: first, asOf: today);
    return [
      for (final day in days)
        _pointOn(day, day == today, included, flowsBy, snapshots),
    ];
  }

  /// The last day of each month from the month of [from] to the month
  /// before [asOf], then [asOf]; at most [maxMonths] month ends, the most
  /// recent ones.
  static List<DateTime> dates({
    required DateTime from,
    required DateTime asOf,
  }) {
    final today = _dateOnly(asOf);
    final result = <DateTime>[];
    var year = from.year;
    var month = from.month;
    while (year < today.year || (year == today.year && month < today.month)) {
      // Day 0 of the next month is the last day of this one.
      result.add(DateTime(year, month + 1, 0));
      month++;
      if (month > 12) {
        month = 1;
        year++;
      }
    }
    final ends = result.length > maxMonths
        ? result.sublist(result.length - maxMonths)
        : result;
    return [...ends, today];
  }

  static PortfolioValuePoint _pointOn(
    DateTime day,
    bool isToday,
    List<InvestmentEntity> investments,
    Map<String, List<CashFlowEntity>> flowsBy,
    Map<String, List<InvestmentValuationSnapshot>> snapshots,
  ) {
    final totals = <String, double>{};
    var held = 0;
    var missing = 0;
    var isEstimate = false;
    for (final investment in investments) {
      final result = CurrentValueCalculator.valuationOnDay(
        investment,
        flowsBy[investment.id] ?? const [],
        on: day,
        snapshots: snapshots[investment.id] ?? const [],
      );
      switch (result.state) {
        case DayValuationState.notHeld:
          continue;
        case DayValuationState.missing:
          held++;
          missing++;
        case DayValuationState.valued:
          held++;
          final v = result.valuation!;
          totals[v.currency] = (totals[v.currency] ?? 0) + v.amount;
          isEstimate = isEstimate || v.isEstimate;
      }
    }
    return PortfolioValuePoint(
      date: day,
      isToday: isToday,
      totalsByCurrency: totals,
      heldCount: held,
      missingCount: missing,
      isEstimate: isEstimate,
    );
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
