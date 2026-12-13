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
  today: DateTime(2026, 12, 13),
);

void main() {
  test('sums current values in the base currency', () {
    final s = _build(
      investments: [_inv('a', value: 1000000), _inv('b', value: 245300)],
    );
    expect(s.state, HomeWidgetState.ready);
    expect(s.netWorth, '₹12,45,300');
    expect(s.next, isNull);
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

  test('next is the earliest upcoming event: name and date, no amount', () {
    final s = _build(
      investments: [
        _inv('a', maturity: DateTime(2027, 3, 1)),
        _inv('b'),
      ],
      flows: [_payout('b', DateTime(2027, 1, 14))],
    );
    expect(s.next, 'Inv b · 14 Jan');
    expect(s.toMap().values.join(), isNot(contains('999')));
  });

  test('privacy mode carries no amount and no name at all', () {
    final s = _build(
      privacy: true,
      investments: [_inv('a', maturity: DateTime(2027, 3, 1))],
    );
    expect(s.state, HomeWidgetState.hidden);
    expect(s.netWorth, isNull);
    expect(s.next, isNull);
    expect(s.toMap(), {'state': 'hidden'});
  });

  test('signed out carries nothing, and wins over privacy mode', () {
    final s = _build(signedIn: false, privacy: true, investments: [_inv('a')]);
    expect(s.state, HomeWidgetState.signedOut);
    expect(s.toMap(), {'state': 'signedOut'});
  });
}
