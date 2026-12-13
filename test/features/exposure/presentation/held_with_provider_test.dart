import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/calculation_engine.dart';
import 'package:inv_tracker/core/calculations/calculation_engine_provider.dart';
import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/calculations/modules/currency_module.dart';
import 'package:inv_tracker/core/utils/batch_currency_converter.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/exposure/domain/held_with_exposure.dart';
import 'package:inv_tracker/features/exposure/presentation/providers/held_with_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/valuation_providers.dart';

/// Converts INR to USD at 0.012, as the real converter would.
class _InrToUsd extends CurrencyConverterModule {
  _InrToUsd() : super(null);

  @override
  bool get isAvailable => true;

  @override
  Future<List<CashFlowEntity>> batchConvert({
    required List<CashFlowEntity> cashFlows,
    required String baseCurrency,
    ConversionFallbackStrategy fallbackStrategy =
        ConversionFallbackStrategy.useLastKnown,
  }) async => [
    for (final cf in cashFlows)
      cf.currency == 'INR'
          ? cf.copyWith(amount: cf.amount * 0.012, currency: baseCurrency)
          : cf,
  ];
}

InvestmentEntity _inv(String id, String platform) => InvestmentEntity(
  id: id,
  name: id,
  type: InvestmentType.fixedDeposit,
  status: InvestmentStatus.open,
  createdAt: DateTime(2024, 1, 1),
  updatedAt: DateTime(2024, 1, 1),
  platform: platform,
  currency: 'INR',
);

CashFlowEntity _value(String id, double amount, String currency) =>
    CashFlowEntity(
      id: '${TerminalValues.idPrefix}$id',
      investmentId: id,
      date: DateTime(2026, 12, 13),
      type: CashFlowType.returnFlow,
      amount: amount,
      currency: currency,
      createdAt: DateTime(2026, 12, 13),
    );

ProviderContainer _container({
  required String base,
  required String snapshotBase,
  required Map<String, TerminalValues> byInvestment,
  Map<String, TerminalValues>? unconverted,
}) {
  final c = ProviderContainer(
    overrides: [
      currencyCodeProvider.overrideWithValue(base),
      activeInvestmentsProvider.overrideWithValue(
        AsyncData([_inv('a', 'HDFC Bank'), _inv('b', 'HDFC Bank')]),
      ),
      convertedTerminalValuesProvider.overrideWith(
        (ref) async => ConvertedTerminalValues(
          snapshot: ConvertedCashFlows(
            baseCurrency: snapshotBase,
            cashFlows: const [],
            source: const [],
          ),
          byInvestment: byInvestment,
          unconverted: unconverted ?? byInvestment,
        ),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<AsyncValue<HeldWithExposure>> _settle(ProviderContainer c) async {
  c.listen(heldWithExposureProvider, (_, _) {});
  await c.read(convertedTerminalValuesProvider.future);
  return c.read(heldWithExposureProvider);
}

void main() {
  test('sums the converted current values and flags the bank', () async {
    final c = _container(
      base: 'INR',
      snapshotBase: 'INR',
      byInvestment: {
        'a': TerminalValues(flows: [_value('a', 300000.25, 'INR')]),
        'b': TerminalValues(flows: [_value('b', 250000, 'INR')]),
      },
    );
    final e = (await _settle(c)).requireValue;
    expect(e.groups.single.total, 550000.25);
    expect(e.groups.single.amountAboveCover, 50000.25);
  });

  test(
    'a value left in another currency counts as missing, not added',
    () async {
      final c = _container(
        base: 'INR',
        snapshotBase: 'INR',
        byInvestment: {
          'a': TerminalValues(flows: [_value('a', 1000, 'INR')]),
          'b': TerminalValues(flows: [_value('b', 9000, 'USD')]),
        },
      );
      final g = (await _settle(c)).requireValue.groups.single;
      expect(g.total, 1000);
      expect(g.missingValueCount, 1);
    },
  );

  test('stays loading while values are in another base currency', () async {
    final c = _container(
      base: 'USD',
      snapshotBase: 'INR',
      byInvestment: {
        'a': TerminalValues(flows: [_value('a', 1000, 'INR')]),
      },
    );
    expect((await _settle(c)).isLoading, isTrue);
  });

  test(
    'a USD base shows USD but checks the INR values before conversion',
    () async {
      final c = _container(
        base: 'USD',
        snapshotBase: 'USD',
        byInvestment: {
          'a': TerminalValues(flows: [_value('a', 3613.25, 'USD')]),
          'b': TerminalValues(flows: [_value('b', 3011.04, 'USD')]),
        },
        unconverted: {
          'a': TerminalValues(flows: [_value('a', 300000.25, 'INR')]),
          'b': TerminalValues(flows: [_value('b', 250000, 'INR')]),
        },
      );
      final g = (await _settle(c)).requireValue.groups.single;
      expect(g.total, 6624.29);
      expect(g.insuredDepositTotal, 550000.25);
      expect(g.amountAboveCover, 50000.25);
    },
  );

  test('the real provider keeps each INR value before conversion', () async {
    final fd = InvestmentEntity(
      id: 'fd',
      name: 'HDFC FD',
      type: InvestmentType.fixedDeposit,
      status: InvestmentStatus.open,
      createdAt: DateTime(2024, 1, 1),
      updatedAt: DateTime(2024, 1, 1),
      platform: 'HDFC Bank',
      currency: 'INR',
      currentValue: 550000.25,
      currentValueDate: DateTime(2026, 12, 1),
    );
    final invest = CashFlowEntity(
      id: 'i1',
      investmentId: 'fd',
      date: DateTime(2025, 1, 1),
      type: CashFlowType.invest,
      amount: 500000,
      currency: 'INR',
      createdAt: DateTime(2025, 1, 1),
    );
    final engine = CalculationEngine()
      ..registerModule<CurrencyConverterModule>(_InrToUsd());
    final c = ProviderContainer(
      overrides: [
        currencyCodeProvider.overrideWithValue('USD'),
        calculationEngineProvider.overrideWithValue(engine),
        activeInvestmentsProvider.overrideWithValue(AsyncData([fd])),
        valuationSnapshotsByInvestmentProvider.overrideWithValue(
          const AsyncData({}),
        ),
        valuationDateProvider.overrideWithValue(DateTime(2026, 12, 13)),
        convertedCashFlowsSnapshotProvider.overrideWith(
          (ref) async => ConvertedCashFlows(
            baseCurrency: 'USD',
            cashFlows: [invest.copyWith(amount: 6000, currency: 'USD')],
            source: [invest],
          ),
        ),
      ],
    );
    addTearDown(c.dispose);

    final converted = await c.read(convertedTerminalValuesProvider.future);
    expect(converted.unconverted['fd']!.flows.single.amount, 550000.25);
    expect(converted.unconverted['fd']!.flows.single.currency, 'INR');
    expect(converted.byInvestment['fd']!.flows.single.currency, 'USD');
    expect(
      converted.byInvestment['fd']!.flows.single.amount,
      closeTo(6600.003, 1e-9),
    );

    final g = (await _settle(c)).requireValue.groups.single;
    expect(g.insuredDepositTotal, 550000.25);
    expect(g.amountAboveCover, 50000.25);
  });
}
