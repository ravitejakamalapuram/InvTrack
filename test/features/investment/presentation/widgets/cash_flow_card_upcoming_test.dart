import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/cash_flow_card_widget.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:inv_tracker/features/settings/presentation/providers/settings_provider.dart';

Future<void> _pump(WidgetTester tester, DateTime date) async {
  SharedPreferences.setMockInitialValues({'privacy_mode_enabled': false});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currencyCodeProvider.overrideWith((ref) => 'INR'),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CashFlowCardWidget(
            cashFlow: CashFlowEntity(
              id: 'x',
              investmentId: 'inv',
              type: CashFlowType.income,
              amount: 500,
              currency: 'INR',
              date: date,
              createdAt: DateTime(2026, 1, 1),
            ),
            isDark: false,
            currencyFormat: NumberFormat.currency(symbol: '₹'),
            onTap: () {},
            onEdit: () {},
            onConfirmDelete: () async => false,
            onDeleted: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a payment dated after today is labelled Upcoming', (
    tester,
  ) async {
    await _pump(tester, DateTime.now().add(const Duration(days: 20)));

    expect(find.textContaining('Upcoming'), findsOneWidget);
  });

  testWidgets('a payment dated today or earlier has no label', (tester) async {
    await _pump(tester, DateTime.now().subtract(const Duration(days: 1)));

    expect(find.textContaining('Upcoming'), findsNothing);
  });

  double dimOf(WidgetTester tester) => tester
      .widgetList<Opacity>(
        find.descendant(
          of: find.byType(CashFlowCardWidget),
          matching: find.byType(Opacity),
        ),
      )
      .fold<double>(1, (m, o) => o.opacity < m ? o.opacity : m);

  testWidgets('the icon of an upcoming payment is dimmed', (tester) async {
    await _pump(tester, DateTime.now().add(const Duration(days: 20)));

    expect(dimOf(tester), 0.4);
  });

  testWidgets('a settled payment is not dimmed', (tester) async {
    await _pump(tester, DateTime.now().subtract(const Duration(days: 1)));

    expect(dimOf(tester), 1);
  });
}
