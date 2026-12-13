import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/repositories/investment_repository.dart';
import 'package:inv_tracker/features/settings/presentation/screens/handover_sheet_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements InvestmentRepository {}

class _Privacy extends PrivacyModeNotifier {
  _Privacy(this.on);
  final bool on;
  @override
  bool build() => on;
}

InvestmentEntity _inv(String id, InvestmentStatus status) => InvestmentEntity(
  id: id,
  name: id,
  type: InvestmentType.fixedDeposit,
  status: status,
  createdAt: DateTime(2024),
  updatedAt: DateTime(2024),
  currency: 'INR',
);

Future<void> _pump(WidgetTester tester, {required bool privacy}) async {
  final repo = _Repo();
  when(() => repo.getAllInvestments()).thenAnswer(
    (_) async => [
      _inv('a', InvestmentStatus.open),
      _inv('b', InvestmentStatus.open),
      _inv('c', InvestmentStatus.closed),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        investmentRepositoryProvider.overrideWithValue(repo),
        privacyModeProvider.overrideWith(() => _Privacy(privacy)),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HandoverSheetScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the count of open investments and the share warning', (
    tester,
  ) async {
    await _pump(tester, privacy: false);
    expect(find.text('2 open investments will be included.'), findsOneWidget);
    expect(find.textContaining('Anyone who gets this file'), findsOneWidget);
    expect(find.textContaining('Privacy mode is on'), findsNothing);
    expect(find.text('Create and share PDF'), findsOneWidget);
  });

  testWidgets('says amounts are left out while privacy mode is on', (
    tester,
  ) async {
    await _pump(tester, privacy: true);
    expect(find.textContaining('Privacy mode is on'), findsOneWidget);
  });
}
