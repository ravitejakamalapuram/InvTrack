// A renewed FD keeps one investment: a RETURN of what matured and an INVEST
// of what was renewed, both on the renewal day, which is the new start date.
// The estimate of its current value restarts there, from the renewed amount
// at the new rate. Before, it regrew the first deposit from its own start at
// the new rate and ignored what the bank actually paid at maturity.
//
// Expected values computed independently in Python (actual/365):
//   107,186 x (1 + 0.065/4)^(4 x 182/365) = 110,688.071805
//   112,186 x (1 + 0.065/4)^(4 x 182/365) = 115,851.436042
//   old result, 100,000 x (1 + 0.065/4)^(4 x 547/365) = 110,145.052023
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

final _today = DateTime(2027, 6, 13);
final _firstStart = DateTime(2025, 12, 13);
final _renewal = DateTime(2026, 12, 13);

InvestmentEntity _fd({
  double? currentValue,
  DateTime? currentValueDate,
  InvestmentType type = InvestmentType.fixedDeposit,
  DateTime? startDate,
  InterestPayoutMode payout = InterestPayoutMode.cumulative,
}) => InvestmentEntity(
  id: 'fd',
  name: 'fd',
  type: type,
  status: InvestmentStatus.open,
  createdAt: DateTime(2025),
  updatedAt: DateTime(2026),
  startDate: startDate,
  expectedRate: 6.5,
  tenureMonths: 12,
  maturityDate: DateTime(2027, 12, 13),
  compoundingFrequency: CompoundingFrequency.quarterly,
  interestPayoutMode: payout,
  currentValue: currentValue,
  currentValueDate: currentValueDate,
  currency: 'INR',
);

CashFlowEntity _flow(CashFlowType type, double amount, DateTime date) =>
    CashFlowEntity(
      id: '${type.name}-${date.toIso8601String()}-$amount',
      investmentId: 'fd',
      date: date,
      type: type,
      amount: amount,
      createdAt: date,
      currency: 'INR',
    );

double? _value(InvestmentEntity fd, List<CashFlowEntity> flows) =>
    CurrentValueCalculator.valuationOf(fd, flows, asOf: _today)?.amount;

void main() {
  group('estimate after a renewal', () {
    test(
      'a cumulative FD restarts from the renewed amount at the new rate',
      () {
        final flows = [
          _flow(CashFlowType.invest, 100000, _firstStart),
          _flow(CashFlowType.returnFlow, 107186, _renewal),
          _flow(CashFlowType.invest, 107186, _renewal),
        ];
        expect(
          _value(_fd(startDate: _renewal), flows),
          closeTo(110688.071805, 0.005),
        );
      },
    );

    test('money added at renewal grows with it', () {
      final flows = [
        _flow(CashFlowType.invest, 100000, _firstStart),
        _flow(CashFlowType.returnFlow, 107186, _renewal),
        _flow(CashFlowType.invest, 112186, _renewal),
      ];
      expect(
        _value(_fd(startDate: _renewal), flows),
        closeTo(115851.436042, 0.005),
      );
    });

    test('a payout FD keeps only the renewed principal outstanding', () {
      final flows = [
        _flow(CashFlowType.invest, 100000, _firstStart),
        _flow(CashFlowType.income, 1875, DateTime(2026, 3, 13)),
        _flow(CashFlowType.returnFlow, 101875, _renewal),
        _flow(CashFlowType.invest, 100000, _renewal),
      ];
      expect(
        _value(
          _fd(startDate: _renewal, payout: InterestPayoutMode.periodic),
          flows,
        ),
        100000.0,
      );
    });

    test('a same-day pair that is not on the start date changes nothing', () {
      // Recorded by hand before this feature, start date left as it was.
      final flows = [
        _flow(CashFlowType.invest, 100000, _firstStart),
        _flow(CashFlowType.returnFlow, 107186, _renewal),
        _flow(CashFlowType.invest, 107186, _renewal),
      ];
      expect(
        _value(_fd(startDate: _firstStart), flows),
        closeTo(110145.052023, 0.005),
      );
    });

    test('a start date with only an INVEST on it changes nothing', () {
      final flows = [_flow(CashFlowType.invest, 107186, _renewal)];
      expect(
        _value(_fd(startDate: _renewal), flows),
        closeTo(110688.071805, 0.005),
      );
    });

    test('a P2P refund on its start date is not a renewal', () {
      // INVEST 1,00,000 and a same-day RETURN of 10,000 (unallocated funds
      // refunded): 90,000 stays outstanding, as before.
      final flows = [
        _flow(CashFlowType.invest, 100000, _renewal),
        _flow(CashFlowType.returnFlow, 10000, _renewal),
      ];
      expect(
        _value(
          _fd(
            type: InvestmentType.p2pLending,
            startDate: _renewal,
            payout: InterestPayoutMode.periodic,
          ),
          flows,
        ),
        90000.0,
      );
    });

    group('values of the old term', () {
      final flows = [
        _flow(CashFlowType.invest, 100000, _firstStart),
        _flow(CashFlowType.returnFlow, 107186, _renewal),
        _flow(CashFlowType.invest, 107186, _renewal),
      ];
      InvestmentValuationSnapshot snapshot(DateTime on, double amount) =>
          InvestmentValuationSnapshot(
            id: 's-$amount',
            investmentId: 'fd',
            amount: amount,
            currency: 'INR',
            effectiveDate: on,
            kind: ValuationKind.carryingValue,
            provenance: ValuationProvenance.manual,
            createdAt: on,
            updatedAt: null, // still pending: counts as the newest
          );
      double? withSnapshots(List<InvestmentValuationSnapshot> list) =>
          CurrentValueCalculator.valuationOf(
            _fd(startDate: _renewal),
            flows,
            asOf: _today,
            snapshots: {'fd': list},
          )?.amount;

      test('a snapshot dated on the renewal day is of the old term', () {
        expect(
          withSnapshots([snapshot(_renewal, 107186)]),
          closeTo(110688.071805, 0.005),
        );
      });

      test('a snapshot before the renewal is of the old term', () {
        expect(
          withSnapshots([snapshot(DateTime(2026, 11, 13), 106500)]),
          closeTo(110688.071805, 0.005),
        );
      });

      test('a snapshot after the renewal is the user\'s value again', () {
        expect(
          withSnapshots([snapshot(DateTime(2027, 3, 1), 108000)]),
          108000.0,
        );
      });

      test('a manual value dated before the renewal is ignored', () {
        expect(
          _value(
            _fd(
              startDate: _renewal,
              currentValue: 107000,
              currentValueDate: DateTime(2026, 12, 1),
            ),
            flows,
          ),
          closeTo(110688.071805, 0.005),
        );
      });

      test('a manual value dated after the renewal is kept', () {
        expect(
          _value(
            _fd(
              startDate: _renewal,
              currentValue: 108000,
              currentValueDate: DateTime(2027, 3, 1),
            ),
            flows,
          ),
          108000.0,
        );
      });
    });

    test('a same-day correction on the original start date is no renewal', () {
      final flows = [
        _flow(CashFlowType.invest, 100000, _firstStart),
        _flow(CashFlowType.returnFlow, 10000, _firstStart),
      ];
      // 90,000 grown for 547 days at 6.5% quarterly.
      expect(
        _value(_fd(startDate: _firstStart), flows),
        closeTo(90000 * 1.1014505202, 0.5),
      );
    });
  });
}
