import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/screens/recently_deleted_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

import '../../helpers/inter_font.dart';

Future<void> _pump(WidgetTester tester, List<InvestmentEntity> items) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        deletedInvestmentsProvider.overrideWithValue(AsyncData(items)),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: RecentlyDeletedScreen(),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(loadInterFont);

  testWidgets('lists a deleted investment with days left, Restore and '
      'Delete Forever', (tester) async {
    final deleted = DateTime.now().subtract(const Duration(days: 5));
    await _pump(tester, [
      InvestmentEntity(
        id: 'a',
        name: 'Bank FD',
        type: InvestmentType.fixedDeposit,
        status: InvestmentStatus.open,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
        currency: 'INR',
        isArchived: true,
        deletedAt: deleted,
      ),
    ]);

    expect(find.text('Recently Deleted'), findsOneWidget);
    expect(find.text('Bank FD'), findsOneWidget);
    expect(find.text('25 days left'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    expect(find.text('Delete Forever'), findsOneWidget);
  });

  testWidgets('says so when nothing is in the bin', (tester) async {
    await _pump(tester, const []);
    expect(find.text('Nothing recently deleted'), findsOneWidget);
    expect(
      find.text(
        'Investments you delete stay here for 30 days, then are deleted for '
        'good.',
      ),
      findsOneWidget,
    );
  });
}
