import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/home_widget/domain/home_widget_snapshot.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

InvestmentEntity _inv(
  String id, {
  double? value = 100000,
  String currency = 'INR',
  DateTime? maturity,
  InvestmentStatus status = InvestmentStatus.open,
  bool archived = false,
}) => InvestmentEntity(
  id: id,
  name: 'Inv $id',
  type: InvestmentType.gold,
  status: status,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  maturityDate: maturity,
  isArchived: archived,
  currency: currency,
  currentValue: value,
  currentValueDate: value == null ? null : DateTime(2026, 12, 1),
);

CashFlowEntity _payout(String inv, DateTime date) => CashFlowEntity(
  id: 'f-$inv',
  investmentId: inv,
  type: CashFlowType.income,
  amount: 999,
  currency: 'INR',
  date: date,
  createdAt: DateTime(2026, 1, 1),
);

HomeWidgetSnapshot _build({
  bool signedIn = true,
  bool privacy = false,
  List<InvestmentEntity> investments = const [],
  List<CashFlowEntity> flows = const [],
}) => HomeWidgetSnapshot.build(
  signedIn: signedIn,
  privacyMode: privacy,
  investments: investments,
  cashFlows: [
    // A value is read only for an investment that has cash flows.
    for (final i in investments)
      CashFlowEntity(
        id: 'buy-${i.id}',
        investmentId: i.id,
        type: CashFlowType.invest,
        amount: 1,
        currency: i.currency,
        date: DateTime(2026, 1, 5),
        createdAt: DateTime(2026, 1, 5),
      ),
    ...flows,
  ],
  snapshots: const [],
  baseCurrency: 'INR',
  locale: 'en_IN',
  today: DateTime(2026, 12, 13),
);

void main() {
  test('sums current values in the base currency', () {
    final s = _build(
      investments: [_inv('a', value: 1000000), _inv('b', value: 245300)],
    );
    expect(s.state, HomeWidgetState.ready);
    expect(s.netWorth, '₹12.45 L');
    expect(s.upcoming, isEmpty);
  });

  test('an open investment without a value shows no figure, not a partial', () {
    final s = _build(investments: [_inv('a'), _inv('b', value: null)]);
    expect(s.state, HomeWidgetState.ready);
    expect(s.netWorth, isNull);
  });

  test('a value in another currency is never shown under the base symbol', () {
    final s = _build(
      investments: [
        _inv('a'),
        _inv('b', currency: 'USD'),
      ],
    );
    expect(s.netWorth, isNull);
  });

  test('closed and archived investments are left out', () {
    final s = _build(
      investments: [
        _inv('a', value: 500),
        _inv('b', value: 900, archived: true),
        _inv('c', value: 700, status: InvestmentStatus.closed),
      ],
    );
    expect(s.netWorth, '₹500');
  });

  test('upcoming lists the coming events: names and dates, no amount', () {
    final s = _build(
      investments: [
        _inv('a', maturity: DateTime(2027, 3, 1)),
        _inv('b'),
        _inv('c', maturity: DateTime(2026, 12, 20)),
        _inv('d', maturity: DateTime(2027, 6, 1)),
      ],
      flows: [_payout('b', DateTime(2027, 1, 14))],
    );
    expect(s.upcoming.map((e) => '${e.name} ${e.isoDate}'), [
      'Inv c 2026-12-20',
      'Inv b 2027-01-14',
      'Inv a 2027-03-01',
      'Inv d 2027-06-01',
    ]);
    expect(s.toMap(), {
      'state': 'ready',
      'netWorth': '₹4 L',
      'name1': 'Inv c',
      'date1': '2026-12-20',
      'name2': 'Inv b',
      'date2': '2027-01-14',
      'name3': 'Inv a',
      'date3': '2027-03-01',
      'name4': 'Inv d',
      'date4': '2027-06-01',
      'maturities': '2026-12-20,2027-03-01,2027-06-01',
    });
    expect(s.toMap().values.join(), isNot(contains('999')));
  });

  test('counts investments awaiting a value and matured ones still open', () {
    final s = _build(
      investments: [
        _inv('a'),
        _inv('b', value: null),
        _inv('c', value: null),
        _inv('d', maturity: DateTime(2026, 12, 1)),
        _inv('e', value: null, archived: true),
      ],
    );
    expect(s.awaitingValue, 2);
    expect(s.maturedOpen, 1);
    expect(s.toMap()['awaiting'], '2');
    expect(s.toMap()['matured'], '1');
  });

  test('no counts are sent when there is nothing to attend to', () {
    final s = _build(investments: [_inv('a')]);
    expect(s.toMap().keys, ['state', 'netWorth']);
  });

  test('a future-dated return does not reduce the net worth', () {
    final s = _build(
      investments: [_inv('a', value: 100000)],
      flows: [
        CashFlowEntity(
          id: 'future-return',
          investmentId: 'a',
          type: CashFlowType.returnFlow,
          amount: 30000,
          currency: 'INR',
          date: DateTime(2026, 12, 20),
          createdAt: DateTime(2026, 1, 1),
        ),
      ],
    );
    expect(s.netWorth, '₹1 L');
  });

  test('keeps enough events for the phone to skip ones that have passed', () {
    final s = _build(
      investments: [
        for (var d = 1; d <= 12; d++)
          _inv('i$d', maturity: DateTime(2026, 12, 13 + d)),
      ],
    );
    expect(s.upcoming.length, HomeWidgetSnapshot.maxStored);
    expect(s.toMap().containsKey('name${HomeWidgetSnapshot.maxStored}'), true);
  });

  test('sends future maturity dates so the phone can count matured ones', () {
    final s = _build(
      investments: [
        _inv('a', maturity: DateTime(2026, 12, 14)),
        _inv('b', maturity: DateTime(2027, 2, 1)),
        _inv('c'),
      ],
      flows: [_payout('c', DateTime(2027, 1, 1))],
    );
    expect(s.toMap()['maturities'], '2026-12-14,2027-02-01');
  });

  test('sends every future maturity date, however many there are', () {
    final s = _build(
      investments: [
        for (var d = 1; d <= 25; d++)
          _inv('m$d', maturity: DateTime(2026, 12, 13).add(Duration(days: d))),
      ],
    );
    expect(s.toMap()['maturities']!.split(',').length, 25);
  });

  test('unavailable carries nothing', () {
    expect(HomeWidgetSnapshot.unavailable.toMap(), {'state': 'unavailable'});
  });

  test('privacy mode carries no amount and no name at all', () {
    final s = _build(
      privacy: true,
      investments: [_inv('a', maturity: DateTime(2027, 3, 1))],
    );
    expect(s.state, HomeWidgetState.hidden);
    expect(s.netWorth, isNull);
    expect(s.upcoming, isEmpty);
    expect(s.toMap(), {'state': 'hidden'});
  });

  test('signed out carries nothing, and wins over privacy mode', () {
    final s = _build(signedIn: false, privacy: true, investments: [_inv('a')]);
    expect(s.state, HomeWidgetState.signedOut);
    expect(s.toMap(), {'state': 'signedOut'});
  });
}
