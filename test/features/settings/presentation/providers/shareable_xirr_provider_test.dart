import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/xirr_solver.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_stats.dart';
import 'package:inv_tracker/features/investment/presentation/providers/multi_currency_providers.dart';
import 'package:inv_tracker/features/settings/presentation/providers/app_share_provider.dart';
import 'package:inv_tracker/features/settings/presentation/providers/sample_data_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Demo figures only.
final _paidOut = InvestmentStats(
  totalInvested: 100000,
  totalReturned: 120000,
  netCashFlow: 20000,
  absoluteReturn: 20,
  moic: 1.2,
  xirr: 0.094,
  cashFlowCount: 2,
  firstCashFlowDate: DateTime(2024, 10, 1),
  lastCashFlowDate: DateTime(2026, 10, 1),
);

final _awaiting = InvestmentStats(
  totalInvested: 100000,
  totalReturned: 0,
  netCashFlow: -100000,
  absoluteReturn: -100,
  moic: 0,
  xirr: null,
  xirrMethod: XirrMethod.undefined,
  cashFlowCount: 1,
  firstCashFlowDate: DateTime(2026, 1, 1),
  lastCashFlowDate: DateTime(2026, 1, 1),
);

class _SampleOn extends SampleDataModeNotifier {
  @override
  SampleDataState build() => const SampleDataState(isActive: true);
}

Future<ProviderContainer> _container({
  required InvestmentStats global,
  bool openPending = false,
  InvestmentStats? open,
  bool privacy = false,
  bool sample = false,
}) async {
  SharedPreferences.setMockInitialValues({
    if (privacy) 'privacy_mode_enabled': true,
  });
  final sp = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      multiCurrencyGlobalStatsProvider.overrideWith((ref) async => global),
      multiCurrencyOpenStatsProvider.overrideWith(
        (ref) => openPending
            ? Completer<InvestmentStats>().future
            : Future.value(open ?? InvestmentStats.empty()),
      ),
      if (sample) sampleDataModeProvider.overrideWith(_SampleOn.new),
    ],
  );
  addTearDown(c.dispose);
  // Let both async stats providers resolve.
  await c.read(multiCurrencyGlobalStatsProvider.future);
  if (!openPending) await c.read(multiCurrencyOpenStatsProvider.future);
  return c;
}

void main() {
  test('an annualised portfolio XIRR is shareable', () async {
    final c = await _container(global: _paidOut);
    final display = c.read(shareableXirrProvider);
    expect(display, isNotNull);
    expect(display!.xirr, closeTo(0.094, 1e-6));
  });

  test('privacy mode hides it', () async {
    final c = await _container(global: _paidOut, privacy: true);
    expect(c.read(privacyModeProvider), isTrue);
    expect(c.read(shareableXirrProvider), isNull);
  });

  test('sample data is never shared as the user\'s return', () async {
    final c = await _container(global: _paidOut, sample: true);
    expect(c.read(shareableXirrProvider), isNull);
  });

  test('open investments awaiting a value: nothing to share', () async {
    final c = await _container(global: _awaiting, open: _awaiting);
    expect(c.read(shareableXirrProvider), isNull);
  });

  test('open stats still loading: nothing to share yet', () async {
    final c = await _container(global: _paidOut, openPending: true);
    expect(c.read(multiCurrencyGlobalStatsProvider).hasValue, isTrue);
    expect(c.read(multiCurrencyOpenStatsProvider).hasValue, isFalse);
    expect(c.read(shareableXirrProvider), isNull);
  });

  test('no data yet: nothing to share', () async {
    final c = await _container(global: InvestmentStats.empty());
    expect(c.read(shareableXirrProvider), isNull);
  });
}
