// A tip with an action has a button that opens that screen, from the Overview
// card and from the bell's list. Other tips have none.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/features/settings/presentation/providers/handover_sheet_provider.dart';
import 'package:inv_tracker/features/settings/presentation/screens/handover_sheet_screen.dart';
import 'package:inv_tracker/features/tips/domain/tip.dart';
import 'package:inv_tracker/features/tips/presentation/providers/daily_tip_provider.dart';
import 'package:inv_tracker/features/tips/presentation/widgets/daily_tip_card.dart';
import 'package:inv_tracker/features/tips/presentation/widgets/tips_bell_button.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../mocks/mock_analytics_service.dart';

const _label = 'Open handover sheet';

Future<FakeAnalyticsService> _pump(
  WidgetTester tester,
  Widget child, {
  String? action = Tip.handoverAction,
}) async {
  SharedPreferences.setMockInitialValues({});
  final sp = await SharedPreferences.getInstance();
  final analytics = FakeAnalyticsService();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        analyticsServiceProvider.overrideWithValue(analytics),
        handoverSheetStaleMonthsProvider.overrideWithValue(null),
        tipsPoolProvider.overrideWith(
          (ref) async => [
            Tip(id: 'h', title: 'Title H', body: 'Body H', action: action),
          ],
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return analytics;
}

/// The bell shows only once today's tip has been picked, which the card does.
const _cardAndBell = Column(children: [TipsBellButton(), DailyTipCard()]);

void main() {
  testWidgets('the card button opens the handover sheet and logs the tip id', (
    tester,
  ) async {
    final analytics = await _pump(tester, const DailyTipCard());
    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();
    expect(find.byType(HandoverSheetScreen), findsOneWidget);
    final event = analytics.loggedEvents.singleWhere(
      (e) => e.name == AnalyticsEvents.dailyTipAction,
    );
    expect(event.parameters, {'tip_id': 'h'});
  });

  testWidgets('the bell list button closes the list and opens the sheet', (
    tester,
  ) async {
    final analytics = await _pump(tester, _cardAndBell);
    await tester.tap(find.byType(IconButton).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_label).last);
    await tester.pumpAndSettle();
    expect(find.byType(HandoverSheetScreen), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(
      analytics.loggedEvents.map((e) => e.name),
      contains(AnalyticsEvents.dailyTipAction),
    );
  });

  for (final action in [null, 'something-newer']) {
    testWidgets('no button for action $action', (tester) async {
      await _pump(tester, _cardAndBell, action: action);
      expect(find.text(_label), findsNothing);
      await tester.tap(find.byType(IconButton).first);
      await tester.pumpAndSettle();
      expect(find.text(_label), findsNothing);
    });
  }
}
