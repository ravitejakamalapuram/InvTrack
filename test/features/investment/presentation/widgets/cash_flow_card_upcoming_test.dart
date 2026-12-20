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

Future<void> _pump(
  WidgetTester tester,
  DateTime date, {
  bool awaiting = false,
  bool readOnly = false,
  VoidCallback? onReceived,
  VoidCallback? onNotReceived,
  VoidCallback? onDuplicate,
}) async {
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
              awaitingConfirmation: awaiting,
            ),
            isDark: false,
            currencyFormat: NumberFormat.currency(symbol: '₹'),
            onTap: () {},
            onEdit: () {},
            onConfirmDelete: () async => false,
            onDeleted: () {},
            isReadOnly: readOnly,
            onReceived: onReceived,
            onNotReceived: onNotReceived,
            onDuplicate: onDuplicate,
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

  testWidgets('an upcoming payment card is dimmed', (tester) async {
    await _pump(tester, DateTime.now().add(const Duration(days: 20)));

    expect(dimOf(tester), 0.6);
  });

  testWidgets('a settled payment is not dimmed', (tester) async {
    await _pump(tester, DateTime.now().subtract(const Duration(days: 1)));

    expect(dimOf(tester), 1);
  });

  testWidgets(
    'a due payment that awaits confirmation asks if it was received',
    (tester) async {
      var received = 0;
      var notReceived = 0;
      await _pump(
        tester,
        DateTime.now().subtract(const Duration(days: 1)),
        awaiting: true,
        onReceived: () => received++,
        onNotReceived: () => notReceived++,
      );

      expect(find.textContaining('Awaiting confirmation'), findsOneWidget);
      expect(find.text('Did you receive this payment?'), findsOneWidget);
      expect(dimOf(tester), 0.6);

      await tester.tap(find.text('Received'));
      await tester.tap(find.text('Not received'));
      expect(received, 1);
      expect(notReceived, 1);
    },
  );

  testWidgets('a payment awaiting its future day has no buttons', (
    tester,
  ) async {
    await _pump(
      tester,
      DateTime.now().add(const Duration(days: 3)),
      awaiting: true,
      onReceived: () {},
      onNotReceived: () {},
    );

    expect(find.textContaining('Upcoming'), findsOneWidget);
    expect(find.text('Received'), findsNothing);
    expect(find.text('Not received'), findsNothing);
  });

  testWidgets('a confirmed or read-only payment has no buttons', (
    tester,
  ) async {
    await _pump(
      tester,
      DateTime.now().subtract(const Duration(days: 1)),
      onReceived: () {},
      onNotReceived: () {},
    );
    expect(find.text('Received'), findsNothing);

    await _pump(
      tester,
      DateTime.now().subtract(const Duration(days: 1)),
      awaiting: true,
      readOnly: true,
      onReceived: () {},
      onNotReceived: () {},
    );
    expect(find.text('Received'), findsNothing);
  });

  testWidgets('long-press opens Edit, Duplicate and Delete', (tester) async {
    await _pump(tester, DateTime(2026, 1, 1), onDuplicate: () {});

    await tester.longPress(find.byType(InkWell).first);
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Duplicate'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('choosing Duplicate from the sheet calls onDuplicate', (
    tester,
  ) async {
    var duplicated = 0;
    await _pump(tester, DateTime(2026, 1, 1), onDuplicate: () => duplicated++);

    await tester.longPress(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duplicate'));
    await tester.pumpAndSettle();

    expect(duplicated, 1);
  });

  testWidgets('without onDuplicate the sheet has no Duplicate row', (
    tester,
  ) async {
    await _pump(tester, DateTime(2026, 1, 1));

    await tester.longPress(find.byType(InkWell).first);
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Duplicate'), findsNothing);
  });
}
