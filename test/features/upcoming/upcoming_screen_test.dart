import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inv_tracker/core/calculations/upcoming_events.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/upcoming/presentation/providers/upcoming_provider.dart';
import 'package:inv_tracker/features/upcoming/presentation/screens/upcoming_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

import '../../helpers/inter_font.dart';

InvestmentEntity _inv(String id, String name) => InvestmentEntity(
  id: id,
  name: name,
  type: InvestmentType.fixedDeposit,
  status: InvestmentStatus.open,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  currency: 'INR',
);

class _Privacy extends PrivacyModeNotifier {
  final bool on;
  _Privacy(this.on);
  @override
  bool build() => on;
}

UpcomingCalendar _calendar() => UpcomingCalendar(
  events: UpcomingEvents(
    upcoming: [
      UpcomingEvent(
        id: 'f1',
        kind: UpcomingEventKind.payout,
        investmentId: 'a',
        date: DateTime(2027, 1, 5),
        amount: 1250.5,
        currency: 'INR',
      ),
      UpcomingEvent(
        id: 'a',
        kind: UpcomingEventKind.maturity,
        investmentId: 'a',
        date: DateTime(2027, 3, 1),
      ),
    ],
    matured: [
      UpcomingEvent(
        id: 'b',
        kind: UpcomingEventKind.maturity,
        investmentId: 'b',
        date: DateTime(2026, 12, 1),
      ),
    ],
  ),
  investments: {'a': _inv('a', 'HDFC FD'), 'b': _inv('b', 'Old Bond')},
);

Future<void> _pump(
  WidgetTester tester,
  UpcomingCalendar calendar, {
  bool privacy = false,
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const UpcomingScreen()),
      GoRoute(
        path: '/investments/:id',
        builder: (_, s) =>
            Scaffold(body: Text('detail ${s.pathParameters['id']}')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        privacyModeProvider.overrideWith(() => _Privacy(privacy)),
        upcomingCalendarProvider.overrideWithValue(AsyncData(calendar)),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(loadInterFont);

  testWidgets('groups by month, lists matured apart, opens the investment', (
    tester,
  ) async {
    await _pump(tester, _calendar());

    expect(find.text('Matured, still open'), findsOneWidget);
    expect(find.text('Matured Dec 1, 2026'), findsOneWidget);
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.text('March 2027'), findsOneWidget);
    expect(find.text('Payment due · Jan 5, 2027'), findsOneWidget);
    expect(find.text('Matures · Mar 1, 2027'), findsOneWidget);
    expect(find.textContaining('1,25'), findsOneWidget);
    // Control: with privacy off the spoken label carries the amount.
    final handle = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('1,?25')), findsOneWidget);
    handle.dispose();

    await tester.tap(find.text('Old Bond'));
    await tester.pumpAndSettle();
    expect(find.text('detail b'), findsOneWidget);
  });

  testWidgets('privacy mode hides the payout amount', (tester) async {
    await _pump(tester, _calendar(), privacy: true);
    expect(find.textContaining('1,25'), findsNothing);
    expect(find.textContaining('1250'), findsNothing);
    // The spoken label hides the amount too.
    final handle = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('Hidden amount')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('1,?25')), findsNothing);
    handle.dispose();
  });

  testWidgets('an unsupported currency code is shown as itself, not as INR', (
    tester,
  ) async {
    final calendar = UpcomingCalendar(
      events: UpcomingEvents(
        upcoming: [
          UpcomingEvent(
            id: 'f',
            kind: UpcomingEventKind.payout,
            investmentId: 'a',
            date: DateTime(2027, 1, 5),
            amount: 500,
            currency: 'ZZZ',
          ),
        ],
        matured: const [],
      ),
      investments: {'a': _inv('a', 'Odd FD')},
    );
    await _pump(tester, calendar);
    expect(find.textContaining('₹'), findsNothing);
    expect(find.textContaining('ZZZ'), findsOneWidget);
  });

  testWidgets('a failed load shows the error with a retry', (tester) async {
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const UpcomingScreen())],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          privacyModeProvider.overrideWith(() => _Privacy(false)),
          upcomingCalendarProvider.overrideWithValue(
            AsyncError(StateError('x'), StackTrace.empty),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    expect(find.text("Couldn't load your upcoming dates."), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('empty calendar shows the empty state', (tester) async {
    await _pump(
      tester,
      const UpcomingCalendar(
        events: UpcomingEvents(upcoming: [], matured: []),
        investments: {},
      ),
    );
    expect(find.text('Nothing coming up'), findsOneWidget);
  });
}
