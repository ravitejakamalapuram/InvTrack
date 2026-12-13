import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/tax_year_statement.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

InvestmentEntity _inv(
  String id, {
  InvestmentType type = InvestmentType.fixedDeposit,
  InvestmentStatus status = InvestmentStatus.open,
  DateTime? closedAt,
  bool archived = false,
}) => InvestmentEntity(
  id: id,
  name: 'Investment $id',
  type: type,
  status: status,
  closedAt: closedAt,
  isArchived: archived,
  currency: 'INR',
  createdAt: DateTime(2020),
  updatedAt: DateTime(2020),
);

var _seq = 0;
CashFlowEntity _cf(
  String investmentId,
  CashFlowType type,
  double amount,
  DateTime date,
) => CashFlowEntity(
  id: 'cf${_seq++}',
  investmentId: investmentId,
  type: type,
  amount: amount,
  currency: 'INR',
  date: date,
  createdAt: date,
);

final _today = DateTime(2026, 12, 13);

void main() {
  group('TaxYearStatement', () {
    test('a 5L FD maturing at 5.4L is 40,000 of interest and no capital '
        'gain (CALC-09)', () {
      final fd = _inv(
        'fd',
        status: InvestmentStatus.closed,
        closedAt: DateTime(2025, 9, 15),
      );
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [fd],
        cashFlows: [
          _cf('fd', CashFlowType.invest, 500000, DateTime(2024, 9, 15)),
          _cf('fd', CashFlowType.returnFlow, 540000, DateTime(2025, 9, 15)),
        ],
        today: _today,
      );

      expect(s.rows, hasLength(1));
      final row = s.rows.single;
      expect(row.returned, 540000.0);
      expect(row.invested, 0.0);
      expect(row.closingResult, 40000.0);
      expect(row.closingResultKind, ClosingResultKind.interest);
      expect(row.heldMonths, 12);
      expect(s.interestOnClosing, 40000.0);
      expect(s.capitalGainOnClosing, 0.0);
      expect(s.lossOnClosing, 0.0);
    });

    test('a flow at 2025-04-01 00:00 counts in FY 2025-26 only (CALC-10)', () {
      final inv = _inv('p2p', type: InvestmentType.p2pLending);
      final flows = [
        _cf('p2p', CashFlowType.income, 1234.56, DateTime(2025, 4, 1)),
      ];
      final fy2425 = TaxYearStatement.build(
        fyStart: DateTime(2024, 4, 1),
        investments: [inv],
        cashFlows: flows,
        today: _today,
      );
      final fy2526 = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [inv],
        cashFlows: flows,
        today: _today,
      );
      expect(fy2425.income, 0.0);
      expect(fy2425.rows, isEmpty);
      expect(fy2526.income, 1234.56);
    });

    test(
      'a 31-Mar flow with a time of day counts in the earlier year only',
      () {
        final inv = _inv('a');
        final flows = [
          _cf('a', CashFlowType.income, 100, DateTime(2025, 3, 31, 10, 15)),
        ];
        expect(
          TaxYearStatement.build(
            fyStart: DateTime(2024, 4, 1),
            investments: [inv],
            cashFlows: flows,
            today: _today,
          ).income,
          100.0,
        );
        expect(
          TaxYearStatement.build(
            fyStart: DateTime(2025, 4, 1),
            investments: [inv],
            cashFlows: flows,
            today: _today,
          ).income,
          0.0,
        );
      },
    );

    test('income is reported in its own year and left out of the closing '
        'result', () {
      // A 1L FD paying 7,500 a year, closed at par.
      final fd = _inv(
        'fd',
        status: InvestmentStatus.closed,
        closedAt: DateTime(2026, 5, 1),
      );
      final flows = [
        _cf('fd', CashFlowType.invest, 100000, DateTime(2024, 5, 1)),
        _cf('fd', CashFlowType.income, 7500, DateTime(2025, 5, 1)),
        _cf('fd', CashFlowType.income, 7500, DateTime(2026, 5, 1)),
        _cf('fd', CashFlowType.returnFlow, 100000, DateTime(2026, 5, 1)),
      ];
      final s = TaxYearStatement.build(
        fyStart: DateTime(2026, 4, 1),
        investments: [fd],
        cashFlows: flows,
        today: _today,
      );
      expect(s.income, 7500.0);
      expect(s.rows.single.closingResult, 0.0);
      expect(s.interestOnClosing, 0.0);
    });

    test('gold sold above cost is a capital gain, net of fees', () {
      final gold = _inv(
        'g',
        type: InvestmentType.gold,
        status: InvestmentStatus.closed,
        closedAt: DateTime(2025, 12, 1),
      );
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [gold],
        cashFlows: [
          _cf('g', CashFlowType.invest, 200000, DateTime(2022, 11, 20)),
          _cf('g', CashFlowType.fee, 1500.5, DateTime(2022, 11, 20)),
          _cf('g', CashFlowType.returnFlow, 310000.25, DateTime(2025, 12, 1)),
        ],
        today: _today,
      );
      final row = s.rows.single;
      expect(row.closingResult, 108499.75);
      expect(row.closingResultKind, ClosingResultKind.capitalGain);
      expect(row.heldMonths, 36);
      expect(row.fees, 0.0, reason: 'the fee was paid in an earlier year');
      expect(s.capitalGainOnClosing, 108499.75);
    });

    test('a P2P loan that paid back less than it cost is a loss', () {
      final loan = _inv(
        'l',
        type: InvestmentType.p2pLending,
        status: InvestmentStatus.closed,
        closedAt: DateTime(2025, 6, 30),
      );
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [loan],
        cashFlows: [
          _cf('l', CashFlowType.invest, 50000, DateTime(2024, 1, 10)),
          _cf('l', CashFlowType.returnFlow, 30000, DateTime(2025, 6, 30)),
        ],
        today: _today,
      );
      expect(s.rows.single.closingResult, -20000.0);
      expect(s.rows.single.closingResultKind, ClosingResultKind.loss);
      expect(s.lossOnClosing, -20000.0);
      expect(s.interestOnClosing, 0.0);
    });

    test('an investment closed in an earlier year has no closing result', () {
      final fd = _inv(
        'fd',
        status: InvestmentStatus.closed,
        closedAt: DateTime(2024, 9, 15),
      );
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [fd],
        cashFlows: [
          _cf('fd', CashFlowType.invest, 500000, DateTime(2023, 9, 15)),
          _cf('fd', CashFlowType.returnFlow, 540000, DateTime(2024, 9, 15)),
        ],
        today: _today,
      );
      expect(s.rows, isEmpty);
    });

    test('a closed investment without a close date uses its last flow', () {
      final fd = _inv('fd', status: InvestmentStatus.closed);
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [fd],
        cashFlows: [
          _cf('fd', CashFlowType.invest, 100000, DateTime(2024, 4, 1)),
          _cf('fd', CashFlowType.returnFlow, 108000, DateTime(2025, 4, 1)),
        ],
        today: _today,
      );
      expect(s.rows.single.closedOn, DateTime(2025, 4, 1));
      expect(s.interestOnClosing, 8000.0);
    });

    test('archived investments are included and marked', () {
      final inv = _inv('a', archived: true);
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [inv],
        cashFlows: [_cf('a', CashFlowType.income, 900, DateTime(2025, 10, 1))],
        today: _today,
      );
      expect(s.rows.single.investment.isArchived, isTrue);
      expect(s.income, 900.0);
    });

    test('flows dated after today are left out', () {
      final inv = _inv('a');
      final s = TaxYearStatement.build(
        fyStart: DateTime(2026, 4, 1),
        investments: [inv],
        cashFlows: [
          _cf('a', CashFlowType.income, 500, DateTime(2026, 12, 13)),
          _cf('a', CashFlowType.income, 700, DateTime(2026, 12, 14)),
        ],
        today: _today,
      );
      expect(s.income, 500.0);
      expect(s.flows, hasLength(1));
    });

    test('totals add up the rows to the paisa', () {
      final flows = [
        _cf('a', CashFlowType.income, 0.1, DateTime(2025, 5, 1)),
        _cf('a', CashFlowType.income, 0.2, DateTime(2025, 6, 1)),
        _cf('b', CashFlowType.invest, 1000.05, DateTime(2025, 7, 1)),
        _cf('b', CashFlowType.fee, 10.01, DateTime(2025, 7, 1)),
      ];
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [_inv('a'), _inv('b')],
        cashFlows: flows,
        today: _today,
      );
      expect(s.income, 0.3);
      expect(s.invested, 1000.05);
      expect(s.fees, 10.01);
      expect(s.flows.map((f) => f.date), [
        DateTime(2025, 5, 1),
        DateTime(2025, 6, 1),
        DateTime(2025, 7, 1),
        DateTime(2025, 7, 1),
      ]);
    });

    test('yearsWithFlows lists financial years newest first', () {
      final flows = [
        _cf('a', CashFlowType.invest, 1, DateTime(2023, 3, 31)),
        _cf('a', CashFlowType.income, 1, DateTime(2023, 4, 1)),
        _cf('a', CashFlowType.income, 1, DateTime(2025, 8, 1)),
        _cf('a', CashFlowType.income, 1, DateTime(2027, 8, 1)),
      ];
      expect(TaxYearStatement.yearsWithFlows(flows, _today), [
        DateTime(2025, 4, 1),
        DateTime(2023, 4, 1),
        DateTime(2022, 4, 1),
      ]);
    });

    test('the money decides the year, not when close was tapped', () {
      // Matured 28 Mar 2026, marked closed on 5 Apr 2026.
      final fd = _inv(
        'fd',
        status: InvestmentStatus.closed,
        closedAt: DateTime(2026, 4, 5),
      );
      final flows = [
        _cf('fd', CashFlowType.invest, 100000, DateTime(2025, 3, 28)),
        _cf('fd', CashFlowType.returnFlow, 107000, DateTime(2026, 3, 28)),
      ];
      TaxYearStatement fy(int year) => TaxYearStatement.build(
        fyStart: DateTime(year, 4, 1),
        investments: [fd],
        cashFlows: flows,
        today: _today,
      );
      expect(fy(2025).interestOnClosing, 7000.0);
      expect(fy(2025).rows.single.closedOn, DateTime(2026, 3, 28));
      expect(fy(2026).rows, isEmpty);
    });

    test('a back-filled bond that ended in 2023 lands in FY 2023-24', () {
      final bond = _inv(
        'b',
        type: InvestmentType.bonds,
        status: InvestmentStatus.closed,
        closedAt: DateTime(2026, 12, 1),
      );
      final flows = [
        _cf('b', CashFlowType.invest, 10000, DateTime(2021, 6, 1)),
        _cf('b', CashFlowType.returnFlow, 12000, DateTime(2023, 6, 1)),
      ];
      expect(
        TaxYearStatement.build(
          fyStart: DateTime(2023, 4, 1),
          investments: [bond],
          cashFlows: flows,
          today: _today,
        ).interestOnClosing,
        2000.0,
      );
      expect(
        TaxYearStatement.build(
          fyStart: DateTime(2026, 4, 1),
          investments: [bond],
          cashFlows: flows,
          today: _today,
        ).rows,
        isEmpty,
      );
    });

    test('a fee booked after the year does not change its closing result', () {
      final g = _inv(
        'g',
        type: InvestmentType.gold,
        status: InvestmentStatus.closed,
      );
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [g],
        cashFlows: [
          _cf('g', CashFlowType.invest, 1000, DateTime(2024, 1, 1)),
          _cf('g', CashFlowType.returnFlow, 1500, DateTime(2026, 3, 31)),
          _cf('g', CashFlowType.fee, 50, DateTime(2026, 4, 1)),
        ],
        today: _today,
      );
      expect(s.rows.single.closingResult, 500.0);
    });

    test('flows of unknown investments are left out of both files', () {
      final s = TaxYearStatement.build(
        fyStart: DateTime(2025, 4, 1),
        investments: [_inv('a')],
        cashFlows: [
          _cf('a', CashFlowType.income, 10, DateTime(2025, 5, 1)),
          _cf('gone', CashFlowType.income, 99, DateTime(2025, 5, 1)),
        ],
        today: _today,
      );
      expect(s.flows, hasLength(1));
      expect(s.flows.fold<double>(0, (t, f) => t + f.amount), s.income);
    });

    test('coveredInvestmentIds is the year\'s flows and closings', () {
      final ids = TaxYearStatement.coveredInvestmentIds(
        fyStart: DateTime(2025, 4, 1),
        investments: [
          _inv('in'),
          _inv('out'),
          _inv('closed', status: InvestmentStatus.closed),
        ],
        cashFlows: [
          _cf('in', CashFlowType.income, 1, DateTime(2025, 4, 1)),
          _cf('out', CashFlowType.income, 1, DateTime(2019, 4, 1)),
          _cf('closed', CashFlowType.invest, 1, DateTime(2020, 1, 1)),
          _cf('closed', CashFlowType.returnFlow, 1, DateTime(2025, 6, 1)),
        ],
        today: _today,
      );
      expect(ids, {'in', 'closed'});
    });
  });
}
