import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/data/repositories/firestore_investment_repository.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

CashFlowEntity _flow({required bool awaiting}) => CashFlowEntity(
  id: 'f',
  investmentId: 'inv',
  type: CashFlowType.income,
  amount: 500,
  currency: 'INR',
  date: DateTime(2027, 1, 9),
  createdAt: DateTime(2026, 12, 20),
  awaitingConfirmation: awaiting,
);

void main() {
  test('an awaiting payment is stored with the flag and read back', () {
    final map = FirestoreInvestmentRepository.cashFlowToFirestore(
      _flow(awaiting: true),
    );

    expect(map['awaitingConfirmation'], true);
    final back = FirestoreInvestmentRepository.cashFlowFromFirestore(
      map,
      'f',
      baseCurrency: 'INR',
    );
    expect(back.awaitingConfirmation, isTrue);
  });

  test('a confirmed payment stores no flag, so older app versions and old '
      'documents agree', () {
    final map = FirestoreInvestmentRepository.cashFlowToFirestore(
      _flow(awaiting: false),
    );

    expect(map.containsKey('awaitingConfirmation'), isFalse);
  });

  test('updating an awaiting payment to confirmed clears the stored flag', () {
    // update() keeps old keys, so the map must delete the field.
    final map = FirestoreInvestmentRepository.cashFlowToFirestore(
      _flow(awaiting: false),
      clearAwaitingFlag: true,
    );

    expect(map['awaitingConfirmation'], isA<FieldValue>());
  });

  test('a document without the field reads as confirmed', () {
    final back = FirestoreInvestmentRepository.cashFlowFromFirestore(
      {
        'investmentId': 'inv',
        'date': Timestamp.fromDate(DateTime(2026, 12, 1)),
        'type': 'INCOME',
        'amount': 100,
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
        'currency': 'INR',
      },
      'f',
      baseCurrency: 'INR',
    );

    expect(back.awaitingConfirmation, isFalse);
  });
}
