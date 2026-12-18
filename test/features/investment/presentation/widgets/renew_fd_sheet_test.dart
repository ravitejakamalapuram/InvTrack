import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/renew_fd_sheet.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

void main() {
  RenewalInput? result;
  var closed = false;

  Future<void> open(
    WidgetTester tester, {
    double? guess = 107186,
    bool hide = false,
    String locale = 'en_IN',
  }) async {
    result = null;
    closed = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showRenewFdSheet(
                  context,
                  maturityDate: DateTime(2026, 12, 13),
                  currencySymbol: '₹',
                  locale: locale,
                  paidOutGuess: guess,
                  currentRate: 7,
                  currentTenureMonths: 12,
                  hideGuess: hide,
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  String text(WidgetTester tester, String label) {
    final field = find.widgetWithText(TextField, label);
    return tester.widget<TextField>(field).controller!.text;
  }

  testWidgets('prefills the estimate, rate and tenure and shows the new '
      'maturity', (tester) async {
    await open(tester);
    expect(find.text('Renew this FD'), findsOneWidget);
    expect(find.textContaining('Dec 13, 2026'), findsWidgets);
    expect(text(tester, 'Paid out at maturity'), '107186');
    expect(text(tester, 'Amount renewed'), '107186');
    expect(text(tester, 'New rate (% p.a.)'), '7');
    expect(text(tester, 'New tenure (months)'), '12');
    expect(find.textContaining('New maturity:'), findsOneWidget);
    expect(find.textContaining('Dec 13, 2027'), findsOneWidget);
  });

  testWidgets('privacy mode leaves both amounts empty', (tester) async {
    await open(tester, hide: true);
    expect(text(tester, 'Paid out at maturity'), '');
    expect(text(tester, 'Amount renewed'), '');
    expect(find.textContaining('107186'), findsNothing);
  });

  testWidgets('Renew returns what was typed', (tester) async {
    await open(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Amount renewed'),
      '100000',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'New rate (% p.a.)'),
      '6.5',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Renew'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, (
      maturityAmount: 107186.0,
      renewedAmount: 100000.0,
      ratePercent: 6.5,
      tenureMonths: 12,
    ));
  });

  testWidgets('an empty amount shows the error and keeps the sheet open', (
    tester,
  ) async {
    await open(tester, guess: null);
    await tester.tap(find.widgetWithText(FilledButton, 'Renew'));
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(find.textContaining('Enter both amounts'), findsOneWidget);
  });

  testWidgets('Cancel returns nothing', (tester) async {
    await open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
  });

  testWidgets('a comma keyboard: 7,1 is 7.1 and 1500,50 is 1500.50, not 71 '
      'or 150050', (tester) async {
    await open(tester, guess: null, locale: 'de_DE');
    await tester.enterText(
      find.widgetWithText(TextField, 'Paid out at maturity'),
      '1500,50',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Amount renewed'),
      '1500,50',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'New rate (% p.a.)'),
      '7,1',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Renew'));
    await tester.pumpAndSettle();
    expect(result, (
      maturityAmount: 1500.5,
      renewedAmount: 1500.5,
      ratePercent: 7.1,
      tenureMonths: 12,
    ));
  });

  testWidgets('an ambiguous 75,000 in de_DE is refused, not saved as 75', (
    tester,
  ) async {
    await open(tester, guess: null, locale: 'de_DE');
    for (final label in ['Paid out at maturity', 'Amount renewed']) {
      await tester.enterText(find.widgetWithText(TextField, label), '75,000');
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Renew'));
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(find.textContaining('Enter both amounts'), findsOneWidget);
  });
}
