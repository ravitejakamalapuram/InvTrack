import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/repositories/investment_repository.dart';
import 'package:inv_tracker/features/settings/data/services/handover_sheet_prefs.dart';
import 'package:inv_tracker/features/settings/presentation/screens/handover_sheet_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo extends Mock implements InvestmentRepository {}

class _Privacy extends PrivacyModeNotifier {
  _Privacy(this.on);
  final bool on;
  @override
  bool build() => on;
}

InvestmentEntity _inv(
  String id,
  InvestmentStatus status, {
  HandoverDetails? handover,
}) => InvestmentEntity(
  id: id,
  name: id,
  type: InvestmentType.fixedDeposit,
  status: status,
  createdAt: DateTime(2024),
  updatedAt: DateTime(2024),
  currency: 'INR',
  handover: handover,
);

Future<_Repo> _pump(
  WidgetTester tester, {
  required bool privacy,
  Map<String, Object> prefs = const {},
  bool failFirstLoad = false,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final repo = _Repo();
  var loads = 0;
  when(() => repo.getAllInvestments()).thenAnswer(
    (_) async => failFirstLoad && loads++ == 0
        ? throw StateError('offline')
        : [
            _inv('Bank FD', InvestmentStatus.open),
            _inv(
              'Post office',
              InvestmentStatus.open,
              handover: const HandoverDetails(nominee: 'Meera'),
            ),
            _inv('Old FD', InvestmentStatus.closed),
          ],
  );
  when(() => repo.setHandoverDetails(any(), any())).thenAnswer((_) async {});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        investmentRepositoryProvider.overrideWithValue(repo),
        privacyModeProvider.overrideWith(() => _Privacy(privacy)),
        sharedPreferencesProvider.overrideWithValue(sp),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HandoverSheetScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  setUpAll(() => registerFallbackValue(const HandoverDetails()));

  testWidgets('shows the count, the details list and the share warning', (
    tester,
  ) async {
    await _pump(tester, privacy: false);
    expect(find.text('2 open investments will be included.'), findsOneWidget);
    expect(find.text('Details for your family'), findsOneWidget);
    expect(find.text('Add nominee, papers and contact'), findsOneWidget);
    expect(find.text('Nominee: Meera'), findsOneWidget);
    expect(find.text('Old FD'), findsNothing);
    expect(find.textContaining('Privacy mode is on'), findsNothing);
    expect(find.textContaining('months old'), findsNothing);
  });

  testWidgets('says amounts are left out while privacy mode is on', (
    tester,
  ) async {
    await _pump(tester, privacy: true);
    expect(find.textContaining('Privacy mode is on'), findsOneWidget);
  });

  testWidgets('asks for a new sheet when the last one is old', (tester) async {
    final old = DateTime.now().subtract(const Duration(days: 250));
    await _pump(
      tester,
      privacy: false,
      prefs: {HandoverSheetPrefs.madeAtKey: old.toIso8601String()},
    );
    expect(find.textContaining('months old. Make a new one'), findsOneWidget);
  });

  testWidgets('saves details with only the last 4 of the account', (
    tester,
  ) async {
    final repo = await _pump(tester, privacy: false);
    await tester.tap(find.text('Bank FD'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nominee'), 'Ravi');
    await tester.enterText(
      find.widgetWithText(TextField, 'Account or folio number'),
      '1234 5678 9012',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved =
        verify(
              () => repo.setHandoverDetails('Bank FD', captureAny()),
            ).captured.single
            as HandoverDetails;
    expect(saved.nominee, 'Ravi');
    expect(saved.accountLast4, '9012');
  });

  testWidgets('the editor never takes more than a field can save', (
    tester,
  ) async {
    await _pump(tester, privacy: false);
    await tester.tap(find.text('Bank FD'));
    await tester.pumpAndSettle();
    const family = '👨‍👩‍👧‍👦'; // 1 character, 25 UTF-8 bytes
    final papers = find.widgetWithText(TextField, 'Where the papers are');
    await tester.enterText(papers, family * 200);
    final shown = tester.widget<TextField>(papers).controller!.text;
    // What the field shows is what is saved: nothing is cut off later.
    expect(shown, family * 32);
    expect(
      HandoverDetails.fromInput(papersLocation: shown).papersLocation,
      shown,
    );
  });

  testWidgets('a failed load says so and can be retried', (tester) async {
    await _pump(tester, privacy: false, failFirstLoad: true);
    expect(find.text('Could not load your investments.'), findsOneWidget);
    expect(find.text('Bank FD'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load your investments.'), findsNothing);
    expect(find.text('Bank FD'), findsOneWidget);
  });
}
