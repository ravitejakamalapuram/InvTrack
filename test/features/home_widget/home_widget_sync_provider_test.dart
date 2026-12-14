import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/home_widget/data/home_widget_sink.dart';
import 'package:inv_tracker/features/home_widget/presentation/providers/home_widget_sync_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';

class _Sink implements HomeWidgetSink {
  final sent = <Map<String, String>>[];
  @override
  Future<void> update(Map<String, String> values) async => sent.add(values);
}

class _Privacy extends PrivacyModeNotifier {
  _Privacy(this._initial);
  final bool _initial;
  @override
  bool build() => _initial;
}

void main() {
  ProviderContainer make(
    _Sink sink, {
    required bool signedIn,
    bool privacy = false,
  }) {
    final c = ProviderContainer(
      overrides: [
        homeWidgetSinkProvider.overrideWithValue(sink),
        currencyCodeProvider.overrideWithValue('INR'),
        currencyLocaleProvider.overrideWithValue('en_IN'),
        isAuthenticatedProvider.overrideWithValue(signedIn),
        privacyModeProvider.overrideWith(() => _Privacy(privacy)),
        allInvestmentsProvider.overrideWith(
          (ref) => Stream.value(<InvestmentEntity>[]),
        ),
        allCashFlowsStreamProvider.overrideWith(
          (ref) => Stream.value(<CashFlowEntity>[]),
        ),
        allValuationSnapshotsProvider.overrideWith(
          (ref) => Stream.value(<InvestmentValuationSnapshot>[]),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('signed out wipes the widget without waiting for the portfolio', () {
    final sink = _Sink();
    make(sink, signedIn: false).read(homeWidgetSyncProvider);
    expect(sink.sent, [
      {'state': 'signedOut'},
    ]);
  });

  test('privacy mode sends no data', () {
    final sink = _Sink();
    make(sink, signedIn: true, privacy: true).read(homeWidgetSyncProvider);
    expect(sink.sent, [
      {'state': 'hidden'},
    ]);
  });

  test(
    'a portfolio read error clears the figures instead of keeping them',
    () async {
      final sink = _Sink();
      final c = ProviderContainer(
        overrides: [
          homeWidgetSinkProvider.overrideWithValue(sink),
          currencyCodeProvider.overrideWithValue('INR'),
          currencyLocaleProvider.overrideWithValue('en_IN'),
          isAuthenticatedProvider.overrideWithValue(true),
          privacyModeProvider.overrideWith(() => _Privacy(false)),
          allInvestmentsProvider.overrideWith(
            (ref) => Stream<List<InvestmentEntity>>.error('boom'),
          ),
          allCashFlowsStreamProvider.overrideWith(
            (ref) => Stream.value(<CashFlowEntity>[]),
          ),
          allValuationSnapshotsProvider.overrideWith(
            (ref) => Stream.value(<InvestmentValuationSnapshot>[]),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.listen(homeWidgetSyncProvider, (_, _) {});
      await pumpEventQueue();
      expect(sink.sent.last, {'state': 'unavailable'});
    },
  );

  test('signed in sends the portfolio once it has loaded', () async {
    final sink = _Sink();
    final c = make(sink, signedIn: true);
    c.listen(homeWidgetSyncProvider, (_, _) {});
    expect(sink.sent, isEmpty, reason: 'nothing is sent while loading');
    await pumpEventQueue();
    expect(sink.sent.last['state'], 'ready');
  });
}
