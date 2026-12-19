// Rate and Share InvTrack: the sheet, the launchers and the privacy rules.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_stats.dart';
import 'package:inv_tracker/features/investment/presentation/utils/return_display.dart';
import 'package:inv_tracker/features/settings/presentation/providers/app_share_provider.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/app_share_card.dart';
import 'package:inv_tracker/features/settings/presentation/screens/settings_screen.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/share_invtrack_sheet.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../mocks/mock_analytics_service.dart';

// Demo figures only.
final _display = ReturnDisplay.resolve(
  stats: InvestmentStats(
    totalInvested: 123456,
    totalReturned: 145000,
    netCashFlow: 21544,
    absoluteReturn: 17.45,
    moic: 1.1745,
    xirr: 0.094,
    cashFlowCount: 2,
    firstCashFlowDate: DateTime(2024, 10, 1),
    lastCashFlowDate: DateTime(2026, 10, 1),
  ),
  openStats: null,
);

class _XirrSource extends Notifier<ReturnDisplay?> {
  @override
  ReturnDisplay? build() => null;
  void set(ReturnDisplay? v) => state = v;
}

final _xirrSourceProvider = NotifierProvider<_XirrSource, ReturnDisplay?>(
  _XirrSource.new,
);

class _Harness {
  late ProviderContainer container;
  bool shareSheetThrows = false;
  final launched = <Uri>[];
  final systemShared = <String>[];
  final systemSharedPng = <Uint8List?>[];
  final whatsAppImages = <({Uint8List png, String text})>[];
  final analytics = FakeAnalyticsService();
}

Future<_Harness> _pump(
  WidgetTester tester, {
  ReturnDisplay? xirr,
  bool privacy = false,
  bool whatsappInstalled = true,
  bool playInstalled = true,
  bool launcherThrows = false,
  // The card picture; null mimics a card that could not be drawn.
  Uint8List? cardPng,
  bool whatsAppImageWorks = true,
}) async {
  SharedPreferences.setMockInitialValues({
    if (privacy) 'privacy_mode_enabled': true,
  });
  final sp = await SharedPreferences.getInstance();
  final h = _Harness();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      analyticsServiceProvider.overrideWithValue(h.analytics),
      // The real provider returns null in privacy mode; mirror that here.
      shareableXirrProvider.overrideWith(
        (ref) => privacy ? null : ref.watch(_xirrSourceProvider),
      ),
      // The real wrapper around a platform launcher that may throw.
      appShareLauncherProvider.overrideWithValue(
        launchSafely((uri) async {
          h.launched.add(uri);
          if (launcherThrows && uri.scheme != 'https') {
            throw Exception('no activity found to handle $uri');
          }
          if (uri.scheme == 'whatsapp') return whatsappInstalled;
          if (uri.scheme == 'market') return playInstalled;
          return true;
        }),
      ),
      shareCardRendererProvider.overrideWithValue((_) async => cardPng),
      whatsAppImageShareProvider.overrideWithValue((png, text) async {
        if (!whatsAppImageWorks) return false;
        h.whatsAppImages.add((png: png, text: text));
        return true;
      }),
      systemShareProvider.overrideWithValue((text, {png}) async {
        if (h.shareSheetThrows) throw Exception('no share sheet');
        h.systemShared.add(text);
        h.systemSharedPng.add(png);
      }),
    ],
  );
  addTearDown(container.dispose);
  h.container = container;
  container.read(_xirrSourceProvider.notifier).set(xirr);
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => Column(
              children: [
                TextButton(
                  onPressed: () => showShareInvTrackSheet(context),
                  child: const Text('open sheet'),
                ),
                TextButton(
                  onPressed: () => rateInvTrack(context, ref),
                  child: const Text('rate'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return h;
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.text('open sheet'));
  await tester.pumpAndSettle();
}

Map<String, String> _referrer(String text) => Uri.splitQueryString(
  Uri.parse(text.split('\n').last).queryParameters['referrer']!,
);

void main() {
  testWidgets('the XIRR switch is off by default and WhatsApp shares no '
      'figure', (tester) async {
    final h = await _pump(tester, xirr: _display);
    await _openSheet(tester);

    final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(tile.value, isFalse);
    expect(find.text('A percentage only, never amounts'), findsOneWidget);

    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();

    expect(h.launched.single.scheme, 'whatsapp');
    final text = h.launched.single.queryParameters['text']!;
    expect(text, isNot(contains('XIRR')));
    expect(_referrer(text)['utm_medium'], 'whatsapp');
    expect(h.analytics.loggedEvents.single.name, 'share_app_tapped');
    expect(h.analytics.loggedEvents.single.parameters, {
      'channel': 'whatsapp',
      'include_xirr': 0,
    });
    expect(find.byType(ShareInvTrackSheet), findsNothing);
  });

  testWidgets('ticking the switch adds the percentage line only', (
    tester,
  ) async {
    final h = await _pump(tester, xirr: _display);
    await _openSheet(tester);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();

    final text = h.launched.single.queryParameters['text']!;
    expect(text, contains('My XIRR: +9.4%'));
    for (final amount in ['123456', '123,456', '145000', '145,000']) {
      expect(text, isNot(contains(amount)));
    }
    expect(h.analytics.loggedEvents.single.parameters!['include_xirr'], 1);
  });

  testWidgets('privacy mode: no switch, a hint, and no figure is shared', (
    tester,
  ) async {
    final h = await _pump(tester, xirr: _display, privacy: true);
    await _openSheet(tester);

    expect(find.byType(SwitchListTile), findsNothing);
    expect(
      find.text('Turn off privacy mode to share your XIRR.'),
      findsOneWidget,
    );

    await tester.tap(find.text('More apps'));
    await tester.pumpAndSettle();
    expect(h.systemShared.single, isNot(contains('XIRR')));
    expect(_referrer(h.systemShared.single)['utm_medium'], 'share_sheet');
  });

  testWidgets('no shareable XIRR (not ready): no switch and no privacy hint', (
    tester,
  ) async {
    await _pump(tester, xirr: null);
    await _openSheet(tester);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(
      find.text('Turn off privacy mode to share your XIRR.'),
      findsNothing,
    );
  });

  testWidgets('WhatsApp missing falls back to the system share sheet', (
    tester,
  ) async {
    final h = await _pump(tester, xirr: null, whatsappInstalled: false);
    await _openSheet(tester);
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();

    expect(h.systemShared, hasLength(1));
    expect(_referrer(h.systemShared.single)['utm_medium'], 'share_sheet');
    expect(find.byType(ShareInvTrackSheet), findsNothing);
    // The event names what was really used, matching the link's medium.
    expect(
      h.analytics.loggedEvents.single.parameters!['channel'],
      'share_sheet',
    );
  });

  testWidgets('the preview is the picture, with the XIRR only once ticked', (
    tester,
  ) async {
    await _pump(tester, xirr: _display);
    await _openSheet(tester);
    expect(find.byType(AppShareCard), findsOneWidget);
    expect(find.text('+9.4%'), findsNothing);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();
    expect(find.text('+9.4%'), findsOneWidget);
  });

  testWidgets('WhatsApp sends the picture with the tagged text as caption', (
    tester,
  ) async {
    final png = Uint8List.fromList([1, 2, 3]);
    final h = await _pump(tester, xirr: null, cardPng: png);
    await _openSheet(tester);
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();

    expect(h.whatsAppImages.single.png, png);
    expect(_referrer(h.whatsAppImages.single.text)['utm_medium'], 'whatsapp');
    expect(h.launched, isEmpty);
    expect(h.systemShared, isEmpty);
    expect(h.analytics.loggedEvents.single.parameters!['channel'], 'whatsapp');
  });

  testWidgets('WhatsApp image failing falls back to the text link', (
    tester,
  ) async {
    final h = await _pump(
      tester,
      xirr: null,
      cardPng: Uint8List.fromList([1]),
      whatsAppImageWorks: false,
    );
    await _openSheet(tester);
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();

    expect(h.launched.single.scheme, 'whatsapp');
    expect(h.systemShared, isEmpty);
  });

  testWidgets('More apps sends the picture through the system sheet', (
    tester,
  ) async {
    final png = Uint8List.fromList([9, 9]);
    final h = await _pump(tester, xirr: null, cardPng: png);
    await _openSheet(tester);
    await tester.tap(find.text('More apps'));
    await tester.pumpAndSettle();

    expect(h.systemSharedPng.single, png);
    expect(_referrer(h.systemShared.single)['utm_medium'], 'share_sheet');
  });

  testWidgets('privacy turning on mid-sheet drops the figure and resets the '
      'switch', (tester) async {
    final h = await _pump(tester, xirr: _display);
    await _openSheet(tester);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pump();

    h.container.read(_xirrSourceProvider.notifier).set(null);
    await tester.pump();
    expect(find.byType(SwitchListTile), findsNothing);
    // The figure comes back: the switch must be off again.
    h.container.read(_xirrSourceProvider.notifier).set(_display);
    await tester.pump();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    expect(find.textContaining('My XIRR'), findsNothing);
  });

  testWidgets('when nothing can open, the sheet stays with an inline error', (
    tester,
  ) async {
    final h = await _pump(tester, whatsappInstalled: false);
    h.shareSheetThrows = true;
    await _openSheet(tester);
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();
    expect(find.text('Could not open sharing. Try again.'), findsOneWidget);
    expect(find.byType(ShareInvTrackSheet), findsOneWidget);
    expect(h.analytics.loggedEvents, isEmpty);
  });

  testWidgets('Rate opens the Play app, else the web listing', (tester) async {
    final h = await _pump(tester, playInstalled: false);
    await tester.tap(find.text('rate'));
    await tester.pumpAndSettle();

    expect(h.launched.map((u) => u.scheme), ['market', 'https']);
    expect(h.launched.last.queryParameters, {'id': invTrackPlayPackage});
    expect(h.analytics.loggedEvents.single.name, 'rate_app_tapped');
    expect(h.analytics.loggedEvents.single.parameters, isNull);
  });

  testWidgets('a launcher that throws still falls back to the share sheet', (
    tester,
  ) async {
    final h = await _pump(tester, launcherThrows: true);
    await _openSheet(tester);
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();

    expect(h.launched.single.scheme, 'whatsapp');
    expect(h.systemShared, hasLength(1));
    expect(
      h.analytics.loggedEvents.single.parameters!['channel'],
      'share_sheet',
    );
    expect(find.byType(ShareInvTrackSheet), findsNothing);
  });

  testWidgets('Rate falls back to the web listing when the Play app throws', (
    tester,
  ) async {
    final h = await _pump(tester, launcherThrows: true);
    await tester.tap(find.text('rate'));
    await tester.pumpAndSettle();

    expect(h.launched.map((u) => u.scheme), ['market', 'https']);
    expect(find.text('Could not open Google Play.'), findsNothing);
  });

  test('launchSafely keeps the result and turns a throw into false', () async {
    expect(await launchSafely((_) async => true)(Uri.parse('x:y')), isTrue);
    expect(await launchSafely((_) async => false)(Uri.parse('x:y')), isFalse);
    expect(
      await launchSafely((_) async => throw Exception('boom'))(
        Uri.parse('x:y'),
      ),
      isFalse,
    );
  });
}
