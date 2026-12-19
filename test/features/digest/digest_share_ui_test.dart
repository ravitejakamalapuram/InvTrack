import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/calculations/period_inflows.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/digest/domain/digest_share.dart';
import 'package:inv_tracker/features/digest/domain/monthly_digest.dart';
import 'package:inv_tracker/features/digest/presentation/providers/monthly_digest_provider.dart';
import 'package:inv_tracker/features/digest/presentation/screens/monthly_recap_screen.dart';
import 'package:inv_tracker/features/digest/presentation/widgets/digest_share_card.dart';
import 'package:inv_tracker/features/digest/presentation/widgets/digest_share_sheet.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/settings/presentation/providers/app_share_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

import '../../helpers/inter_font.dart';
import '../../mocks/mock_analytics_service.dart';

class _Privacy extends PrivacyModeNotifier {
  _Privacy(this.on);
  final bool on;
  @override
  bool build() => on;
  @override
  Future<void> toggle() async => state = !state;
}

final _october = DigestMonth.parse('2026-10');

MonthlyDigest _digest({int count = 2}) => MonthlyDigest(
  month: _october,
  baseCurrency: 'INR',
  moneyIn: count == 0
      ? PeriodInflows.empty
      : PeriodInflows(total: 18400, count: count, investmentCount: 2),
  previousMoneyIn: const PeriodInflows(
    total: 16428.57,
    count: 1,
    investmentCount: 1,
  ),
  payouts: count == 0
      ? const []
      : [
          DigestPayout(
            investmentId: 'a',
            name: 'Senior citizen FD',
            date: DateTime(2026, 10, 4),
            amount: 11040,
            type: InvestmentType.fixedDeposit,
          ),
          DigestPayout(
            investmentId: 'b',
            name: 'P2P pool',
            date: DateTime(2026, 10, 9),
            amount: 7360,
            type: InvestmentType.p2pLending,
          ),
        ],
  maturingNextMonth: const [],
  needingValue: const [],
);

Widget _app(Widget home, {List<Object> overrides = const []}) => ProviderScope(
  overrides: overrides.cast(),
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  ),
);

void main() {
  setUpAll(loadInterFont);

  testWidgets('the card shows percentages and no amount or name', (
    tester,
  ) async {
    final share = DigestShare.from(_digest())!;
    await tester.pumpWidget(
      _app(Scaffold(body: DigestShareCard(share: share))),
    );

    expect(find.text('Your October'), findsOneWidget);
    expect(find.text('Payouts up 12%'), findsOneWidget);
    expect(find.text('Fixed Deposit'), findsOneWidget);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('P2P Lending'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    expect(find.textContaining('Senior citizen'), findsNothing);
    expect(find.textContaining('₹'), findsNothing);
    expect(find.textContaining('18'), findsNothing);
  });

  testWidgets('the recap offers share in privacy mode and none when quiet', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        MonthlyRecapScreen(month: _october),
        overrides: [
          currencyCodeProvider.overrideWith((ref) => 'INR'),
          privacyModeProvider.overrideWith(() => _Privacy(true)),
          monthlyDigestProvider(
            _october,
          ).overrideWithValue(AsyncData(_digest())),
        ],
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Share this month'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      _app(
        MonthlyRecapScreen(month: _october),
        overrides: [
          currencyCodeProvider.overrideWith((ref) => 'INR'),
          privacyModeProvider.overrideWith(() => _Privacy(false)),
          monthlyDigestProvider(
            _october,
          ).overrideWithValue(AsyncData(_digest(count: 0))),
        ],
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Share this month'), findsNothing);
  });

  testWidgets('Share on WhatsApp sends the card with the tagged link', (
    tester,
  ) async {
    final share = DigestShare.from(_digest())!;
    final analytics = FakeAnalyticsService();
    final png = Uint8List.fromList([1, 2, 3]);
    final sent = <String>[];
    await tester.pumpWidget(
      _app(
        overrides: [
          analyticsServiceProvider.overrideWithValue(analytics),
          shareCardRendererProvider.overrideWithValue((_) async => png),
          whatsAppImageShareProvider.overrideWithValue((bytes, text) async {
            expect(bytes, png);
            sent.add(text);
            return true;
          }),
        ],
        Scaffold(body: DigestShareSheet(share: share)),
      ),
    );
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();
    expect(sent.single, startsWith('My October on InvTrack: Payouts up 12%'));
    expect(sent.single, contains('utm_medium%3Dmonthly_recap'));
    expect(analytics.loggedEvents.map((e) => e.name), [
      'monthly_recap_shared',
    ]);
  });

  testWidgets('Share renders the card to a PNG and hands it over', (
    tester,
  ) async {
    final share = DigestShare.from(_digest())!;
    final analytics = FakeAnalyticsService();
    Uint8List? sent;
    String? captionSent;
    await tester.pumpWidget(
      _app(
        overrides: [analyticsServiceProvider.overrideWithValue(analytics)],
        Scaffold(
          body: DigestShareSheet(
            share: share,
            sender: ({required Uint8List png, required String caption}) async {
              sent = png;
              captionSent = caption;
            },
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Share'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(sent, isNotNull);
    // PNG signature.
    expect(sent!.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);
    expect(analytics.loggedEvents.map((e) => (e.name, e.parameters)), [
      ('monthly_recap_shared', null),
    ]);
    expect(
      captionSent,
      'My October on InvTrack: Payouts up 12%\n'
      '${AppShareLinks.playListing(ShareChannel.monthlyRecap)}',
    );
  });

  testWidgets('the card survives a huge text scale and has a semantics label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final share = DigestShare.from(_digest())!;
    await tester.pumpWidget(
      _app(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(body: DigestShareCard(share: share)),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel(
        'Share preview. October. Payouts up 12%. '
        'Fixed Deposit 60 percent, P2P Lending 40 percent',
      ),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a custom type label never reaches the card', (tester) async {
    final digest = MonthlyDigest(
      month: _october,
      baseCurrency: 'INR',
      moneyIn: const PeriodInflows(total: 100, count: 1, investmentCount: 1),
      previousMoneyIn: PeriodInflows.empty,
      payouts: [
        DigestPayout(
          investmentId: 'a',
          name: 'Uncle Raj loan',
          date: DateTime(2026, 10, 4),
          amount: 100,
          type: InvestmentType.financing,
        ),
      ],
      maturingNextMonth: const [],
      needingValue: const [],
    );
    final share = DigestShare.from(digest)!;
    await tester.pumpWidget(
      _app(Scaffold(body: DigestShareCard(share: share))),
    );
    expect(find.text('First month with payouts'), findsOneWidget);
    expect(find.textContaining('Uncle'), findsNothing);
    expect(find.text('Financing'), findsOneWidget);
  });

  testWidgets('a failed share shows a snackbar, logs no path, sends no event', (
    tester,
  ) async {
    final share = DigestShare.from(_digest())!;
    final analytics = FakeAnalyticsService();
    await tester.pumpWidget(
      _app(
        overrides: [analyticsServiceProvider.overrideWithValue(analytics)],
        Scaffold(
          body: DigestShareSheet(
            share: share,
            sender: ({required Uint8List png, required String caption}) async {
              throw const FileSystemException(
                'boom',
                '/data/user/0/app/cache/invtrack_monthly_recap.png',
              );
            },
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Share'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(find.text('Could not share. Please try again.'), findsOneWidget);
    expect(analytics.loggedEvents, isEmpty);
    // The button is usable again.
    expect(
      tester
          .widget<ButtonStyleButton>(
            find.ancestor(
              of: find.text('Share'),
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });
}
