import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/settings/domain/handover_sheet_builder.dart';

InvestmentEntity inv(
  String id,
  String name, {
  InvestmentType type = InvestmentType.fixedDeposit,
  InvestmentStatus status = InvestmentStatus.open,
  String? platform,
  DateTime? maturity,
  double? currentValue,
  String currency = 'INR',
  String? notes,
  HandoverDetails? handover,
}) => InvestmentEntity(
  id: id,
  name: name,
  type: type,
  status: status,
  createdAt: DateTime(2024, 1, 1),
  updatedAt: DateTime(2024, 1, 1),
  platform: platform,
  maturityDate: maturity,
  currentValue: currentValue,
  currentValueDate: currentValue == null ? null : DateTime(2026, 12, 1),
  currency: currency,
  notes: notes,
  handover: handover,
);

CashFlowEntity cf(
  String inv,
  CashFlowType type,
  double amount, {
  String currency = 'INR',
  DateTime? date,
}) => CashFlowEntity(
  id: '$inv-$type-$amount',
  investmentId: inv,
  date: date ?? DateTime(2025, 1, 1),
  type: type,
  amount: amount,
  createdAt: DateTime(2025, 1, 1),
  currency: currency,
);

void main() {
  final asOf = DateTime(2026, 12, 13);

  test('groups open investments by platform, unnamed platform last', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [
        inv('a', 'FD 1', platform: 'HDFC Bank'),
        inv('b', 'Gold', platform: null),
        inv('c', 'FD 2', platform: 'HDFC Bank'),
        inv('d', 'Bond', platform: 'Zerodha'),
      ],
      cashFlows: const [],
      asOf: asOf,
      includeAmounts: true,
    );
    expect(sheet.groups.map((g) => g.platform), ['HDFC Bank', 'Zerodha', null]);
    expect(sheet.groups.first.holdings.map((h) => h.name), ['FD 1', 'FD 2']);
  });

  test('closed and archived investments are left out and counted', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [
        inv('a', 'Open FD'),
        inv('b', 'Closed FD', status: InvestmentStatus.closed),
      ],
      cashFlows: const [],
      asOf: asOf,
      includeAmounts: true,
    );
    expect(sheet.holdings.map((h) => h.name), ['Open FD']);
    expect(sheet.closedCount, 1);
  });

  test('invested is net principal; an unvalued FD shows an estimate', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [inv('a', 'FD')],
      cashFlows: [
        cf('a', CashFlowType.invest, 100000.10),
        cf('a', CashFlowType.invest, 50000.20),
        cf('a', CashFlowType.income, 500),
      ],
      asOf: asOf,
      includeAmounts: true,
    );
    final h = sheet.holdings.single;
    expect(h.invested, closeTo(150000.30, 1e-9));
    expect(h.valueIsEstimate, isTrue);
    expect(h.currentValue, closeTo(150000.30, 1e-9));
    expect(h.currency, 'INR');
  });

  test('uses the recorded current value and its currency', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [inv('a', 'FD', currentValue: 123456.78)],
      cashFlows: [cf('a', CashFlowType.invest, 100000)],
      asOf: asOf,
      includeAmounts: true,
    );
    expect(sheet.holdings.single.currentValue, 123456.78);
    expect(sheet.holdings.single.valueIsEstimate, isFalse);
  });

  test('a payment dated today counts; one dated tomorrow does not', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [inv('a', 'FD')],
      cashFlows: [
        cf('a', CashFlowType.invest, 1000, date: DateTime(2026, 12, 13)),
        cf('a', CashFlowType.income, 10, date: DateTime(2026, 12, 13)),
        cf('a', CashFlowType.invest, 500, date: DateTime(2026, 12, 14)),
      ],
      asOf: DateTime(2026, 12, 13, 9),
      includeAmounts: true,
    );
    final h = sheet.holdings.single;
    expect(h.invested, 1000);
    expect(h.currentValue, 1000);
  });

  test('mixed-currency cash flows give no invested figure (money rule 2)', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [inv('a', 'FD')],
      cashFlows: [
        cf('a', CashFlowType.invest, 1000),
        cf('a', CashFlowType.invest, 10, currency: 'USD'),
      ],
      asOf: asOf,
      includeAmounts: true,
    );
    expect(sheet.holdings.single.invested, isNull);
  });

  test('includeAmounts false drops every amount but keeps names and dates', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [
        inv('a', 'FD', currentValue: 5, maturity: DateTime(2027, 3, 1)),
      ],
      cashFlows: [cf('a', CashFlowType.invest, 100)],
      asOf: asOf,
      includeAmounts: false,
    );
    final h = sheet.holdings.single;
    expect(h.invested, isNull);
    expect(h.currentValue, isNull);
    expect(h.maturityDate, DateTime(2027, 3, 1));
    expect(sheet.includesAmounts, isFalse);
  });

  test('nearest maturity first inside a platform, undated last', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [
        inv('a', 'Late', platform: 'P', maturity: DateTime(2030, 1, 1)),
        inv('b', 'None', platform: 'P'),
        inv('c', 'Soon', platform: 'P', maturity: DateTime(2027, 1, 1)),
      ],
      cashFlows: const [],
      asOf: asOf,
      includeAmounts: true,
    );
    expect(sheet.holdings.map((h) => h.name), ['Soon', 'Late', 'None']);
  });

  test('privacy mode leaves out investment notes, which can hold amounts', () {
    final on = HandoverSheetBuilder.build(
      investments: [inv('a', 'FD', notes: 'topped up 5L')],
      cashFlows: const [],
      asOf: asOf,
      includeAmounts: true,
    );
    final off = HandoverSheetBuilder.build(
      investments: [inv('a', 'FD', notes: 'topped up 5L')],
      cashFlows: const [],
      asOf: asOf,
      includeAmounts: false,
    );
    expect(on.holdings.single.notes, 'topped up 5L');
    expect(off.holdings.single.notes, isNull);
  });

  test('uses a valuation snapshot for a market-value holding', () {
    final sheet = HandoverSheetBuilder.build(
      investments: [inv('g', 'Gold', type: InvestmentType.gold)],
      cashFlows: [cf('g', CashFlowType.invest, 100000)],
      snapshots: {
        'g': [
          InvestmentValuationSnapshot(
            id: 's1',
            investmentId: 'g',
            amount: 130000,
            currency: 'INR',
            effectiveDate: DateTime(2026, 12, 1),
            kind: ValuationKind.marketValue,
            provenance: ValuationProvenance.manual,
            createdAt: DateTime(2026, 12, 1),
          ),
        ],
      },
      asOf: asOf,
      includeAmounts: true,
    );
    expect(sheet.holdings.single.currentValue, 130000);
    expect(sheet.holdings.single.valueIsEstimate, isFalse);
  });

  test('handover details reach the sheet, also in privacy mode', () {
    const d = HandoverDetails(nominee: 'Meera', accountLast4: '9012');
    for (final amounts in [true, false]) {
      final sheet = HandoverSheetBuilder.build(
        investments: [inv('a', 'FD', handover: d)],
        cashFlows: const [],
        asOf: asOf,
        includeAmounts: amounts,
      );
      expect(sheet.holdings.single.details, d);
    }
  });

  test('claim guidance lists each present type once, only when asked', () {
    final investments = [
      inv('a', 'FD 1'),
      inv('b', 'Gold', type: InvestmentType.gold),
      inv('c', 'FD 2'),
      inv('d', 'Misc', type: InvestmentType.other),
      inv(
        'e',
        'Closed MF',
        type: InvestmentType.mutualFunds,
        status: InvestmentStatus.closed,
      ),
    ];
    final on = HandoverSheetBuilder.build(
      investments: investments,
      cashFlows: const [],
      asOf: asOf,
      includeAmounts: true,
      includeClaimGuidance: true,
    );
    expect(on.claimTypes, [InvestmentType.fixedDeposit, InvestmentType.gold]);
    final off = HandoverSheetBuilder.build(
      investments: investments,
      cashFlows: const [],
      asOf: asOf,
      includeAmounts: true,
    );
    expect(off.claimTypes, isEmpty);
  });
}
