/// The "Portfolio value over time" chart's data, in the base currency.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/calculations/calculation_engine_provider.dart';
import 'package:inv_tracker/core/calculations/portfolio_value_history.dart';
import 'package:inv_tracker/core/utils/async_value_utils.dart';
import 'package:inv_tracker/core/utils/batch_currency_converter.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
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

  const PortfolioValueChartPoint({
    required this.date,
    required this.isToday,
    required this.value,
    required this.isEstimate,
  });
}

/// What the chart shows: the points, oldest first, and what its notes say.
class PortfolioValueSeries {
  final List<PortfolioValueChartPoint> points;

  /// Whether values in another currency were converted at today's rates.
  final bool convertedAtTodaysRates;

  const PortfolioValueSeries({
    required this.points,
    required this.convertedAtTodaysRates,
  });

  static const empty = PortfolioValueSeries(
    points: [],
    convertedAtTodaysRates: false,
  );

  /// Points with no known value.
  int get gapCount => points.where((p) => p.value == null).length;

  bool get hasEstimate => points.any((p) => p.value != null && p.isEstimate);
}

/// The portfolio's value at each month end, then today, in the base
/// currency, from [PortfolioValueHistory]. Values in other currencies are
/// converted at today's rates, as the Overview's current value is; historical
/// rates belong to #759.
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

  final history = PortfolioValueHistory.build(
    investments: investments,
    cashFlows: cashFlows,
    asOf: today,
    snapshots: snapshots,
  );
  if (history.isEmpty) return PortfolioValueSeries.empty;

  // One synthetic flow per point and foreign currency, converted together
  // (the converter fetches each rate once).
  final foreign = <CashFlowEntity>[];
  for (var i = 0; i < history.length; i++) {
    final point = history[i];
    if (!point.isComplete) continue;
    for (final entry in point.totalsByCurrency.entries) {
      if (entry.key == baseCurrency) continue;
      foreign.add(
        CashFlowEntity(
          id: '$i|${entry.key}',
          investmentId: '',
          date: point.date,
          type: CashFlowType.returnFlow,
          amount: entry.value,
          createdAt: point.date,
          currency: entry.key,
        ),
      );
    }
  }
  final converted = <String, double>{};
  if (foreign.isNotEmpty && engine.currency.isAvailable) {
    final result = await engine.currency.batchConvert(
      cashFlows: foreign,
      baseCurrency: baseCurrency,
      fallbackStrategy: ConversionFallbackStrategy.useLastKnown,
    );
    for (final cf in result) {
      // A flow left in its own currency had no rate: that point is unknown.
      if (cf.currency == baseCurrency) converted[cf.id] = cf.amount;
    }
  }

  final points = <PortfolioValueChartPoint>[];
  for (var i = 0; i < history.length; i++) {
    final point = history[i];
    double? value;
    if (point.isComplete) {
      var total = 0.0;
      var known = true;
      for (final entry in point.totalsByCurrency.entries) {
        if (entry.key == baseCurrency) {
          total += entry.value;
          continue;
        }
        final amount = converted['$i|${entry.key}'];
        if (amount == null) {
          known = false;
          break;
        }
        total += amount;
      }
      value = known ? total : null;
    }
    points.add(
      PortfolioValueChartPoint(
        date: point.date,
        isToday: point.isToday,
        value: value,
        isEstimate: point.isEstimate,
      ),
    );
  }
  return PortfolioValueSeries(
    points: points,
    convertedAtTodaysRates: foreign.isNotEmpty,
  );
});
