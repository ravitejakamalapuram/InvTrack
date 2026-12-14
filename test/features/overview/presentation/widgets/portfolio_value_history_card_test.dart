// The "Portfolio value over time" card: gaps are explained, not drawn as
// zero; notes appear only when they apply; privacy mode hides every amount,
// including the screen reader label (money rule 8).
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/utils/accessibility_utils.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/overview/presentation/providers/portfolio_value_history_provider.dart';
import 'package:inv_tracker/features/overview/presentation/widgets/portfolio_value_history_card.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

import '../../../investment/valuation/valuation_fixtures.dart';

class _PrivacyOff extends PrivacyModeNotifier {
  @override
  bool build() => false;
}

class _PrivacyOn extends PrivacyModeNotifier {
  @override
  bool build() => true;
}

PortfolioValueChartPoint _p(
  DateTime date,
  double? value, {
  bool isToday = false,
  bool isEstimate = false,
}) => PortfolioValueChartPoint(
  date: date,
  isToday: isToday,
  value: value,
  isEstimate: isEstimate,
);

/// [months] month ends from Jan 2025 with values, then today.
List<PortfolioValueChartPoint> _points(int months, {double today = 500000}) => [
  for (var i = 0; i < months; i++)
    _p(DateTime(2025, i + 2, 0), 100000.0 + i * 1000),
  _p(DateTime(2026, 4, 20), today, isToday: true),
];

Future<void> _pump(
  WidgetTester tester,
  PortfolioValueSeries series, {
  bool privacy = false,
  bool archived = false,
  String baseCurrency = 'INR',
  Object? error,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        privacyModeProvider.overrideWith(
          privacy ? _PrivacyOn.new : _PrivacyOff.new,
        ),
        currencyCodeProvider.overrideWith((ref) => baseCurrency),
        portfolioValueHistoryProvider.overrideWith((ref) async {
          if (error != null) throw error;
          return series;
        }),
        archivedInvestmentsProvider.overrideWith(
          (ref) => Stream.value(archived ? [testInvestment('x')] : []),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: PortfolioValueHistoryCard(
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

String _spoken(double amount) =>
    AccessibilityUtils.formatCurrencyForScreenReader(
      amount,
      '₹',
      locale: 'en_IN',
    ).trim();

void main() {
  testWidgets('is hidden while nothing has been held', (tester) async {
    await _pump(tester, PortfolioValueSeries.empty);
    expect(find.text('Portfolio value over time'), findsNothing);
  });

  testWidgets('shows the chart with the notes that apply', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      PortfolioValueSeries(
        points: [
          _p(DateTime(2026, 1, 31), null),
          _p(DateTime(2026, 2, 28), null),
          _p(DateTime(2026, 3, 31), 400000, isEstimate: true),
          PortfolioValueChartPoint(
            date: DateTime(2026, 4, 20),
            isToday: true,
            value: 1240000,
            isEstimate: false,
            converted: true,
          ),
        ],
      ),
      archived: true,
    );
    expect(find.text('Portfolio value over time'), findsOneWidget);
    expect(
      find.text('Value at each month end. It includes money you added.'),
      findsOneWidget,
    );
    expect(
      find.text(
        '2 months have no value: an investment had no known value then. '
        'Add or update its values to fill the gaps.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Includes estimates for deposits and lending.'),
      findsOneWidget,
    );
    expect(find.text('Other currencies at today’s rates.'), findsOneWidget);
    expect(find.text('Archived investments are not included.'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Portfolio value over time. 4 points. Latest: ${_spoken(1240000)}.',
      ),
      findsOneWidget,
    );
    // Four months: no range chips.
    expect(find.byType(ChoiceChip), findsNothing);
    handle.dispose();
  });

  testWidgets('a missing rate gets its own note, not "add a value"', (
    tester,
  ) async {
    await _pump(
      tester,
      PortfolioValueSeries(
        points: [
          _p(DateTime(2026, 2, 28), 100000),
          PortfolioValueChartPoint(
            date: DateTime(2026, 3, 31),
            isToday: false,
            value: null,
            isEstimate: false,
            unconverted: true,
          ),
          _p(DateTime(2026, 4, 20), null, isToday: true),
        ],
      ),
    );
    expect(
      find.text(
        '1 month has no value: a currency could not be converted. '
        'It fills in once rates load.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        '1 month has no value: an investment had no known value then. '
        'Add or update its value to fill the gap.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('no axis amounts when every value is zero', (tester) async {
    await _pump(
      tester,
      PortfolioValueSeries(
        points: [
          _p(DateTime(2026, 3, 31), 0),
          _p(DateTime(2026, 4, 20), 0, isToday: true),
        ],
      ),
    );
    expect(find.textContaining('₹'), findsNothing);
  });

  testWidgets('leaves out the notes that do not apply', (tester) async {
    await _pump(tester, PortfolioValueSeries(points: _points(3)));
    expect(find.textContaining('no value'), findsNothing);
    expect(find.textContaining('estimates'), findsNothing);
    expect(find.textContaining('rates'), findsNothing);
    expect(find.textContaining('Archived'), findsNothing);
  });

  testWidgets('privacy mode hides every amount', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      PortfolioValueSeries(points: _points(3)),
      privacy: true,
    );
    expect(
      find.bySemanticsLabel(
        'Portfolio value over time. 4 points. Latest: Hidden amount.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('₹'), findsNothing);
    handle.dispose();
  });

  testWidgets('shows amounts on the axis outside privacy mode', (tester) async {
    await _pump(tester, PortfolioValueSeries(points: _points(3)));
    expect(find.textContaining('₹'), findsWidgets);
  });

  testWidgets('1Y shows the last 13 points; All shows every one', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, PortfolioValueSeries(points: _points(15)));
    final latest = _spoken(500000);
    expect(
      find.bySemanticsLabel(
        'Portfolio value over time. 13 points. Latest: $latest.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(
        'Portfolio value over time. 16 points. Latest: $latest.',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('the rates note follows the points on show', (tester) async {
    final points = _points(15);
    // Only the oldest month (outside 1Y) held another currency.
    points[0] = PortfolioValueChartPoint(
      date: points[0].date,
      isToday: false,
      value: points[0].value,
      isEstimate: false,
      converted: true,
    );
    await _pump(tester, PortfolioValueSeries(points: points));
    expect(find.text('Other currencies at today’s rates.'), findsNothing);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Other currencies at today’s rates.'), findsOneWidget);
  });

  testWidgets('a load failure shows an error with Retry', (tester) async {
    await _pump(
      tester,
      PortfolioValueSeries.empty,
      error: StateError('offline'),
    );
    expect(find.text('Portfolio value over time'), findsOneWidget);
    expect(find.text('Failed to load chart data'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a series in the previous base currency is not shown', (
    tester,
  ) async {
    await _pump(
      tester,
      PortfolioValueSeries(points: _points(3), currency: 'USD'),
    );
    expect(find.text('Portfolio value over time'), findsNothing);
  });

  testWidgets('a last-known rate is named as such, not as today’s', (
    tester,
  ) async {
    await _pump(
      tester,
      PortfolioValueSeries(
        points: [
          PortfolioValueChartPoint(
            date: DateTime(2026, 4, 20),
            isToday: true,
            value: 100000,
            isEstimate: false,
            converted: true,
            staleRate: true,
          ),
        ],
        currency: 'INR',
      ),
    );
    expect(
      find.text(
        'Other currencies at the last known rates: today’s could not be '
        'fetched.',
      ),
      findsOneWidget,
    );
    expect(find.text('Other currencies at today’s rates.'), findsNothing);
  });

  testWidgets('switching range while a point is touched does not throw', (
    tester,
  ) async {
    await _pump(tester, PortfolioValueSeries(points: _points(15)));
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    // Hold a touch on the last point of All, then switch to 1Y.
    final chart = find.byType(LineChart);
    final box = tester.getRect(chart);
    final gesture = await tester.startGesture(
      Offset(box.right - 2, box.center.dy),
    );
    await tester.pump();
    await tester.tap(find.text('1Y'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('range chips keep a 44dp touch target', (tester) async {
    await _pump(tester, PortfolioValueSeries(points: _points(15)));
    for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) {
      final size = tester.getSize(find.byWidget(chip));
      expect(size.height, greaterThanOrEqualTo(44));
    }
  });
}
