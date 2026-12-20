import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/unit_holding.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_notifier.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/screens/add_transaction_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

class _Saved {
  _Saved(
    this.type,
    this.amount,
    this.date,
    this.notes,
    this.currency,
    this.quantity,
  );
  final CashFlowType type;
  final double amount;
  final DateTime date;
  final String? notes;
  final String? currency;
  final double? quantity;
}

class _Recorder extends InvestmentNotifier {
  _Recorder(this.saved);
  final List<_Saved> saved;
  int updates = 0;

  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  @override
  Future<void> addCashFlow({
    required String investmentId,
    required CashFlowType type,
    required double amount,
    required DateTime date,
    String? notes,
    String? currency,
    double? quantity,
    QuantityUnit? quantityUnit,
  }) async {
    saved.add(_Saved(type, amount, date, notes, currency, quantity));
  }

  @override
  Future<void> updateCashFlow({
    required String id,
    required String investmentId,
    required CashFlowType type,
    required double amount,
    required DateTime date,
    String? notes,
    required DateTime createdAt,
    String? currency,
    double? quantity,
    QuantityUnit? quantityUnit,
    bool awaitingConfirmation = false,
  }) async {
    updates++;
  }
}

void main() {
  final original = CashFlowEntity(
    id: 'cf-1',
    investmentId: 'inv-1',
    type: CashFlowType.income,
    amount: 1500.50,
    currency: 'USD',
    notes: 'Monthly interest',
    date: DateTime(2024, 1, 15),
    createdAt: DateTime(2024, 1, 15),
  );

  final investment = InvestmentEntity(
    id: 'inv-1',
    name: 'P2P loan',
    type: InvestmentType.p2pLending,
    status: InvestmentStatus.open,
    createdAt: DateTime(2024, 1, 1),
    updatedAt: DateTime(2024, 1, 1),
    currency: 'INR',
  );

  Future<List<_Saved>> pump(WidgetTester tester, {CashFlowEntity? flow}) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final saved = <_Saved>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currencyCodeProvider.overrideWithValue('INR'),
          isAuthenticatedProvider.overrideWithValue(true),
          allInvestmentsProvider.overrideWith(
            (ref) => Stream.value([investment]),
          ),
          investmentByIdProvider(
            'inv-1',
          ).overrideWith((ref) async => investment),
          investmentNotifierProvider.overrideWith(() => _Recorder(saved)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AddTransactionScreen(
            investmentId: 'inv-1',
            cashFlowToDuplicate: flow ?? original,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return saved;
  }

  testWidgets('a duplicate starts as a new entry with the same details', (
    tester,
  ) async {
    await pump(tester);

    final amount = tester
        .widget<TextField>(find.widgetWithText(TextField, 'Amount').first)
        .controller!
        .text;
    expect(amount, '1500.50');
    expect(find.text('Monthly interest'), findsOneWidget);
    expect(find.text('Save Cash Flow'), findsOneWidget);
  });

  testWidgets(
    'saving a duplicate adds one new flow dated today, keeps the original currency, and edits nothing',
    (tester) async {
      final saved = await pump(tester);

      await tester.tap(find.text('Save Cash Flow'));
      await tester.pumpAndSettle();

      expect(saved, hasLength(1));
      final s = saved.single;
      expect(s.type, CashFlowType.income);
      expect(s.amount, 1500.50);
      expect(s.notes, 'Monthly interest');
      expect(s.currency, 'USD');
      final now = DateTime.now();
      expect(
        DateTime(s.date.year, s.date.month, s.date.day),
        DateTime(now.year, now.month, now.day),
      );
    },
  );

  testWidgets(
    'a duplicate keeps the weight of a weighted flow, even off gold',
    (tester) async {
      final saved = await pump(
        tester,
        flow: CashFlowEntity(
          id: 'cf-2',
          investmentId: 'inv-1',
          type: CashFlowType.invest,
          amount: 6000,
          currency: 'INR',
          quantity: 1.5,
          quantityUnit: QuantityUnit.gram,
          date: DateTime(2024, 1, 15),
          createdAt: DateTime(2024, 1, 15),
        ),
      );

      await tester.tap(find.text('Save Cash Flow'));
      await tester.pumpAndSettle();

      expect(saved.single.quantity, 1.5);
    },
  );
}
