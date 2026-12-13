import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/calculation_engine.dart';
import 'package:inv_tracker/core/calculations/calculation_engine_provider.dart';
import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/calculations/modules/currency_module.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/exposure/domain/held_with_exposure.dart';
import 'package:inv_tracker/features/exposure/presentation/providers/held_with_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';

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

class _Currency extends CurrencyConverterModule {
  final double? inrToBase;
  _Currency(this.inrToBase) : super(null);

  @override
  Future<double> rateToday({required String from, required String to}) async {
    final r = inrToBase;
    if (r == null) throw CurrencyConversionException('no rate');
    return r;
  }
}

ProviderContainer _container({
  required String base,
  required String snapshotBase,
  required Map<String, TerminalValues> byInvestment,
  double? inrToBase,
}) {
  final engine = CalculationEngine()
    ..registerModule<CurrencyConverterModule>(_Currency(inrToBase));
  final c = ProviderContainer(
    overrides: [
      currencyCodeProvider.overrideWithValue(base),
      calculationEngineProvider.overrideWithValue(engine),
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
  await c.read(dicgcCoverInBaseProvider.future);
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
      inrToBase: 0.012,
      byInvestment: {
        'a': TerminalValues(flows: [_value('a', 1000, 'INR')]),
      },
    );
    expect((await _settle(c)).isLoading, isTrue);
  });

  test('converts the ₹5 lakh cover to a non-INR base currency', () async {
    final c = _container(
      base: 'USD',
      snapshotBase: 'USD',
      inrToBase: 0.012,
      byInvestment: {
        'a': TerminalValues(flows: [_value('a', 6500, 'USD')]),
      },
    );
    final e = (await _settle(c)).requireValue;
    expect(e.coverInBase, closeTo(6000, 1e-9));
    expect(e.groups.single.amountAboveCover, 500);
  });

  test('skips the check when there is no INR rate', () async {
    final c = _container(
      base: 'USD',
      snapshotBase: 'USD',
      byInvestment: {
        'a': TerminalValues(flows: [_value('a', 1e9, 'USD')]),
      },
    );
    final e = (await _settle(c)).requireValue;
    expect(e.insuranceChecked, isFalse);
    expect(e.aboveCover, isEmpty);
  });
}
