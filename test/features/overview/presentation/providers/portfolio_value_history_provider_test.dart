// The portfolio value chart in the base currency: other currencies are
// converted before anything is added (money rule 2), a currency with no rate
// makes the point unknown rather than a native amount under the base symbol,
// and archived investments are left out (money rule 9).
//
// The mock converts at 1 USD = 83 INR.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';
import 'package:inv_tracker/features/overview/presentation/providers/portfolio_value_history_provider.dart';

import '../../../../mocks/mock_currency_conversion_service.dart';
import '../../../investment/valuation/valuation_fixtures.dart';

final _today = DateTime(2026, 4, 20);

ProviderContainer _container({
  required List<InvestmentEntity> investments,
  required List<CashFlowEntity> cashFlows,
}) {
  final container = ProviderContainer(
    overrides: [
      valuationDateProvider.overrideWithValue(_today),
      allInvestmentsProvider.overrideWith((ref) => Stream.value(investments)),
      allCashFlowsStreamProvider.overrideWith((ref) => Stream.value(cashFlows)),
      archivedInvestmentsProvider.overrideWith((ref) => Stream.value([])),
      allValuationSnapshotsProvider.overrideWith((ref) => Stream.value([])),
      currencyCodeProvider.overrideWith((ref) => 'INR'),
      currencyConversionServiceProvider.overrideWithValue(
        MockCurrencyConversionService(),
      ),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<PortfolioValueSeries> _read(ProviderContainer container) async {
  final sub = container.listen(portfolioValueHistoryProvider, (_, _) {});
  addTearDown(sub.close);
  return container.read(portfolioValueHistoryProvider.future);
}

void main() {
  test('converts each currency to the base before adding', () async {
    final series = await _read(
      _container(
        investments: [
          testInvestment('a', type: InvestmentType.p2pLending),
          testInvestment('b', type: InvestmentType.p2pLending, currency: 'USD'),
        ],
        cashFlows: [
          testFlow('a', CashFlowType.invest, 100000, DateTime(2026, 2, 15)),
          testFlow(
            'b',
            CashFlowType.invest,
            1200,
            DateTime(2026, 3, 20),
            currency: 'USD',
          ),
        ],
      ),
    );
    expect(series.points.map((p) => p.date), [
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 31),
      _today,
    ]);
    // 1,200 USD x 83 = 99,600 INR, at today's rate for every point.
    expect(series.points.map((p) => p.value), [100000.0, 199600.0, 199600.0]);
    expect(series.convertedAtTodaysRates, isTrue);
    expect(series.hasEstimate, isTrue);
    expect(series.gapCount, 0);
  });

  test('a currency with no rate leaves the point unknown', () async {
    final series = await _read(
      _container(
        investments: [
          testInvestment('a', type: InvestmentType.p2pLending),
          testInvestment('b', type: InvestmentType.p2pLending, currency: 'XYZ'),
        ],
        cashFlows: [
          testFlow('a', CashFlowType.invest, 100000, DateTime(2026, 2, 15)),
          testFlow(
            'b',
            CashFlowType.invest,
            1200,
            DateTime(2026, 3, 20),
            currency: 'XYZ',
          ),
        ],
      ),
    );
    expect(series.points.map((p) => p.value), [100000.0, null, null]);
    expect(series.gapCount, 2);
    // Told apart from a missing value: adding a value would not fill them.
    expect(series.unconvertedCount, 2);
    expect(series.convertedAtTodaysRates, isFalse);
  });

  test('archived investments are left out', () async {
    final series = await _read(
      _container(
        investments: [
          testInvestment('a', type: InvestmentType.p2pLending),
          testInvestment(
            'b',
            type: InvestmentType.p2pLending,
            isArchived: true,
          ),
        ],
        cashFlows: [
          testFlow('a', CashFlowType.invest, 100000, DateTime(2026, 3, 15)),
          testFlow('b', CashFlowType.invest, 50000, DateTime(2026, 3, 15)),
        ],
      ),
    );
    expect(series.points.map((p) => p.value), [100000.0, 100000.0]);
  });

  test(
    'a large history is built off the UI thread with the same result',
    () async {
      // 250 monthly deposits of 1,000 into one loan: above the isolate
      // threshold (200 flows).
      final flows = [
        for (var m = 0; m < 250; m++)
          testFlow('a', CashFlowType.invest, 1000, DateTime(2005, m + 1, 5)),
      ];
      final series = await _read(
        _container(
          investments: [testInvestment('a', type: InvestmentType.p2pLending)],
          cashFlows: flows,
        ),
      );
      // 120 month ends at most, then today; every deposit is in by today.
      expect(series.points, hasLength(121));
      expect(series.points.last.value, 250000.0);
      // Deposits run from Jan 2005 to Oct 2025, so March 2026 holds all 250.
      expect(series.points[series.points.length - 2].value, 250000.0);
    },
  );
}
