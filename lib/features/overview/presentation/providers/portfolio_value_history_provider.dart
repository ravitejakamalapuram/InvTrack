/// The "Portfolio value over time" chart's data, in the base currency.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/calculations/calculation_engine_provider.dart';
import 'package:inv_tracker/core/calculations/portfolio_value_history.dart';
import 'package:inv_tracker/core/utils/async_value_utils.dart';
import 'package:inv_tracker/core/utils/batch_currency_converter.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/valuation_providers.dart';

/// One point of the chart.
class PortfolioValueChartPoint {
  /// Date-only: a month end, or today for the last point.
  final DateTime date;
  final bool isToday;

  /// In the base currency. Null when the value is not known that day: an
  /// investment held then had no value, or a currency could not be
  /// converted. Never a partial total.
  final double? value;

  /// Whether [value] includes an estimate.
  final bool isEstimate;

  /// Whether [value] is unknown only because a currency had no rate.
  final bool unconverted;

  /// Whether [value] includes amounts converted at today's rates.
  final bool converted;

  /// Whether one of those rates is the last known one, not today's.
  final bool staleRate;

  const PortfolioValueChartPoint({
    required this.date,
    required this.isToday,
    required this.value,
    required this.isEstimate,
    this.unconverted = false,
    this.converted = false,
    this.staleRate = false,
  });
}

/// What the chart shows: the points, oldest first, and what its notes say.
class PortfolioValueSeries {
  final List<PortfolioValueChartPoint> points;

  /// The base currency the values are in. A series in another currency
  /// (the user just switched) is never shown under the new symbol.
  final String? currency;

  const PortfolioValueSeries({required this.points, this.currency});

  static const empty = PortfolioValueSeries(points: []);

  /// Whether any value includes another currency converted at today's rate.
  bool get convertedAtTodaysRates => points.any((p) => p.converted);

  /// Points with no known value, whatever the reason.
  int get gapCount => points.where((p) => p.value == null).length;

  /// Points left unknown only because a currency had no rate.
  int get unconvertedCount => points.where((p) => p.unconverted).length;

  bool get hasEstimate => points.any((p) => p.value != null && p.isEstimate);
}

/// Input of [PortfolioValueHistory.build], small enough to copy into an
/// isolate.
typedef _HistoryArgs = ({
  List<InvestmentEntity> investments,
  List<CashFlowEntity> cashFlows,
  Map<String, List<InvestmentValuationSnapshot>> snapshots,
  DateTime asOf,
});

List<PortfolioValuePoint> _buildHistory(_HistoryArgs args) =>
    PortfolioValueHistory.build(
      investments: args.investments,
      cashFlows: args.cashFlows,
      asOf: args.asOf,
      snapshots: args.snapshots,
    );

/// Below this many cash flows the history takes a few milliseconds, less
/// than starting an isolate; above it, the Overview must not drop frames.
const _isolateMinFlows = 200;

/// The portfolio's value at each month end, then today, in the base
/// currency, from [PortfolioValueHistory]. Values in other currencies are
/// converted at today's rate (one per currency), and the card says so;
/// historical rates belong to #759.
final portfolioValueHistoryProvider = FutureProvider<PortfolioValueSeries>((
  ref,
) async {
  // Active means not archived (money rule 9); closed ones count while open.
  final investments = await dataOf(ref.watch(activeInvestmentsProvider));
  // Already without flows dated after today.
  final cashFlows = await dataOf(ref.watch(validCashFlowsProvider));
  final snapshots = await dataOf(
    ref.watch(valuationSnapshotsByInvestmentProvider),
  );
  final today = ref.watch(valuationDateProvider);
  final baseCurrency = ref.watch(currencyCodeProvider);
  final engine = ref.watch(calculationEngineProvider);

  final _HistoryArgs args = (
    investments: investments,
    cashFlows: cashFlows,
    snapshots: snapshots,
    asOf: today,
  );
  final history = cashFlows.length < _isolateMinFlows
      ? _buildHistory(args)
      : await compute(_buildHistory, args);
  if (history.isEmpty) {
    return PortfolioValueSeries(points: const [], currency: baseCurrency);
  }

  // Today's rate for each other currency, fetched once. A currency with no
  // rate leaves its points unknown rather than show a native amount under
  // the base symbol (money rule 2). When today's rate cannot be fetched,
  // the last known one is used and the card says so.
  final rates = <String, double?>{};
  final staleRates = <String>{};
  for (final point in history) {
    if (!point.isComplete) continue;
    for (final currency in point.totalsByCurrency.keys) {
      if (currency == baseCurrency || rates.containsKey(currency)) continue;
      double? rate;
      if (engine.currency.isAvailable) {
        try {
          rate = await engine.currency.convert(
            amount: 1,
            from: currency,
            to: baseCurrency,
            fallbackStrategy: ConversionFallbackStrategy.throwError,
          );
        } catch (_) {
          try {
            rate = await engine.currency.getLastKnownRate(
              from: currency,
              to: baseCurrency,
            );
            if (rate != null) staleRates.add(currency);
          } catch (_) {
            rate = null;
          }
        }
      }
      rates[currency] = rate != null && rate.isFinite && rate > 0 ? rate : null;
    }
  }

  final points = <PortfolioValueChartPoint>[];
  for (final point in history) {
    double? value;
    if (point.isComplete) {
      var total = 0.0;
      var known = true;
      for (final entry in point.totalsByCurrency.entries) {
        if (entry.key == baseCurrency) {
          total += entry.value;
          continue;
        }
        final rate = rates[entry.key];
        if (rate == null) {
          known = false;
          break;
        }
        total += entry.value * rate;
      }
      if (known) value = total;
    }
    points.add(
      PortfolioValueChartPoint(
        date: point.date,
        isToday: point.isToday,
        value: value,
        isEstimate: point.isEstimate,
        unconverted: point.isComplete && value == null,
        converted:
            value != null &&
            point.totalsByCurrency.keys.any((c) => c != baseCurrency),
        staleRate:
            value != null &&
            point.totalsByCurrency.keys.any(staleRates.contains),
      ),
    );
  }
  return PortfolioValueSeries(points: points, currency: baseCurrency);
});
