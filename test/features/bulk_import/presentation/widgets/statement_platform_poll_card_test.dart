import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/features/bulk_import/data/statement_platform.dart';
import 'package:inv_tracker/features/bulk_import/presentation/widgets/statement_platform_poll_card.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

import '../../../../mocks/mock_analytics_service.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

/// A48 (#809): before building one statement importer, the import screen
/// asks which platform people would import from and counts the answers.
late SharedPreferences _prefs;

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });
  setUp(() => _prefs.clear());

  late FakeAnalyticsService analytics;

  setUp(() => analytics = FakeAnalyticsService());

  Future<void> pumpCard(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          analyticsServiceProvider.overrideWithValue(analytics),
          sharedPreferencesProvider.overrideWithValue(_prefs),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(child: StatementPlatformPollCard()),
          ),
        ),
      ),
    );
  }

  group('StatementPlatform ids', () {
    test('are fixed, unique, snake_case analytics values', () {
      final ids = StatementPlatform.values.map((p) => p.analyticsId).toList();
      expect(ids, [
        'lendenclub',
        'faircent',
        'indiap2p',
        'grip_invest',
        'wint_wealth',
        'jiraaf',
        'altifi',
        'golden_pi',
        'indiabonds',
        'stable_money',
        'bank_fd',
        'income_tax_ais',
        'other',
      ]);
      expect(ids.toSet(), hasLength(ids.length));
      for (final id in ids) {
        // Firebase parameter values are cut at 100 characters.
        expect(id, matches(RegExp(r'^[a-z0-9_]{1,40}$')));
      }
    });
  });

  testWidgets('shows the question and a button, and logs nothing on show', (
    tester,
  ) async {
    await pumpCard(tester);

    expect(find.text(_l10n.importPlatformPollTitle), findsOneWidget);
    expect(find.text(_l10n.importPlatformPollBody), findsOneWidget);
    expect(find.text(_l10n.importPlatformPollButton), findsOneWidget);
    expect(
      tester.getSemantics(find.text(_l10n.importPlatformPollTitle)),
      matchesSemantics(label: _l10n.importPlatformPollTitle, isHeader: true),
    );
    expect(analytics.loggedEvents, isEmpty);
  });

  testWidgets('choosing a platform logs its id and thanks the user', (
    tester,
  ) async {
    await pumpCard(tester);

    await tester.tap(find.text(_l10n.importPlatformPollButton));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.importPlatformPollSheetTitle), findsOneWidget);
    expect(find.text('LenDenClub'), findsOneWidget);

    await tester.tap(find.text('LenDenClub'));
    await tester.pumpAndSettle();

    expect(analytics.loggedEvents, hasLength(1));
    expect(analytics.loggedEvents.single.name, 'import_platform_requested');
    expect(analytics.loggedEvents.single.parameters, {
      'platform': 'lendenclub',
    });
    expect(find.text(_l10n.importPlatformPollSheetTitle), findsNothing);
    expect(find.text(_l10n.importPlatformPollThanks), findsOneWidget);
    expect(find.text(_l10n.importPlatformPollButton), findsNothing);
  });

  testWidgets('an answered question is not asked again on the next visit', (
    tester,
  ) async {
    await pumpCard(tester);
    await tester.tap(find.text(_l10n.importPlatformPollButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LenDenClub'));
    await tester.pumpAndSettle();

    // A new screen visit builds the card again.
    await tester.pumpWidget(const SizedBox());
    await pumpCard(tester);

    expect(find.text(_l10n.importPlatformPollButton), findsNothing);
    expect(find.text(_l10n.importPlatformPollThanks), findsOneWidget);
    expect(analytics.loggedEvents, hasLength(1));
  });

  testWidgets('"Something else" sends only the fixed id other', (tester) async {
    await pumpCard(tester);

    await tester.tap(find.text(_l10n.importPlatformPollButton));
    await tester.pumpAndSettle();
    final other = find.text(_l10n.importPlatformOther);
    await tester.scrollUntilVisible(
      other,
      200,
      scrollable: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(other);
    await tester.pumpAndSettle();

    expect(analytics.loggedEvents.single.parameters, {'platform': 'other'});
  });

  testWidgets('a generic option sends its own id and the thanks is announced', (
    tester,
  ) async {
    await pumpCard(tester);

    await tester.tap(find.text(_l10n.importPlatformPollButton));
    await tester.pumpAndSettle();
    final fd = find.text(_l10n.importPlatformBankFd);
    await tester.scrollUntilVisible(
      fd,
      200,
      scrollable: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(fd);
    await tester.pumpAndSettle();

    expect(analytics.loggedEvents.single.parameters, {'platform': 'bank_fd'});
    expect(
      tester.getSemantics(find.text(_l10n.importPlatformPollThanks)),
      matchesSemantics(
        label: _l10n.importPlatformPollThanks,
        isLiveRegion: true,
      ),
    );
  });

  testWidgets('closing the sheet without a choice logs nothing', (
    tester,
  ) async {
    await pumpCard(tester);

    await tester.tap(find.text(_l10n.importPlatformPollButton));
    await tester.pumpAndSettle();
    // Tap the barrier above the sheet.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text(_l10n.importPlatformPollSheetTitle), findsNothing);
    expect(analytics.loggedEvents, isEmpty);
    expect(find.text(_l10n.importPlatformPollButton), findsOneWidget);
  });
}
