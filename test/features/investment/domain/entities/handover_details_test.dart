import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/data/repositories/firestore_investment_repository.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/settings/data/services/investment_backup_json.dart';

InvestmentEntity _inv({HandoverDetails? handover}) => InvestmentEntity(
  id: 'a',
  name: 'FD',
  type: InvestmentType.fixedDeposit,
  status: InvestmentStatus.open,
  createdAt: DateTime(2024),
  updatedAt: DateTime(2024),
  currency: 'INR',
  handover: handover,
);

void main() {
  group('last4', () {
    test('keeps only the last 4 letters or digits', () {
      expect(HandoverDetails.last4('1234 5678 9012'), '9012');
      expect(HandoverDetails.last4('AB-12/3x'), '123x');
      expect(HandoverDetails.last4('12'), '12');
      expect(HandoverDetails.last4(' - '), isNull);
      expect(HandoverDetails.last4(null), isNull);
    });
  });

  test('fromInput trims, drops blanks and caps length', () {
    final d = HandoverDetails.fromInput(
      nominee: '  Meera ',
      accountNumber: '000111222333',
      papersLocation: '   ',
      contact: 'x' * 300,
    );
    expect(d.nominee, 'Meera');
    expect(d.accountLast4, '2333');
    expect(d.papersLocation, isNull);
    expect(d.contact!.length, HandoverDetails.maxTextLength);
    expect(HandoverDetails.fromInput().isEmpty, isTrue);
  });

  test('the length cap never splits an emoji', () {
    final d = HandoverDetails.fromInput(papersLocation: '🔐' * 250);
    expect(d.papersLocation, '🔐' * HandoverDetails.maxTextLength);
  });

  test('fromMap ignores wrong types and never keeps a full number', () {
    final d = HandoverDetails.fromMap({
      HandoverDetails.nomineeKey: 42,
      HandoverDetails.accountLast4Key: '9876543210',
      HandoverDetails.papersKey: 'Locker',
    })!;
    expect(d.nominee, isNull);
    expect(d.accountLast4, '3210');
    expect(d.papersLocation, 'Locker');
    expect(HandoverDetails.fromMap({'other': 'x'}), isNull);
  });

  group('Firestore mapping', () {
    test('an edit without details writes no handover field', () {
      final map = FirestoreInvestmentRepository.investmentToFirestore(_inv());
      expect(map.keys.where((k) => k.startsWith('handover')), isEmpty);
    });

    test('an entity with details writes all four fields', () {
      final map = FirestoreInvestmentRepository.investmentToFirestore(
        _inv(
          handover: const HandoverDetails(nominee: 'Meera', accountLast4: '12'),
        ),
      );
      expect(map[HandoverDetails.nomineeKey], 'Meera');
      expect(map[HandoverDetails.accountLast4Key], '12');
      expect(map.containsKey(HandoverDetails.papersKey), isTrue);
      expect(map[HandoverDetails.papersKey], isNull);
    });
  });

  group('backup JSON', () {
    test('round-trips handover details', () {
      const details = HandoverDetails(
        nominee: 'Meera',
        accountLast4: '9012',
        papersLocation: 'Blue file',
        contact: 'Branch manager',
      );
      final json = investmentToBackupJson(_inv(handover: details));
      expect(investmentFromBackupJson(json)!.handover, details);
    });

    test('no details, no keys', () {
      final json = investmentToBackupJson(_inv());
      expect(json.keys.where((k) => k.startsWith('handover')), isEmpty);
      expect(investmentFromBackupJson(json)!.handover, isNull);
    });
  });

  test('withHandover clears with empty details and keeps the rest', () {
    final inv = _inv(handover: const HandoverDetails(nominee: 'M'));
    final cleared = inv.withHandover(HandoverDetails.fromInput());
    expect(cleared.handover, isNull);
    expect(cleared.name, inv.name);
    expect(cleared.currency, inv.currency);
  });
}
