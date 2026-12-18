import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inv_tracker/core/calculations/upcoming_events.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/upcoming/presentation/providers/upcoming_provider.dart';
import 'package:inv_tracker/features/upcoming/presentation/widgets/upcoming_card.dart';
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

UpcomingEvent _event(String id, UpcomingEventKind kind, DateTime date) =>
    UpcomingEvent(
      id: id,
      kind: kind,
      investmentId: 'a',
      date: date,
      amount: kind == UpcomingEventKind.payout ? 500 : null,
      currency: kind == UpcomingEventKind.payout ? 'INR' : null,
    );

Future<void> _pump(
  WidgetTester tester,
  AsyncValue<UpcomingCalendar> value,
) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: UpcomingCard()),
      ),
      GoRoute(
        path: '/upcoming',
        builder: (_, _) => const Scaffold(body: Text('calendar screen')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [upcomingCalendarProvider.overrideWithValue(value)],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pump();
}

UpcomingCalendar _calendar(
  List<UpcomingEvent> upcoming,
  List<UpcomingEvent> matured,
) => UpcomingCalendar(
  events: UpcomingEvents(upcoming: upcoming, matured: matured),
  investments: {'a': _inv('a', 'HDFC FD')},
);

void main() {
  setUpAll(loadInterFont);

  testWidgets('names the next maturity and opens the calendar on tap', (
    tester,
  ) async {
    await _pump(
      tester,
      AsyncData(
        _calendar([
          _event('a', UpcomingEventKind.maturity, DateTime(2027, 3, 1)),
        ], []),
      ),
    );
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Next: HDFC FD matures Mar 1, 2027'), findsOneWidget);

    await tester.tap(find.text('Upcoming'));
    await tester.pumpAndSettle();
    expect(find.text('calendar screen'), findsOneWidget);
  });

  testWidgets('names the next payment without showing an amount', (
    tester,
  ) async {
    await _pump(
      tester,
      AsyncData(
        _calendar([
          _event('f', UpcomingEventKind.payout, DateTime(2027, 1, 5)),
        ], []),
      ),
    );
    expect(
      find.text('Next: payment from HDFC FD due Jan 5, 2027'),
      findsOneWidget,
    );
    expect(find.textContaining('500'), findsNothing);
  });

  testWidgets('with only matured investments it shows a count', (tester) async {
    await _pump(
      tester,
      AsyncData(
        _calendar([], [
          _event('a', UpcomingEventKind.maturity, DateTime(2026, 12, 1)),
          _event('b', UpcomingEventKind.maturity, DateTime(2026, 11, 1)),
        ]),
      ),
    );
    expect(
      find.text('2 investments are past their maturity date'),
      findsOneWidget,
    );
  });

  testWidgets('hidden when empty, loading or failed', (tester) async {
    for (final value in <AsyncValue<UpcomingCalendar>>[
      AsyncData(_calendar([], [])),
      const AsyncLoading(),
      AsyncError(StateError('x'), StackTrace.empty),
    ]) {
      await _pump(tester, value);
      expect(find.text('Upcoming'), findsNothing);
    }
  });
}
