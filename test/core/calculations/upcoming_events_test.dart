import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/upcoming_events.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

InvestmentEntity _inv(
  String id, {
  DateTime? maturity,
  DateTime? start,
  int? tenure,
  InvestmentStatus status = InvestmentStatus.open,
  bool archived = false,
}) => InvestmentEntity(
  id: id,
  name: 'Inv $id',
  type: InvestmentType.fixedDeposit,
  status: status,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  maturityDate: maturity,
  startDate: start,
  tenureMonths: tenure,
  isArchived: archived,
  currency: 'INR',
);

CashFlowEntity _flow(
  String id,
  String invId,
  DateTime date, {
  CashFlowType type = CashFlowType.income,
  double amount = 1250.5,
  String currency = 'INR',
}) => CashFlowEntity(
  id: id,
  investmentId: invId,
  type: type,
  amount: amount,
  currency: currency,
  date: date,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  final today = DateTime(2026, 12, 13);

  test('lists maturities and future payouts in date order', () {
    final events = UpcomingEvents.build(
      investments: [
        _inv('a', maturity: DateTime(2027, 3, 1)),
        _inv('b', maturity: DateTime(2026, 12, 20)),
      ],
      cashFlows: [_flow('f1', 'a', DateTime(2027, 1, 5))],
      today: today,
    );

    expect(events.upcoming.map((e) => '${e.kind.name}:${e.investmentId}'), [
      'maturity:b',
      'payout:a',
      'maturity:a',
    ]);
    final payout = events.upcoming[1];
    expect(payout.amount, 1250.5);
    expect(payout.currency, 'INR');
    expect(events.upcoming[0].amount, isNull);
  });

  test('a maturity today is upcoming, tomorrow is not yet overdue', () {
    final events = UpcomingEvents.build(
      investments: [_inv('a', maturity: DateTime(2026, 12, 13, 18))],
      cashFlows: const [],
      today: DateTime(2026, 12, 13, 1),
    );
    expect(events.upcoming, hasLength(1));
    expect(events.matured, isEmpty);
  });

  test('maturity derives from start date plus tenure when not set', () {
    final events = UpcomingEvents.build(
      investments: [_inv('a', start: DateTime(2026, 6, 13), tenure: 12)],
      cashFlows: const [],
      today: today,
    );
    expect(events.upcoming.single.date, DateTime(2027, 6, 13));
  });

  test('a matured but still open investment is listed apart, not upcoming', () {
    final events = UpcomingEvents.build(
      investments: [_inv('a', maturity: DateTime(2026, 12, 12))],
      cashFlows: const [],
      today: today,
    );
    expect(events.upcoming, isEmpty);
    expect(events.matured.single.investmentId, 'a');
  });

  test('closed, archived and date-less investments yield nothing', () {
    final events = UpcomingEvents.build(
      investments: [
        _inv(
          'closed',
          maturity: DateTime(2027, 1, 1),
          status: InvestmentStatus.closed,
        ),
        _inv('arch', maturity: DateTime(2027, 1, 1), archived: true),
        _inv('none'),
      ],
      cashFlows: [
        _flow('f1', 'closed', DateTime(2027, 1, 1)),
        _flow('f2', 'arch', DateTime(2027, 1, 1)),
        _flow('f3', 'gone', DateTime(2027, 1, 1)),
      ],
      today: today,
    );
    expect(events.upcoming, isEmpty);
    expect(events.matured, isEmpty);
  });

  test('only future INCOME and RETURN flows count as payouts', () {
    final events = UpcomingEvents.build(
      investments: [_inv('a')],
      cashFlows: [
        _flow('inv', 'a', DateTime(2027, 1, 1), type: CashFlowType.invest),
        _flow('fee', 'a', DateTime(2027, 1, 1), type: CashFlowType.fee),
        _flow('ret', 'a', DateTime(2027, 1, 2), type: CashFlowType.returnFlow),
        _flow('inc', 'a', DateTime(2027, 1, 3)),
        _flow('past', 'a', DateTime(2026, 12, 12)),
        _flow('today', 'a', DateTime(2026, 12, 13)),
      ],
      today: today,
    );
    // 'today' already counts in the returns, so it is not upcoming.
    expect(events.upcoming.map((e) => e.id), ['ret', 'inc']);
  });

  test('same-day payout sorts before its maturity; ties break by id', () {
    final events = UpcomingEvents.build(
      investments: [
        _inv('a', maturity: DateTime(2027, 1, 5)),
        _inv('x', maturity: DateTime(2026, 12, 1)),
        _inv('y', maturity: DateTime(2026, 12, 1)),
      ],
      cashFlows: [_flow('f', 'a', DateTime(2027, 1, 5))],
      today: today,
    );
    expect(events.upcoming.map((e) => e.id), ['f', 'a']);
    expect(events.matured.map((e) => e.id), ['x', 'y']);
  });

  test('horizon drops events beyond it; null keeps all', () {
    final investments = [_inv('a', maturity: DateTime(2027, 12, 13))];
    expect(
      UpcomingEvents.build(
        investments: investments,
        cashFlows: const [],
        today: today,
        horizonDays: 90,
      ).upcoming,
      isEmpty,
    );
    expect(
      UpcomingEvents.build(
        investments: investments,
        cashFlows: const [],
        today: today,
      ).upcoming,
      hasLength(1),
    );
  });

  test('next is the earliest upcoming event, or null', () {
    expect(
      UpcomingEvents.build(
        investments: const [],
        cashFlows: const [],
        today: today,
      ).next,
      isNull,
    );
    final e = UpcomingEvents.build(
      investments: [_inv('a', maturity: DateTime(2027, 3, 1))],
      cashFlows: [_flow('f', 'a', DateTime(2027, 1, 5))],
      today: today,
    );
    expect(e.next!.id, 'f');
  });
}
