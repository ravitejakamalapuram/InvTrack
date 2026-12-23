/// #800 (A60): Settings > Tax-year statement asks for a financial year,
/// exports it and says plainly when it cannot.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/core/utils/financial_year.dart';
import 'package:inv_tracker/features/auth/domain/entities/user_entity.dart';
import 'package:inv_tracker/features/auth/presentation/providers/auth_provider.dart';
import 'package:inv_tracker/features/security/presentation/providers/security_provider.dart';
import 'package:inv_tracker/features/settings/data/services/deletion_request_service.dart';
import 'package:inv_tracker/features/settings/presentation/providers/deletion_request_status_provider.dart';
import 'package:inv_tracker/features/settings/presentation/providers/export_provider.dart';
import 'package:inv_tracker/features/settings/presentation/screens/data_management_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../mocks/mock_analytics_service.dart';

class _TestSecurityNotifier extends SecurityNotifier {
  @override
  SecurityState build() => const SecurityState();
}

class _FakeTaxYearExport extends TaxYearExportNotifier {
  _FakeTaxYearExport({required this.years, this.exportError});

  final List<DateTime> years;
  final Object? exportError;
  final exported = <({DateTime fyStart, String shareText})>[];

  @override
  Future<List<DateTime>?> availableYears() async => years;

  @override
  Future<void> export({
    required DateTime fyStart,
    required String shareText,
  }) async {
    exported.add((fyStart: fyStart, shareText: shareText));
    state = exportError == null
        ? const AsyncValue.data(null)
        : AsyncValue.error(exportError!, StackTrace.empty);
  }
}

void main() {
  const user = UserEntity(id: 'user-1', email: 'user@example.com');
  final current = FinancialYear.startOf(DateTime.now());
  final previous = DateTime(current.year - 1, DateTime.april);

  String label(DateTime start) =>
      'FY ${start.year}-${((start.year + 1) % 100).toString().padLeft(2, '0')}';

  late FakeAnalyticsService analytics;
  late SharedPreferences prefs;
  setUp(() async {
    analytics = FakeAnalyticsService();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<_FakeTaxYearExport> open(
    WidgetTester tester,
    _FakeTaxYearExport fake,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          securityProvider.overrideWith(_TestSecurityNotifier.new),
          deletionRequestStatusProvider.overrideWith(
            (ref) => Stream.value(DeletionRequestStatus.none),
          ),
          taxYearExportStateProvider.overrideWith(() => fake),
          currencyCodeProvider.overrideWithValue('INR'),
          analyticsServiceProvider.overrideWithValue(analytics),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const DataManagementScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return fake;
  }

  testWidgets('the tile names the statement and who it is for', (tester) async {
    await open(tester, _FakeTaxYearExport(years: const []));
    expect(find.text('Tax-year statement'), findsOneWidget);
    expect(
      find.text(
        'Income, interest and gains for one financial year, for your CA',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the picker lists the years, the current one as so far', (
    tester,
  ) async {
    final fake = await open(
      tester,
      _FakeTaxYearExport(years: [current, previous]),
    );
    await tester.tap(find.text('Tax-year statement'));
    await tester.pumpAndSettle();

    expect(find.text('Choose a financial year'), findsOneWidget);
    expect(find.text('${label(current)} (so far)'), findsOneWidget);
    expect(find.text(label(previous)), findsOneWidget);

    await tester.tap(find.text(label(previous)));
    await tester.pumpAndSettle();
    expect(fake.exported.single.fyStart, previous);
    expect(fake.exported.single.shareText, contains(label(previous)));
    expect(fake.exported.single.shareText, contains('not tax advice'));
    expect(
      analytics.loggedEvents.where(
        (e) => e.parameters?['format'] == 'tax_year_csv',
      ),
      hasLength(1),
    );
  });

  testWidgets('no ad is offered after an export, even when it used to be', (
    tester,
  ) async {
    // Past the 7 day ad-free period, so the old offer would have shown.
    await prefs.setInt(
      'ads_first_open_ms',
      DateTime(2020).millisecondsSinceEpoch,
    );
    final fake = await open(tester, _FakeTaxYearExport(years: [previous]));
    await tester.tap(find.text('Tax-year statement'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label(previous)));
    await tester.pumpAndSettle();
    expect(fake.exported.single.fyStart, previous);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('with no transactions it says so and shows no picker', (
    tester,
  ) async {
    await open(tester, _FakeTaxYearExport(years: const []));
    await tester.tap(find.text('Tax-year statement'));
    await tester.pumpAndSettle();
    expect(find.text('No transactions to export yet'), findsOneWidget);
    expect(find.text('Choose a financial year'), findsNothing);
  });

  testWidgets('a missing exchange rate is explained, not exported', (
    tester,
  ) async {
    await open(
      tester,
      _FakeTaxYearExport(
        years: [previous],
        exportError: CurrencyConversionException('no rate'),
      ),
    );
    await tester.tap(find.text('Tax-year statement'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label(previous)));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "Couldn't get exchange rates for some transactions. Connect to the "
        'internet and try again.',
      ),
      findsOneWidget,
    );
    expect(analytics.loggedEvents, isEmpty);
  });
}
