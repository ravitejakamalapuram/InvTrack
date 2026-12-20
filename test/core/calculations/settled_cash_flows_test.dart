import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

CashFlowEntity _flow(String id, DateTime date, {bool awaiting = false}) =>
    CashFlowEntity(
      id: id,
      investmentId: 'inv',
      type: CashFlowType.income,
      amount: 100,
      currency: 'INR',
      date: date,
      createdAt: DateTime(2026, 1, 1),
      awaitingConfirmation: awaiting,
    );

void main() {
  final today = DateTime(2026, 12, 8);

  test('keeps flows dated today or earlier and drops later ones', () {
    final flows = [
      _flow('past', DateTime(2026, 12, 7)),
      _flow('today', DateTime(2026, 12, 8)),
      _flow('tomorrow', DateTime(2026, 12, 9)),
      _flow('next-year', DateTime(2027, 6, 1)),
    ];

    expect(SettledCashFlows.upTo(flows, today).map((f) => f.id), [
      'past',
      'today',
    ]);
  });

  test('compares dates only, so a time of day on today still counts', () {
    final flows = [_flow('late-today', DateTime(2026, 12, 8, 23, 59))];

    expect(
      SettledCashFlows.upTo(flows, DateTime(2026, 12, 8, 0, 1)),
      hasLength(1),
    );
  });

  test('isUpcoming is true only for days after today', () {
    expect(
      SettledCashFlows.isUpcoming(_flow('a', DateTime(2026, 12, 9)), today),
      isTrue,
    );
    expect(
      SettledCashFlows.isUpcoming(_flow('b', DateTime(2026, 12, 8)), today),
      isFalse,
    );
  });

  test('a payment awaiting confirmation never counts, even when its day has '
      'passed', () {
    final flows = [
      _flow('confirmed-past', DateTime(2026, 12, 1)),
      _flow('awaiting-past', DateTime(2026, 12, 1), awaiting: true),
      _flow('awaiting-today', DateTime(2026, 12, 8), awaiting: true),
      _flow('awaiting-future', DateTime(2027, 1, 1), awaiting: true),
    ];

    expect(SettledCashFlows.upTo(flows, today).map((f) => f.id), [
      'confirmed-past',
    ]);
  });

  test('a stored payment without the field counts as confirmed', () {
    expect(
      _flow('legacy', DateTime(2026, 12, 1)).awaitingConfirmation,
      isFalse,
    );
  });
}
