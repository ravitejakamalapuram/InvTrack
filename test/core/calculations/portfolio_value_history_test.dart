// Portfolio value over time: the value at each month end, then today.
//
// Expected values were worked out by hand. The cumulative FD accrual
// (1,00,000 from 1 Jan 2026 at 7.3%, compounded yearly, actual/365) was
// checked in Python: 100000 * 1.073 ** (days / 365).
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/calculations/portfolio_value_history.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

import '../../features/investment/valuation/valuation_fixtures.dart';

final _today = DateTime(2026, 4, 20);

List<PortfolioValuePoint> _build(
  List<InvestmentEntity> investments,
  List<CashFlowEntity> flows, {
  Map<String, List<dynamic>> snapshots = const {},
  DateTime? asOf,
}) => PortfolioValueHistory.build(
  investments: investments,
  cashFlows: flows,
  asOf: asOf ?? _today,
  snapshots: {for (final e in snapshots.entries) e.key: e.value.cast()},
);

double? _inr(PortfolioValuePoint p) =>
    p.isComplete ? (p.totalsByCurrency['INR'] ?? 0) : null;

void main() {
  group('dates', () {
    test('month ends from the first month, then today', () {
      expect(
        PortfolioValueHistory.dates(
          from: DateTime(2026, 1, 15),
          asOf: DateTime(2026, 4, 20, 18, 30),
        ),
        [
          DateTime(2026, 1, 31),
          DateTime(2026, 2, 28),
          DateTime(2026, 3, 31),
          DateTime(2026, 4, 20),
        ],
      );
    });

    test('February of a leap year ends on the 29th; years roll over', () {
      expect(
        PortfolioValueHistory.dates(
          from: DateTime(2023, 12, 3),
          asOf: DateTime(2024, 3, 1),
        ),
        [
          DateTime(2023, 12, 31),
          DateTime(2024, 1, 31),
          DateTime(2024, 2, 29),
          DateTime(2024, 3, 1),
        ],
      );
    });

    test('a first date this month gives today alone', () {
      expect(
        PortfolioValueHistory.dates(from: DateTime(2026, 4, 2), asOf: _today),
        [_today],
      );
    });

    test('keeps at most maxMonths month ends, the latest ones', () {
      final d = PortfolioValueHistory.dates(
        from: DateTime(2000, 1, 1),
        asOf: _today,
      );
      expect(d, hasLength(PortfolioValueHistory.maxMonths + 1));
      expect(d.first, DateTime(2016, 4, 30));
      expect(d[d.length - 2], DateTime(2026, 3, 31));
    });
  });

  test('nothing ever held gives no points', () {
    expect(_build([testInvestment('i1')], const []), isEmpty);
  });

  test('outstanding principal of a loan, month by month', () {
    final p2p = testInvestment('i1', type: InvestmentType.p2pLending);
    final points = _build(
      [p2p],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 15)),
        testFlow('i1', CashFlowType.returnFlow, 40000, DateTime(2026, 3, 10)),
      ],
    );
    expect(points.map((p) => p.date), [
      DateTime(2026, 1, 31),
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 31),
      _today,
    ]);
    expect(points.map(_inr), [100000.0, 100000.0, 60000.0, 60000.0]);
    expect(points.every((p) => p.isEstimate), isTrue);
    expect(points.map((p) => p.isToday), [false, false, false, true]);
  });

  test('a cumulative FD accrues to each month end', () {
    final fd = testInvestment(
      'i1',
      type: InvestmentType.fixedDeposit,
      rate: 7.3,
    );
    final points = _build(
      [fd],
      [testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 1))],
    );
    final values = points.map((p) => p.totalsByCurrency['INR']!).toList();
    expect(values[0], closeTo(100580.79, 0.005));
    expect(values[1], closeTo(101125.91, 0.005));
    expect(values[2], closeTo(101732.87, 0.005));
    expect(values[3], closeTo(102126.39, 0.005));
  });

  group('a market value', () {
    final gold = testInvestment('i1');
    final buy = testFlow(
      'i1',
      CashFlowType.invest,
      50000,
      DateTime(2026, 1, 10),
    );

    test('is a gap before its first dated value, never zero or cost', () {
      final points = _build(
        [gold],
        [buy],
        snapshots: {
          'i1': [testSnapshot('s1', amount: 55000, date: DateTime(2026, 3, 5))],
        },
      );
      expect(points.map((p) => p.missingCount), [1, 1, 0, 0]);
      expect(points.map(_inr), [null, null, 55000.0, 55000.0]);
      expect(points[2].isEstimate, isFalse);
    });

    test('a later dated value is not used for earlier months', () {
      final points = _build(
        [gold],
        [buy],
        snapshots: {
          'i1': [
            testSnapshot('s1', amount: 52000, date: DateTime(2026, 2, 1)),
            testSnapshot('s2', amount: 58000, date: DateTime(2026, 4, 1)),
          ],
        },
      );
      expect(points.map(_inr), [null, 52000.0, 52000.0, 58000.0]);
    });

    test('months between two values keep the earlier one, as the app '
        'writes them (#1286 review)', () {
      // The app copies the latest snapshot into the current-value pair in
      // the same batch, so the investment is written with that snapshot.
      final written = DateTime.utc(2026, 4, 1, 10);
      final mirrored = testInvestment(
        'i1',
        compatValue: 58000,
        compatDate: DateTime(2026, 4, 1),
        updatedAt: written,
      );
      final points = _build(
        [mirrored],
        [buy],
        snapshots: {
          'i1': [
            testSnapshot(
              's1',
              amount: 52000,
              date: DateTime(2026, 2, 1),
              kind: ValuationKind.marketValue,
              updatedAt: DateTime.utc(2026, 2, 1, 10),
            ),
            testSnapshot(
              's2',
              amount: 58000,
              date: DateTime(2026, 4, 1),
              kind: ValuationKind.marketValue,
              updatedAt: written,
            ),
          ],
        },
      );
      expect(points.map(_inr), [null, 52000.0, 52000.0, 58000.0]);
    });

    test('the current-value pair counts only from its own date', () {
      final legacy = testInvestment(
        'i1',
        compatValue: 55000,
        compatDate: DateTime(2026, 3, 5),
      );
      final points = _build([legacy], [buy]);
      expect(points.map(_inr), [null, null, 55000.0, 55000.0]);
    });

    test('a buy after the value leaves a gap until a newer value', () {
      // A market value cannot be moved by cash flows (#941).
      final points = _build(
        [gold],
        [
          buy,
          testFlow('i1', CashFlowType.invest, 10000, DateTime(2026, 3, 20)),
        ],
        snapshots: {
          'i1': [
            testSnapshot(
              's1',
              amount: 52000,
              date: DateTime(2026, 2, 1),
              kind: ValuationKind.marketValue,
            ),
          ],
        },
      );
      expect(points.map(_inr), [null, 52000.0, null, null]);
    });
  });

  test('a closed investment counts until it closes, then holds nothing', () {
    final closed = InvestmentEntity(
      id: 'i1',
      name: 'i1',
      type: InvestmentType.p2pLending,
      status: InvestmentStatus.closed,
      createdAt: DateTime(2024),
      updatedAt: DateTime.utc(2026, 1, 1),
      closedAt: DateTime(2026, 3, 10),
      currency: 'INR',
    );
    final points = _build(
      [closed],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 15)),
        testFlow('i1', CashFlowType.returnFlow, 108000, DateTime(2026, 3, 10)),
      ],
    );
    expect(points.map(_inr), [100000.0, 100000.0, 0.0, 0.0]);
    expect(points.map((p) => p.heldCount), [1, 1, 0, 0]);
    expect(points[2].isComplete, isTrue);
  });

  test('a closed investment with no close date closes on its last flow', () {
    final closed = testInvestment(
      'i1',
      type: InvestmentType.p2pLending,
      status: InvestmentStatus.closed,
    );
    final points = _build(
      [closed],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 15)),
        testFlow('i1', CashFlowType.returnFlow, 108000, DateTime(2026, 2, 28)),
      ],
    );
    expect(points.map((p) => p.heldCount), [1, 0, 0, 0]);
  });

  test('a sale is not guessed: held until the day it was marked closed', () {
    final closed = InvestmentEntity(
      id: 'i1',
      name: 'i1',
      type: InvestmentType.gold,
      status: InvestmentStatus.closed,
      createdAt: DateTime(2024),
      updatedAt: DateTime.utc(2026, 4, 15),
      closedAt: DateTime(2026, 4, 15),
      currency: 'INR',
    );
    final points = _build(
      [closed],
      [
        testFlow('i1', CashFlowType.invest, 50000, DateTime(2026, 1, 10)),
        testFlow('i1', CashFlowType.returnFlow, 56000, DateTime(2026, 2, 10)),
      ],
    );
    // Held, with no value (a gap), until the day it was closed.
    expect(points.map((p) => p.heldCount), [1, 1, 1, 0]);
    expect(points.map(_inr), [null, null, null, 0.0]);
  });

  test('a written-off loan is held until it was closed (#1286 review)', () {
    final closed = InvestmentEntity(
      id: 'i1',
      name: 'i1',
      type: InvestmentType.p2pLending,
      status: InvestmentStatus.closed,
      createdAt: DateTime(2024),
      updatedAt: DateTime.utc(2026, 4, 15),
      closedAt: DateTime(2026, 4, 15),
      currency: 'INR',
    );
    final points = _build(
      [closed],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 15)),
        testFlow('i1', CashFlowType.income, 1000, DateTime(2026, 2, 15)),
      ],
    );
    expect(points.map((p) => p.heldCount), [1, 1, 1, 0]);
    expect(points.map(_inr), [100000.0, 100000.0, 100000.0, 0.0]);
  });

  InvestmentEntity closedOn(String id, InvestmentType type, DateTime day) =>
      InvestmentEntity(
        id: id,
        name: id,
        type: type,
        status: InvestmentStatus.closed,
        createdAt: DateTime(2024),
        updatedAt: DateTime.utc(2026, 4, 15),
        closedAt: day,
        currency: 'INR',
      );

  test('a part-repaid loan written off is held until it closed', () {
    final points = _build(
      [closedOn('i1', InvestmentType.p2pLending, DateTime(2026, 4, 15))],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2025, 12, 5)),
        testFlow('i1', CashFlowType.returnFlow, 10000, DateTime(2026, 1, 5)),
      ],
    );
    expect(points.map(_inr), [100000.0, 90000.0, 90000.0, 90000.0, 0.0]);
    expect(points.map((p) => p.heldCount), [1, 1, 1, 1, 0]);
  });

  test('a rollover on one day is not a sale', () {
    final points = _build(
      [closedOn('i1', InvestmentType.p2pLending, DateTime(2026, 4, 15))],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 10)),
        testFlow('i1', CashFlowType.returnFlow, 100000, DateTime(2026, 2, 10)),
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 2, 10)),
      ],
    );
    expect(points.map(_inr), [100000.0, 100000.0, 100000.0, 0.0]);
  });

  test('a market holding sold at a loss is held until the day it was '
      'closed (the sale day is not guessed)', () {
    final points = _build(
      [closedOn('i1', InvestmentType.stocks, DateTime(2026, 4, 15))],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 10)),
        testFlow('i1', CashFlowType.returnFlow, 80000, DateTime(2026, 2, 10)),
      ],
    );
    expect(points.map((p) => p.heldCount), [1, 1, 1, 0]);
  });

  test('a market holding rolled over on one day is not sold', () {
    final points = _build(
      [closedOn('i1', InvestmentType.stocks, DateTime(2026, 4, 15))],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 10)),
        testFlow('i1', CashFlowType.returnFlow, 100000, DateTime(2026, 2, 10)),
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 2, 10)),
      ],
    );
    expect(points.map((p) => p.heldCount), [1, 1, 1, 0]);
  });

  test('a loan repaid in full is held until the day it was closed', () {
    final points = _build(
      [closedOn('i1', InvestmentType.p2pLending, DateTime(2026, 4, 15))],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 10)),
        testFlow('i1', CashFlowType.returnFlow, 100000, DateTime(2026, 2, 10)),
        testFlow('i1', CashFlowType.income, 5000, DateTime(2026, 3, 1)),
      ],
    );
    expect(points.map((p) => p.heldCount), [1, 1, 1, 0]);
  });

  test('principal in two currencies: held until the day it was closed', () {
    final points = _build(
      [closedOn('i1', InvestmentType.p2pLending, DateTime(2026, 4, 15))],
      [
        testFlow(
          'i1',
          CashFlowType.invest,
          1000,
          DateTime(2026, 1, 10),
          currency: 'USD',
        ),
        testFlow('i1', CashFlowType.returnFlow, 2000, DateTime(2026, 2, 10)),
      ],
    );
    // Held (with no value: its principal is in two currencies) until the
    // day it was closed, never read as repaid from raw amounts.
    expect(points.map((p) => p.heldCount), [1, 1, 1, 0]);
  });

  test('a part-repaid loan tracked from a baseline is held until it closed '
      '(CodeRabbit on #1286)', () {
    // As the app writes it: the pair mirrors the snapshot, in one batch.
    final loan = InvestmentEntity(
      id: 'i1',
      name: 'i1',
      type: InvestmentType.p2pLending,
      status: InvestmentStatus.closed,
      createdAt: DateTime(2024),
      updatedAt: DateTime.utc(2026, 1, 1),
      closedAt: DateTime(2026, 4, 15),
      currency: 'INR',
      currentValue: 100000,
      currentValueDate: DateTime(2026, 1, 1),
    );
    final points = _build(
      [loan],
      [testFlow('i1', CashFlowType.returnFlow, 10000, DateTime(2026, 2, 10))],
      snapshots: {
        'i1': [
          testSnapshot(
            'base',
            amount: 100000,
            date: DateTime(2026, 1, 1),
            provenance: ValuationProvenance.openingBaseline,
          ),
        ],
      },
    );
    // A carrying value rolls forward: 1,00,000 less the 10,000 repaid.
    expect(points.map(_inr), [100000.0, 90000.0, 90000.0, 0.0]);
    expect(points.map((p) => p.heldCount), [1, 1, 1, 0]);
  });

  test('archived investments are left out (money rule 9)', () {
    final archived = testInvestment(
      'i1',
      type: InvestmentType.p2pLending,
      isArchived: true,
    );
    expect(
      _build(
        [archived],
        [testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 1, 15))],
      ),
      isEmpty,
    );
  });

  test('cash flows dated after today are not counted', () {
    final p2p = testInvestment('i1', type: InvestmentType.p2pLending);
    final points = _build(
      [p2p],
      [
        testFlow('i1', CashFlowType.invest, 100000, DateTime(2026, 3, 15)),
        testFlow('i1', CashFlowType.invest, 50000, DateTime(2026, 5, 1)),
      ],
    );
    expect(points.map(_inr), [100000.0, 100000.0]);
  });

  test('one missing investment makes the month a gap for the whole total', () {
    final p2p = testInvestment('p', type: InvestmentType.p2pLending);
    final gold = testInvestment('g');
    final points = _build(
      [p2p, gold],
      [
        testFlow('p', CashFlowType.invest, 100000, DateTime(2026, 1, 15)),
        testFlow('g', CashFlowType.invest, 50000, DateTime(2026, 2, 10)),
      ],
      snapshots: {
        'g': [
          testSnapshot(
            's1',
            investmentId: 'g',
            amount: 55000,
            date: DateTime(2026, 3, 31),
          ),
        ],
      },
    );
    expect(points.map((p) => p.missingCount), [0, 1, 0, 0]);
    expect(points.map(_inr), [100000.0, null, 155000.0, 155000.0]);
  });

  test('currencies are kept apart, never summed', () {
    final inr = testInvestment('a', type: InvestmentType.p2pLending);
    final usd = testInvestment(
      'b',
      type: InvestmentType.p2pLending,
      currency: 'USD',
    );
    final points = _build(
      [inr, usd],
      [
        testFlow('a', CashFlowType.invest, 100000, DateTime(2026, 3, 15)),
        testFlow(
          'b',
          CashFlowType.invest,
          1200,
          DateTime(2026, 3, 20),
          currency: 'USD',
        ),
      ],
    );
    expect(points.last.totalsByCurrency, {'INR': 100000.0, 'USD': 1200.0});
  });

  test('today matches the current value the Overview uses', () {
    final p2p = testInvestment('p', type: InvestmentType.p2pLending);
    final gold = testInvestment('g');
    final flows = [
      testFlow('p', CashFlowType.invest, 100000, DateTime(2026, 1, 15)),
      testFlow('p', CashFlowType.returnFlow, 30000, DateTime(2026, 4, 1)),
      testFlow('g', CashFlowType.invest, 50000, DateTime(2026, 2, 10)),
    ];
    final snapshots = {
      'g': [
        testSnapshot(
          's1',
          investmentId: 'g',
          amount: 61000,
          date: DateTime(2026, 4, 2),
        ),
      ],
    };
    final points = PortfolioValueHistory.build(
      investments: [p2p, gold],
      cashFlows: flows,
      asOf: _today,
      snapshots: snapshots,
    );
    final terminal = CurrentValueCalculator.terminalValues(
      investments: [p2p, gold],
      cashFlows: flows,
      asOf: _today,
      snapshots: snapshots,
    );
    final current = terminal.flows.fold<double>(0, (s, cf) => s + cf.amount);
    expect(terminal.missingValueCount, 0);
    expect(current, 131000.0);
    expect(points.last.totalsByCurrency['INR'], current);
  });
}
