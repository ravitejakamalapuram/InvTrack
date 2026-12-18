// One-tap renewal of a matured FD: one atomic write in the same investment,
// reminders moved to the new maturity, refused when it cannot be renewed.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/error/app_exception.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/goals/presentation/providers/goals_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_notifier.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';

import '../../../../mocks/mock_analytics_service.dart';
import '../../../../mocks/mock_currency_conversion_service.dart';
import '../../../../mocks/mock_notification_service.dart';
import '../../../goals/data/repositories/mock_goal_repository.dart';
import '../../data/repositories/mock_investment_repository.dart';

class _SpyRepository extends FakeInvestmentRepository {
  int renewals = 0;
  int plainWrites = 0;

  @override
  Future<bool> renewInvestment(
    InvestmentEntity renewed,
    CashFlowEntity payout,
    CashFlowEntity reinvest,
  ) {
    renewals++;
    return super.renewInvestment(renewed, payout, reinvest);
  }

  @override
  Future<void> addCashFlow(CashFlowEntity cashFlow) {
    plainWrites++;
    return super.addCashFlow(cashFlow);
  }

  @override
  Future<void> updateInvestment(
    InvestmentEntity investment, {
    bool preserveCurrentValue = false,
  }) {
    plainWrites++;
    return super.updateInvestment(
      investment,
      preserveCurrentValue: preserveCurrentValue,
    );
  }
}

final _maturity = DateTime(2026, 12, 13);
final _today = DateTime(2026, 12, 13, 21, 49);

InvestmentEntity _fd({InvestmentStatus status = InvestmentStatus.open}) =>
    InvestmentEntity(
      id: 'fd-1',
      name: 'SBI FD',
      type: InvestmentType.fixedDeposit,
      status: status,
      createdAt: DateTime(2025, 12, 13),
      updatedAt: DateTime(2025, 12, 13),
      startDate: DateTime(2025, 12, 13),
      expectedRate: 7,
      tenureMonths: 12,
      maturityDate: _maturity,
      compoundingFrequency: CompoundingFrequency.quarterly,
      interestPayoutMode: InterestPayoutMode.cumulative,
      currentValue: 107000,
      currentValueDate: DateTime(2026, 12, 1),
      currency: 'INR',
    );

void main() {
  late _SpyRepository repo;
  late FakeNotificationService notifications;
  late ProviderContainer container;

  setUp(() {
    repo = _SpyRepository()
      ..seed(
        investments: [_fd()],
        cashFlows: [
          CashFlowEntity(
            id: 'cf-0',
            investmentId: 'fd-1',
            type: CashFlowType.invest,
            amount: 100000,
            date: DateTime(2025, 12, 13),
            createdAt: DateTime(2025, 12, 13),
            currency: 'INR',
          ),
        ],
      );
    notifications = FakeNotificationService();
    container = ProviderContainer(
      overrides: [
        valuationSnapshotsActiveProvider.overrideWithValue(false),
        investmentRepositoryProvider.overrideWithValue(repo),
        goalRepositoryProvider.overrideWithValue(FakeGoalRepository()),
        analyticsServiceProvider.overrideWithValue(FakeAnalyticsService()),
        notificationServiceProvider.overrideWithValue(notifications),
        currencyConversionServiceProvider.overrideWithValue(
          MockCurrencyConversionService(),
        ),
        isAuthenticatedProvider.overrideWithValue(true),
        currencyCodeProvider.overrideWithValue('INR'),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> renew({
    double maturityAmount = 107186,
    double renewedAmount = 100000,
  }) => container
      .read(investmentNotifierProvider.notifier)
      .renewInvestment(
        id: 'fd-1',
        maturityAmount: maturityAmount,
        renewedAmount: renewedAmount,
        ratePercent: 6.5,
        tenureMonths: 12,
        note: 'Renewed',
        today: _today,
      );

  test('saves the new term and both flows in one write', () async {
    await renew();

    expect(repo.renewals, 1);
    expect(repo.plainWrites, 0);
    final fd = repo.investments.single;
    expect(fd.startDate, _maturity);
    expect(fd.maturityDate, DateTime(2027, 12, 13));
    expect(fd.expectedRate, 6.5);
    expect(fd.isOpen, isTrue);
    expect(fd.currentValue, isNull, reason: 'the old term\'s value is cleared');
    expect(fd.currentValueDate, isNull);
    final flows = repo.cashFlows.where((cf) => cf.id != 'cf-0').toList()
      ..sort((a, b) => a.type.index.compareTo(b.type.index));
    expect(
      flows.map((cf) => (cf.type, cf.amount, cf.date, cf.currency)),
      unorderedEquals([
        (CashFlowType.returnFlow, 107186.0, _maturity, 'INR'),
        (CashFlowType.invest, 100000.0, _maturity, 'INR'),
      ]),
    );
  });

  test('moves the maturity reminders to the new maturity', () async {
    await renew();
    expect(notifications.scheduledMaturityReminders, contains('fd-1'));
    expect(
      notifications.scheduledMaturityDates.last,
      DateTime(2027, 12, 13),
      reason: 'the new maturity, not the old one',
    );
  });

  test('refuses a closed investment and writes nothing', () async {
    repo
      ..reset()
      ..seed(investments: [_fd(status: InvestmentStatus.closed)]);

    await expectLater(renew(), throwsA(isA<ValidationException>()));
    expect(repo.renewals, 0);
    expect(repo.cashFlows, isEmpty);
  });

  test('refuses a bad amount and writes nothing', () async {
    await expectLater(
      renew(renewedAmount: 0),
      throwsA(isA<ValidationException>()),
    );
    expect(repo.renewals, 0);
    expect(repo.investments.single.startDate, DateTime(2025, 12, 13));
  });

  test('refuses when the maturity payout is already recorded', () async {
    repo.seed(
      cashFlows: [
        CashFlowEntity(
          id: 'cf-paid',
          investmentId: 'fd-1',
          type: CashFlowType.returnFlow,
          amount: 107186,
          date: _maturity,
          createdAt: _maturity,
          currency: 'INR',
        ),
      ],
    );
    await expectLater(renew(), throwsA(isA<ValidationException>()));
    expect(repo.renewals, 0);
  });
}
