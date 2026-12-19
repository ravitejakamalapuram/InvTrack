// A40 (#783): an investment saved without an amount is nudged to finish
// setting up 24 hours later. The nudge is scheduled by addInvestment only when
// there is no first cash flow, and is cancelled by the first cash flow and
// when the investment is closed, archived or deleted.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_notifier.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';

import '../../../../mocks/fake_documents.dart';
import '../../../../mocks/mock_analytics_service.dart';
import '../../../../mocks/mock_notification_service.dart';
import '../../data/repositories/mock_investment_repository.dart';
import '../../valuation/in_memory_valuation_repository.dart';

void main() {
  late FakeInvestmentRepository repo;
  late InMemoryValuationRepository valuations;
  late FakeNotificationService notifications;
  late ProviderContainer container;

  setUp(() {
    repo = FakeInvestmentRepository();
    valuations = InMemoryValuationRepository();
    notifications = FakeNotificationService();
    container = ProviderContainer(
      overrides: [
        investmentRepositoryProvider.overrideWithValue(repo),
        valuationRepositoryProvider.overrideWithValue(valuations),
        documentRepositoryProvider.overrideWithValue(FakeDocumentRepository()),
        documentStorageServiceProvider.overrideWithValue(
          FakeDocumentStorageService(),
        ),
        analyticsServiceProvider.overrideWithValue(FakeAnalyticsService()),
        notificationServiceProvider.overrideWithValue(notifications),
        isAuthenticatedProvider.overrideWithValue(true),
        currencyCodeProvider.overrideWithValue('INR'),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    valuations.dispose();
    repo.reset();
  });

  InvestmentNotifier notifier() =>
      container.read(investmentNotifierProvider.notifier);

  Future<InvestmentEntity> add({double? amount, String id = 'inv-1'}) =>
      notifier().addInvestment(
        id: id,
        name: 'Acme FD',
        type: InvestmentType.fixedDeposit,
        startDate: DateTime(2026, 12, 1),
        initialAmount: amount,
      );

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('no amount: one nudge, at the creation time of the record', () async {
    final investment = await add();
    await settle();

    expect(notifications.scheduledFinishSetupReminders, hasLength(1));
    final nudge = notifications.scheduledFinishSetupReminders.single;
    expect(nudge.investmentId, investment.id);
    expect(nudge.name, 'Acme FD');
    expect(nudge.createdAt, investment.createdAt);
  });

  test('with an amount: no nudge', () async {
    await add(amount: 5000);
    await settle();

    expect(notifications.scheduledFinishSetupReminders, isEmpty);
  });

  test('the first cash flow cancels it', () async {
    final investment = await add();
    await notifier().addCashFlow(
      investmentId: investment.id,
      type: CashFlowType.invest,
      amount: 1000,
      date: DateTime(2026, 12, 2),
    );
    await settle();

    expect(notifications.cancelledFinishSetupReminders, contains('inv-1'));
  });

  test('closing, archiving and deleting cancel it', () async {
    await add(id: 'closed');
    await add(id: 'archived');
    await add(id: 'deleted');

    await notifier().closeInvestment('closed');
    await notifier().archiveInvestment('archived');
    await notifier().deleteInvestment('deleted');

    expect(
      notifications.cancelledFinishSetupReminders,
      containsAll(['closed', 'archived', 'deleted']),
    );
  });
}
