import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/calculations/xirr_solver.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_stats.dart';
import 'package:inv_tracker/features/overview/presentation/widgets/hero_card.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

import '../../../../mocks/mock_analytics_service.dart';

class _PrivacyOff extends PrivacyModeNotifier {
  @override
  bool build() => false;
}

class _PrivacyOn extends PrivacyModeNotifier {
  @override
  bool build() => true;
}

final _inr = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

Future<void> _pumpHero(
  WidgetTester tester, {
  required InvestmentStats global,
  required InvestmentStats open,
  required InvestmentStats closed,
  required bool realizedOnly,
  bool privacy = false,
  double textScale = 1.0,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        privacyModeProvider.overrideWith(
          privacy ? _PrivacyOn.new : _PrivacyOff.new,
        ),
        currencyCodeProvider.overrideWith((ref) => 'INR'),
        // The hero reports xirr_viewed when it shows a real XIRR.
        analyticsServiceProvider.overrideWithValue(FakeAnalyticsService()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: HeroCardContent(
            globalStats: global,
            openStats: open,
            closedStats: closed,
            currencyFormat: _inr,
            showRealizedOnly: realizedOnly,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final closed = InvestmentStats(
    totalInvested: 100000,
    totalReturned: 130000,
    netCashFlow: 30000,
    absoluteReturn: 30,
    moic: 1.3,
    xirr: 0.2,
    xirrMethod: XirrMethod.exact,
    cashFlowCount: 2,
    firstCashFlowDate: DateTime(2024, 1, 1),
    lastCashFlowDate: DateTime(2025, 1, 1),
  );

  testWidgets('the XIRR stat has an info icon with the XIRR explainer', (
    tester,
  ) async {
    await _pumpHero(
      tester,
      global: closed,
      open: InvestmentStats.empty(),
      closed: closed,
      realizedOnly: false,
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(HeroCardContent)),
    );

    expect(find.text(l10n.xirrLabel), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is Tooltip && w.message == l10n.xirrTooltip,
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'the realized view titles the headline Net Position and explains it',
    (tester) async {
      await _pumpHero(
        tester,
        global: closed,
        open: InvestmentStats.empty(),
        closed: closed,
        realizedOnly: true,
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(HeroCardContent)),
      );

      expect(find.text('Realized Net Position'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == l10n.netPositionTooltip,
        ),
        findsOneWidget,
      );
      final semantics = tester.getSemantics(find.byType(HeroCardContent));
      expect(semantics.label, contains('Realized Net Position'));
    },
  );
}
