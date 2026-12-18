import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/period_inflows.dart';
import 'package:inv_tracker/features/digest/domain/digest_share.dart';
import 'package:inv_tracker/features/digest/domain/monthly_digest.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

MonthlyDigest digest({
  required double total,
  required double previous,
  List<DigestPayout> payouts = const [],
  int count = 1,
  int previousCount = 1,
}) => MonthlyDigest(
  month: const DigestMonth(2026, 10),
  baseCurrency: 'INR',
  moneyIn: PeriodInflows(total: total, count: count, investmentCount: 1),
  previousMoneyIn: PeriodInflows(
    total: previous,
    count: previousCount,
    investmentCount: 1,
  ),
  payouts: payouts,
  maturingNextMonth: const [],
  needingValue: const [],
);

DigestPayout payout(InvestmentType type, double amount) => DigestPayout(
  investmentId: 'i${type.name}$amount',
  name: 'Secret name',
  date: DateTime(2026, 10, 5),
  amount: amount,
  type: type,
);

void main() {
  test('no payouts gives nothing to share', () {
    expect(DigestShare.from(digest(total: 0, previous: 100, count: 0)), isNull);
  });

  test('up, down, same and first month', () {
    final up = DigestShare.from(digest(total: 112, previous: 100))!;
    expect((up.trend, up.changePercent), (DigestShareTrend.up, 12));
    final down = DigestShare.from(digest(total: 92, previous: 100))!;
    expect((down.trend, down.changePercent), (DigestShareTrend.down, 8));
    final same = DigestShare.from(digest(total: 100.2, previous: 100))!;
    expect((same.trend, same.changePercent), (DigestShareTrend.same, null));
    final first = DigestShare.from(
      digest(total: 100, previous: 0, previousCount: 0),
    )!;
    expect((first.trend, first.changePercent), (DigestShareTrend.first, null));
  });

  test('change is capped at 999', () {
    final s = DigestShare.from(digest(total: 100000, previous: 10))!;
    expect((s.changePercent, s.changeCapped), (999, true));
    // Exactly 999% is real, not capped.
    final exact = DigestShare.from(digest(total: 1099, previous: 100))!;
    expect((exact.changePercent, exact.changeCapped), (999, false));
  });

  test('a previous month with payouts but no net total compares nothing', () {
    final s = DigestShare.from(digest(total: 100, previous: 0))!;
    expect(s.trend, DigestShareTrend.unknown);
  });

  test('Other folds into the last row and never appears twice', () {
    final s = DigestShare.from(
      digest(
        total: 100,
        previous: 100,
        payouts: [
          payout(InvestmentType.other, 40),
          payout(InvestmentType.gold, 30),
          payout(InvestmentType.bonds, 20),
          payout(InvestmentType.stocks, 10),
        ],
      ),
    )!;
    expect(s.mix.map((e) => e.type), [
      InvestmentType.gold,
      InvestmentType.bonds,
      null,
    ]);
    expect(s.mix.map((e) => e.percent), [30, 20, 50]);
  });

  test(
    'MonthlyDigest.build carries the built-in type, not the custom label',
    () {
      final inv = InvestmentEntity(
        id: 'x',
        name: 'Uncle Raj loan',
        type: InvestmentType.financing,
        customTypeLabel: 'Uncle Raj',
        status: InvestmentStatus.open,
        createdAt: DateTime(2025),
        updatedAt: DateTime(2025),
        currency: 'INR',
      );
      final d = MonthlyDigest.build(
        month: const DigestMonth(2026, 10),
        baseCurrency: 'INR',
        convertedFlows: [
          CashFlowEntity(
            id: 'c',
            investmentId: 'x',
            date: DateTime(2026, 10, 3),
            type: CashFlowType.income,
            amount: 500,
            createdAt: DateTime(2026, 10, 3),
            currency: 'INR',
          ),
        ],
        activeInvestments: [inv],
        statsById: const {},
      );
      expect(d.payouts.single.type, InvestmentType.financing);
      final share = DigestShare.from(d)!;
      expect(share.mix.single.type, InvestmentType.financing);
    },
  );

  test('mix adds up to 100 and folds the tail into Other types', () {
    final s = DigestShare.from(
      digest(
        total: 100,
        previous: 100,
        payouts: [
          payout(InvestmentType.fixedDeposit, 50),
          payout(InvestmentType.p2pLending, 25),
          payout(InvestmentType.gold, 15),
          payout(InvestmentType.bonds, 10),
        ],
      ),
    )!;
    expect(s.mix.map((e) => e.type), [
      InvestmentType.fixedDeposit,
      InvestmentType.p2pLending,
      null,
    ]);
    expect(s.mix.map((e) => e.percent), [50, 25, 25]);
  });

  test('thirds round to exactly 100', () {
    final s = DigestShare.from(
      digest(
        total: 3,
        previous: 3,
        payouts: [
          payout(InvestmentType.gold, 1),
          payout(InvestmentType.bonds, 1),
          payout(InvestmentType.stocks, 1),
        ],
      ),
    )!;
    expect(s.mix.fold<int>(0, (a, e) => a + e.percent), 100);
  });

  test('the share holds no amount, name or count', () {
    final s = DigestShare.from(
      digest(
        total: 98765.43,
        previous: 1,
        payouts: [payout(InvestmentType.gold, 98765.43)],
      ),
    )!;
    expect(s.mix.single.percent, 100);
    expect(s.changePercent, 999);
  });
}
