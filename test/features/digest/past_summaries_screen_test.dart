import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/digest/domain/monthly_digest.dart';
import 'package:inv_tracker/features/digest/presentation/providers/past_summaries_provider.dart';
import 'package:inv_tracker/features/digest/presentation/screens/past_summaries_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

import '../../helpers/inter_font.dart';

Future<GoRouter> _pump(WidgetTester tester, List<PastSummary> rows) async {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const PastSummariesScreen()),
      GoRoute(
        path: '/recap/:month',
        builder: (_, state) =>
            Scaffold(body: Text('recap ${state.pathParameters['month']}')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currencyCodeProvider.overrideWith((ref) => 'INR'),
        privacyModeProvider.overrideWith(_Privacy.new),
        pastSummariesProvider.overrideWithValue(AsyncData(rows)),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pump();
  return router;
}

class _Privacy extends PrivacyModeNotifier {
  @override
  bool build() => false;
}

void main() {
  setUpAll(loadInterFont);

  testWidgets('lists months newest first and opens the tapped month', (
    tester,
  ) async {
    await _pump(tester, [
      PastSummary(month: DigestMonth.parse('2026-10'), count: 3, total: 18400),
      PastSummary(month: DigestMonth.parse('2026-07'), count: 1, total: 5000),
    ]);

    expect(find.text('Past Summaries'), findsOneWidget);
    expect(find.text('October 2026'), findsOneWidget);
    expect(find.text('3 payouts'), findsOneWidget);
    expect(find.text('1 payout'), findsOneWidget);

    await tester.tap(find.text('July 2026'));
    await tester.pumpAndSettle();
    expect(find.text('recap 2026-07'), findsOneWidget);
  });

  testWidgets('says so when no month has payouts yet', (tester) async {
    await _pump(tester, const []);
    expect(find.text('No past summaries yet'), findsOneWidget);
  });
}
