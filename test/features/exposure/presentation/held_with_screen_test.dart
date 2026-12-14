import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/exposure/domain/held_with_exposure.dart';
import 'package:inv_tracker/features/exposure/presentation/providers/held_with_provider.dart';
import 'package:inv_tracker/features/exposure/presentation/screens/held_with_screen.dart';
import 'package:inv_tracker/features/exposure/presentation/widgets/held_with_card.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

InvestmentEntity _inv(
  String id,
  String name, {
  String? platform,
  InvestmentType type = InvestmentType.fixedDeposit,
}) => InvestmentEntity(
  id: id,
  name: name,
  type: type,
  status: InvestmentStatus.open,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  platform: platform,
  currency: 'INR',
);

class _Privacy extends PrivacyModeNotifier {
  final bool on;
  _Privacy(this.on);
  @override
  bool build() => on;
}

HeldWithExposure _exposure({Map<String, double>? inBase}) =>
    HeldWithExposureBuilder.build(
      investments: [
        _inv('a', 'HDFC FD 2025', platform: 'HDFC Bank'),
        _inv('b', 'HDFC Tax Saver', platform: 'HDFC Bank'),
        _inv(
          'c',
          'P2P pool',
          platform: 'LenDenClub',
          type: InvestmentType.p2pLending,
        ),
        _inv('d', 'Old bond', type: InvestmentType.bonds),
      ],
      valuesInBase: inBase ?? {'a': 410000, 'b': 230210, 'c': 310000},
      valuesInInr: {'a': 410000, 'b': 230210, 'c': 310000},
    );

Future<void> _pump(
  WidgetTester tester,
  Widget home,
  HeldWithExposure exposure, {
  bool privacy = false,
  int archived = 0,
  String currency = 'INR',
  AsyncValue<int>? archivedAsync,
}) async {
  // Tall enough for every group: the list builds rows lazily.
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => home is HeldWithScreen
            ? home
            : Scaffold(body: SingleChildScrollView(child: home)),
      ),
      GoRoute(path: '/held-with', builder: (_, _) => const HeldWithScreen()),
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
        currencyCodeProvider.overrideWithValue(currency),
        heldWithExposureProvider.overrideWithValue(AsyncData(exposure)),
        heldWithArchivedCountProvider.overrideWithValue(
          archivedAsync ?? AsyncData(archived),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('HeldWithScreen', () {
    testWidgets('groups by bank and warns above the ₹5 lakh cover', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, const HeldWithScreen(), _exposure(), archived: 2);

      expect(
        find.text(
          'Fixed deposits at 1 bank or platform are above the ₹5 lakh insured '
          'limit, if it is a bank',
        ),
        findsOne,
      );
      expect(find.text('HDFC Bank'), findsOne);
      expect(find.text('₹6,40,210'), findsWidgets);
      expect(
        find.text(
          '₹6,40,210 in fixed deposits, ₹1,40,210 above the ₹5 lakh cover '
          'if this is a bank',
        ),
        findsOne,
      );
      expect(find.text('Not recorded'), findsOne);
      expect(find.text('Awaiting current value'), findsOne);
      expect(find.text('Archived investments are not included.'), findsOne);
      expect(
        find.bySemanticsLabel('HDFC Bank, 6.4 lakh rupees, 67% of your money'),
        findsOne,
      );
      semantics.dispose();
    });

    testWidgets('privacy mode hides every amount, spoken ones included', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, const HeldWithScreen(), _exposure(), privacy: true);

      expect(find.textContaining('6,40,210'), findsNothing);
      expect(find.textContaining('1,40,210'), findsNothing);
      // The warning is hidden too: it would reveal a lower bound.
      expect(find.textContaining('₹5 lakh'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('₹5 lakh')), findsNothing);
      expect(
        find.bySemanticsLabel('HDFC Bank, Hidden amount, 67% of your money'),
        findsOne,
      );
      expect(find.bySemanticsLabel('HDFC FD 2025, Hidden amount'), findsOne);
      expect(find.bySemanticsLabel(RegExp('rupees')), findsNothing);
      semantics.dispose();
    });

    testWidgets('the insurance warning stays in INR with another base', (
      tester,
    ) async {
      await _pump(
        tester,
        const HeldWithScreen(),
        _exposure(inBase: {'a': 4920, 'b': 2762.52, 'c': 3720}),
        currency: 'USD',
      );
      expect(find.text('\$7,683'), findsWidgets);
      expect(
        find.text(
          '₹6,40,210 in fixed deposits, ₹1,40,210 above the ₹5 lakh cover '
          'if this is a bank',
        ),
        findsOne,
      );
    });

    testWidgets('tapping an investment opens it', (tester) async {
      await _pump(tester, const HeldWithScreen(), _exposure());
      await tester.tap(find.text('P2P pool'));
      await tester.pumpAndSettle();
      expect(find.text('detail c'), findsOne);
    });

    testWidgets('a screen reader can open an investment row', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, const HeldWithScreen(), _exposure());
      tester.semantics.tap(find.semantics.byLabel(RegExp(r'^P2P pool, ')));
      await tester.pumpAndSettle();
      expect(find.text('detail c'), findsOne);
      semantics.dispose();
    });

    testWidgets('a one-paisa excess shows its paise, never ₹0', (tester) async {
      final e = HeldWithExposureBuilder.build(
        investments: [_inv('a', 'FD', platform: 'SBI')],
        valuesInBase: {'a': 500000.01},
        valuesInInr: {'a': 500000.01},
      );
      await _pump(tester, const HeldWithScreen(), e);
      expect(find.textContaining('₹0.01 above the ₹5 lakh cover'), findsOne);
    });

    testWidgets('no archived note while the archived list is loading', (
      tester,
    ) async {
      await _pump(
        tester,
        const HeldWithScreen(),
        _exposure(),
        archivedAsync: const AsyncLoading(),
      );
      expect(find.text('Archived investments are not included.'), findsNothing);
    });

    testWidgets('Retry restarts the valuation stream after it fails', (
      tester,
    ) async {
      // The valuation stream fails on its first listen and works after.
      var listens = 0;
      await tester.pumpWidget(
        ProviderScope(
          // No automatic retry: only the Retry button may re-listen.
          retry: (_, _) => null,
          overrides: [
            privacyModeProvider.overrideWith(() => _Privacy(false)),
            currencyCodeProvider.overrideWithValue('INR'),
            heldWithArchivedCountProvider.overrideWithValue(const AsyncData(0)),
            allValuationSnapshotsProvider.overrideWith((ref) {
              listens++;
              return listens == 1
                  ? Stream<List<InvestmentValuationSnapshot>>.error(
                      Exception('offline'),
                    )
                  : Stream.value(const []);
            }),
            heldWithExposureProvider.overrideWith(
              (ref) => ref
                  .watch(allValuationSnapshotsProvider)
                  .whenData((_) => _exposure()),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const HeldWithScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Retry'), findsOne);
      expect(listens, 1);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();

      expect(listens, 2);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('HDFC Bank'), findsOne);
    });

    testWidgets('empty state with nothing open', (tester) async {
      await _pump(tester, const HeldWithScreen(), HeldWithExposure.empty);
      expect(find.text('Nothing held yet'), findsOne);
    });
  });

  group('HeldWithCard', () {
    testWidgets('names the bank above the cover and opens the screen', (
      tester,
    ) async {
      await _pump(tester, const HeldWithCard(), _exposure());
      expect(
        find.text(
          'HDFC Bank: deposits may be above the ₹5 lakh insured limit, if it is a bank',
        ),
        findsOne,
      );
      await tester.tap(find.byType(HeldWithCard));
      await tester.pumpAndSettle();
      expect(find.byType(HeldWithScreen), findsOne);
    });

    testWidgets('otherwise shows the largest share, with no amount', (
      tester,
    ) async {
      final e = HeldWithExposureBuilder.build(
        investments: [
          _inv('a', 'A', platform: 'SBI'),
          _inv('b', 'B', platform: 'Grip', type: InvestmentType.bonds),
        ],
        valuesInBase: {'a': 300000, 'b': 100000},
        valuesInInr: {'a': 300000, 'b': 100000},
      );
      await _pump(tester, const HeldWithCard(), e);
      expect(find.text('Largest: SBI, 75% of your money'), findsOne);
      expect(find.textContaining('₹'), findsNothing);
    });

    testWidgets('privacy mode hides the warning and shows the share', (
      tester,
    ) async {
      await _pump(tester, const HeldWithCard(), _exposure(), privacy: true);
      expect(find.textContaining('₹5 lakh'), findsNothing);
      expect(find.text('Largest: HDFC Bank, 67% of your money'), findsOne);
    });

    testWidgets('counts banks when more than one is above the cover', (
      tester,
    ) async {
      final e = HeldWithExposureBuilder.build(
        investments: [
          _inv('a', 'A', platform: 'SBI'),
          _inv('b', 'B', platform: 'Axis'),
        ],
        valuesInBase: {'a': 600000, 'b': 700000},
        valuesInInr: {'a': 600000, 'b': 700000},
      );
      await _pump(tester, const HeldWithCard(), e);
      expect(
        find.text(
          '2 banks or platforms may have deposits above the ₹5 lakh insured limit, if they are banks',
        ),
        findsOne,
      );
    });

    testWidgets('hidden while nothing has a value yet', (tester) async {
      final e = HeldWithExposureBuilder.build(
        investments: [_inv('a', 'A', platform: 'SBI')],
        valuesInBase: const {},
        valuesInInr: const {},
      );
      await _pump(tester, const HeldWithCard(), e);
      expect(find.text('Held with'), findsNothing);
    });

    testWidgets('hidden when no investment has a bank or platform', (
      tester,
    ) async {
      final e = HeldWithExposureBuilder.build(
        investments: [_inv('a', 'A')],
        valuesInBase: {'a': 900000},
        valuesInInr: {'a': 900000},
      );
      await _pump(tester, const HeldWithCard(), e);
      expect(find.text('Held with'), findsNothing);
    });
  });
}
