/// Screen-reader text for the Monthly Cash Flow Trend bars (review UX-19).
///
/// The bars are plain containers, so TalkBack used to read only a hard-coded
/// English month abbreviation per column. Each month must read as one label
/// with its cash out and cash in, and say "Hidden amount" in privacy mode.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/providers.dart';
import 'package:inv_tracker/features/overview/presentation/widgets/overview_analytics.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

class _Privacy extends PrivacyModeNotifier {
  _Privacy(this.on);
  final bool on;
  @override
  bool build() => on;
}

Future<void> _pump(WidgetTester tester, {required bool privacy}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final List<Override> overrides = [
    privacyModeProvider.overrideWith(() => _Privacy(privacy)),
    monthlyCashFlowTrendProvider.overrideWithValue(
      AsyncValue.data([
        MonthlyCashFlowData(
          month: DateTime(2026, 9, 1),
          inflows: 8000,
          outflows: 5000,
        ),
      ]),
    ),
  ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: MonthlyCashFlowTrend(
              currencyFormat: NumberFormat.currency(
                locale: 'en_IN',
                symbol: '₹',
                decimalDigits: 0,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('each month reads its cash out and cash in', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, privacy: false);
    expect(
      find.bySemanticsLabel(
        'September: cash out 5,000 rupees, cash in 8,000 rupees',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('privacy mode says Hidden amount and leaks no figure', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, privacy: true);
    expect(
      find.bySemanticsLabel(
        'September: cash out Hidden amount, cash in Hidden amount',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('5,000|8,000')), findsNothing);
    handle.dispose();
  });
}
