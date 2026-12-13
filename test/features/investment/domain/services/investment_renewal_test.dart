import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/error/app_exception.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/investment/domain/services/investment_renewal.dart';

final _now = DateTime(2026, 12, 20, 18, 30);

InvestmentEntity _fd({
  InvestmentType type = InvestmentType.fixedDeposit,
  InvestmentStatus status = InvestmentStatus.open,
  bool isArchived = false,
  DateTime? maturityDate,
  bool noMaturity = false,
  String currency = 'INR',
  bool currencyAssumed = false,
}) => InvestmentEntity(
  id: 'fd-1',
  name: 'SBI FD',
  type: type,
  status: status,
  isArchived: isArchived,
  createdAt: DateTime(2025, 12, 13),
  updatedAt: DateTime(2025, 12, 13),
  startDate: DateTime(2025, 12, 13),
  expectedRate: 7,
  tenureMonths: 12,
  maturityDate: noMaturity ? null : (maturityDate ?? DateTime(2026, 12, 13)),
  compoundingFrequency: CompoundingFrequency.quarterly,
  interestPayoutMode: InterestPayoutMode.cumulative,
  autoRenewal: false,
  platform: 'SBI',
  currency: currency,
  currencyAssumed: currencyAssumed,
  currentValue: 107000,
  currentValueDate: DateTime(2026, 12, 1),
);

InvestmentRenewal _plan(
  InvestmentEntity fd, {
  double maturityAmount = 107186,
  double renewedAmount = 107186,
  double ratePercent = 6.5,
  int tenureMonths = 12,
  String? note,
}) {
  var n = 0;
  return InvestmentRenewal.plan(
    investment: fd,
    maturityAmount: maturityAmount,
    renewedAmount: renewedAmount,
    ratePercent: ratePercent,
    tenureMonths: tenureMonths,
    now: _now,
    newId: () => 'id-${n++}',
    note: note,
  );
}

void main() {
  group('canRenew', () {
    final today = DateTime(2026, 12, 13);

    test('an open FD on its maturity day can be renewed', () {
      expect(InvestmentRenewal.canRenew(_fd(), today: today), isTrue);
    });

    test('not the day before maturity', () {
      expect(
        InvestmentRenewal.canRenew(_fd(), today: DateTime(2026, 12, 12)),
        isFalse,
      );
    });

    test('a maturity time of day does not move the day', () {
      expect(
        InvestmentRenewal.canRenew(
          _fd(maturityDate: DateTime(2026, 12, 13, 23, 59)),
          today: DateTime(2026, 12, 13, 0, 1),
        ),
        isTrue,
      );
    });

    test('not for a record whose currency is only assumed (A03-F1)', () {
      expect(
        InvestmentRenewal.canRenew(_fd(currencyAssumed: true), today: today),
        isFalse,
      );
    });

    test(
      'not when closed, archived, without a maturity date, or not an FD',
      () {
        expect(
          InvestmentRenewal.canRenew(
            _fd(status: InvestmentStatus.closed),
            today: today,
          ),
          isFalse,
        );
        expect(
          InvestmentRenewal.canRenew(_fd(isArchived: true), today: today),
          isFalse,
        );
        expect(
          InvestmentRenewal.canRenew(_fd(noMaturity: true), today: today),
          isFalse,
        );
        expect(
          InvestmentRenewal.canRenew(
            _fd(type: InvestmentType.bonds),
            today: today,
          ),
          isFalse,
        );
      },
    );
  });

  group('plan', () {
    test('records the payout and the renewed amount on the maturity day', () {
      final plan = _plan(_fd(), note: 'Renewed');
      expect(plan.payout.type, CashFlowType.returnFlow);
      expect(plan.payout.amount, 107186);
      expect(plan.reinvest.type, CashFlowType.invest);
      expect(plan.reinvest.amount, 107186);
      for (final flow in [plan.payout, plan.reinvest]) {
        expect(flow.date, DateTime(2026, 12, 13));
        expect(flow.investmentId, 'fd-1');
        expect(flow.currency, 'INR');
        expect(flow.notes, 'Renewed');
        expect(flow.createdAt, _now);
      }
      expect(plan.payout.id, isNot(plan.reinvest.id));
    });

    test('moves the term: start, tenure, maturity and rate', () {
      final renewed = _plan(_fd(), ratePercent: 6.5, tenureMonths: 24).renewed;
      expect(renewed.startDate, DateTime(2026, 12, 13));
      expect(renewed.tenureMonths, 24);
      expect(renewed.maturityDate, DateTime(2028, 12, 13));
      expect(renewed.expectedRate, 6.5);
      expect(renewed.updatedAt, _now);
    });

    test('clears the old term\'s manual current value', () {
      final renewed = _plan(_fd()).renewed;
      expect(renewed.currentValue, isNull);
      expect(renewed.currentValueDate, isNull);
    });

    test('keeps everything else, the same investment', () {
      final fd = _fd();
      final renewed = _plan(fd).renewed;
      expect(renewed.id, fd.id);
      expect(renewed.name, fd.name);
      expect(renewed.status, InvestmentStatus.open);
      expect(renewed.createdAt, fd.createdAt);
      expect(renewed.platform, 'SBI');
      expect(renewed.compoundingFrequency, CompoundingFrequency.quarterly);
      expect(renewed.interestPayoutMode, InterestPayoutMode.cumulative);
      expect(renewed.currency, 'INR');
    });

    test('a month-end maturity is clamped like the add form', () {
      final renewed = _plan(
        _fd(maturityDate: DateTime(2026, 11, 30)),
        tenureMonths: 3,
      ).renewed;
      expect(renewed.maturityDate, DateTime(2027, 2, 28));
    });

    test('amounts are rounded to the currency minor unit', () {
      final plan = _plan(
        _fd(),
        maturityAmount: 107185.904,
        renewedAmount: 100000.005,
      );
      expect(plan.payout.amount, 107185.90);
      expect(plan.reinvest.amount, 100000.01);
    });

    test('flows use the investment currency, never USD', () {
      final plan = _plan(_fd(currency: 'EUR'));
      expect(plan.payout.currency, 'EUR');
      expect(plan.reinvest.currency, 'EUR');
    });

    test('refuses what cannot be renewed', () {
      expect(
        () => _plan(_fd(status: InvestmentStatus.closed)),
        throwsA(isA<ValidationException>()),
      );
      expect(
        () => _plan(_fd(maturityDate: DateTime(2026, 12, 21))),
        throwsA(isA<ValidationException>()),
      );
    });

    test('refuses bad amounts, rates and tenures', () {
      for (final bad in [0.0, -1.0, double.nan, double.infinity, 1e15]) {
        expect(
          () => _plan(_fd(), maturityAmount: bad),
          throwsA(isA<ValidationException>()),
          reason: 'maturity $bad',
        );
        expect(
          () => _plan(_fd(), renewedAmount: bad),
          throwsA(isA<ValidationException>()),
          reason: 'renewed $bad',
        );
      }
      for (final bad in [0.0, -1.0, 100.01, double.nan]) {
        expect(
          () => _plan(_fd(), ratePercent: bad),
          throwsA(isA<ValidationException>()),
          reason: 'rate $bad',
        );
      }
      for (final bad in [0, -1, 1201]) {
        expect(
          () => _plan(_fd(), tenureMonths: bad),
          throwsA(isA<ValidationException>()),
          reason: 'tenure $bad',
        );
      }
    });

    test('error messages carry no amount (money rule 7)', () {
      try {
        _plan(_fd(), maturityAmount: -123456);
        fail('expected a ValidationException');
      } on ValidationException catch (e) {
        expect(e.technicalMessage, isNot(contains('123456')));
        expect(e.userMessage, isNot(contains('123456')));
      }
    });

    test('refuses when a payout is already recorded on the maturity day', () {
      final recorded = CashFlowEntity(
        id: 'cf-p',
        investmentId: 'fd-1',
        type: CashFlowType.returnFlow,
        amount: 107186,
        date: DateTime(2026, 12, 13),
        createdAt: DateTime(2026, 12, 13),
        currency: 'INR',
      );
      expect(
        () => InvestmentRenewal.plan(
          investment: _fd(),
          maturityAmount: 107186,
          renewedAmount: 107186,
          ratePercent: 6.5,
          tenureMonths: 12,
          now: _now,
          newId: () => 'x',
          existingFlows: [recorded],
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(
        InvestmentRenewal.hasPayoutRecorded(_fd(), [
          recorded.copyWith(date: DateTime(2026, 12, 12)),
        ]),
        isFalse,
        reason: 'a return before maturity is not the maturity payout',
      );
    });
  });
}
