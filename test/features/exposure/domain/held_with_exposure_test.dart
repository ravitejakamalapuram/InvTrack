import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/exposure/domain/held_with_exposure.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';

InvestmentEntity inv(
  String id, {
  String? platform,
  InvestmentType type = InvestmentType.fixedDeposit,
  InvestmentStatus status = InvestmentStatus.open,
  bool archived = false,
  String currency = 'INR',
  String? name,
}) => InvestmentEntity(
  id: id,
  name: name ?? id,
  type: type,
  status: status,
  isArchived: archived,
  createdAt: DateTime(2024, 1, 1),
  updatedAt: DateTime(2024, 1, 1),
  platform: platform,
  currency: currency,
);

void main() {
  group('HeldWithExposureBuilder', () {
    test(
      'flags INR fixed deposits above ₹5 lakh at one bank, to the paisa',
      () {
        final e = HeldWithExposureBuilder.build(
          investments: [
            inv('a', platform: 'HDFC Bank'),
            inv('b', platform: 'HDFC Bank'),
            inv('c', platform: 'SBI'),
          ],
          valuesInBase: {'a': 410000, 'b': 230210.55, 'c': 500000},
          coverInBase: dicgcCoverInr,
        );

        final hdfc = e.groups.first;
        expect(hdfc.name, 'HDFC Bank');
        expect(hdfc.total, 640210.55);
        expect(hdfc.insuredDepositTotal, 640210.55);
        expect(hdfc.amountAboveCover, 140210.55);
        // Exactly ₹5 lakh is fully covered.
        final sbi = e.groups[1];
        expect(sbi.total, 500000);
        expect(sbi.isAboveCover, isFalse);
        expect(e.aboveCover.map((g) => g.name), ['HDFC Bank']);
        expect(e.total, 1140210.55);
        expect(hdfc.share, closeTo(640210.55 / 1140210.55, 1e-12));
      },
    );

    test('only INR fixed deposits count toward the cover', () {
      final e = HeldWithExposureBuilder.build(
        investments: [
          inv('fd', platform: 'Axis'),
          inv('bond', platform: 'Axis', type: InvestmentType.bonds),
          inv('p2p', platform: 'Axis', type: InvestmentType.p2pLending),
          inv('usd', platform: 'Axis', currency: 'USD'),
        ],
        valuesInBase: {
          'fd': 300000,
          'bond': 400000,
          'p2p': 400000,
          'usd': 400000,
        },
        coverInBase: dicgcCoverInr,
      );

      final axis = e.groups.single;
      expect(axis.total, 1500000);
      expect(axis.insuredDepositTotal, 300000);
      expect(axis.isAboveCover, isFalse);
    });

    test('compares with the cover converted to the base currency', () {
      // Base USD at ₹83.25 = 1 USD: ₹5 lakh is 6006.006006 USD.
      final e = HeldWithExposureBuilder.build(
        investments: [inv('a', platform: 'ICICI')],
        valuesInBase: {'a': 6100},
        coverInBase: 500000 / 83.25,
      );
      expect(e.groups.single.amountAboveCover, 93.99);
    });

    test('skips the check when the cover has no rate', () {
      final e = HeldWithExposureBuilder.build(
        investments: [inv('a', platform: 'ICICI')],
        valuesInBase: {'a': 900000},
        coverInBase: null,
      );
      expect(e.insuranceChecked, isFalse);
      expect(e.groups.single.isAboveCover, isFalse);
    });

    test(
      'groups names regardless of case and spaces, using the commonest spelling',
      () {
        final e = HeldWithExposureBuilder.build(
          investments: [
            inv('a', platform: 'hdfc bank '),
            inv('b', platform: 'HDFC  Bank'),
            inv('c', platform: ' HDFC Bank'),
            inv('d', platform: 'HDFC'),
          ],
          valuesInBase: {'a': 1, 'b': 1, 'c': 1, 'd': 1},
          coverInBase: dicgcCoverInr,
        );
        expect(e.groups.map((g) => g.name), ['HDFC Bank', 'HDFC']);
        expect(e.groups.first.holdings, hasLength(3));
      },
    );

    test(
      'investments with no platform go last, unnamed, and are never flagged',
      () {
        final e = HeldWithExposureBuilder.build(
          investments: [
            inv('a'),
            inv('b', platform: '   '),
            inv('c', platform: 'Small Bank'),
          ],
          valuesInBase: {'a': 600000, 'b': 600000, 'c': 10},
          coverInBase: dicgcCoverInr,
        );
        expect(e.groups.map((g) => g.name), ['Small Bank', null]);
        expect(e.groups.last.total, 1200000);
        expect(e.groups.last.isAboveCover, isFalse);
        expect(e.hasNamedGroup, isTrue);
      },
    );

    test('a missing value is not counted as 0 and is listed last', () {
      final e = HeldWithExposureBuilder.build(
        investments: [
          inv('none', platform: 'SBI', name: 'Aaa'),
          inv('some', platform: 'SBI', name: 'Zzz'),
        ],
        valuesInBase: {'some': 1000},
        coverInBase: dicgcCoverInr,
      );
      final sbi = e.groups.single;
      expect(sbi.total, 1000);
      expect(sbi.missingValueCount, 1);
      expect(sbi.holdings.map((h) => h.value), [1000, null]);
      expect(sbi.share, 1.0);
    });

    test('leaves out closed and archived investments (money rule 9)', () {
      final e = HeldWithExposureBuilder.build(
        investments: [
          inv('open', platform: 'SBI'),
          inv('closed', platform: 'SBI', status: InvestmentStatus.closed),
          inv('archived', platform: 'SBI', archived: true),
        ],
        valuesInBase: {'open': 1, 'closed': 900000, 'archived': 900000},
        coverInBase: dicgcCoverInr,
      );
      expect(e.groups.single.holdings.map((h) => h.investment.id), ['open']);
      expect(e.total, 1);
    });

    test('nothing open gives no groups and a zero share, never NaN', () {
      final e = HeldWithExposureBuilder.build(
        investments: [inv('a', platform: 'SBI')],
        valuesInBase: const {},
        coverInBase: dicgcCoverInr,
      );
      expect(e.groups.single.share, 0);
      expect(
        HeldWithExposureBuilder.build(
          investments: const [],
          valuesInBase: const {},
          coverInBase: dicgcCoverInr,
        ).groups,
        isEmpty,
      );
    });

    test('groups sort by total, largest first, ties by name', () {
      final e = HeldWithExposureBuilder.build(
        investments: [
          inv('a', platform: 'B'),
          inv('b', platform: 'A'),
          inv('c', platform: 'C'),
        ],
        valuesInBase: {'a': 5, 'b': 5, 'c': 9},
        coverInBase: dicgcCoverInr,
      );
      expect(e.groups.map((g) => g.name), ['C', 'A', 'B']);
    });
  });
}
