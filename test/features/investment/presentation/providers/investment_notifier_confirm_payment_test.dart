// A future-dated payment waits for the user's confirmation (#1311). It is
// saved as awaiting, never counts, and counts only after "Received" on or
// after its day. "Not received" deletes it.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_notifier.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';

import '../../../../mocks/mock_analytics_service.dart';
import '../../../../mocks/mock_notification_service.dart';
import '../../data/repositories/mock_investment_repository.dart';

void main() {
  late FakeInvestmentRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = FakeInvestmentRepository();
    container = ProviderContainer(
      overrides: [
        valuationSnapshotsActiveProvider.overrideWithValue(false),
        investmentRepositoryProvider.overrideWithValue(repo),
        analyticsServiceProvider.overrideWithValue(FakeAnalyticsService()),
        notificationServiceProvider.overrideWithValue(
          FakeNotificationService(),
        ),
        currencyCodeProvider.overrideWithValue('INR'),
      ],
    );
  });
  tearDown(() => container.dispose());

  InvestmentNotifier notifier() =>
      container.read(investmentNotifierProvider.notifier);

  DateTime daysFromToday(int n) {
    final t = DateTime.now();
    return DateTime(t.year, t.month, t.day).add(Duration(days: n));
  }

  Future<CashFlowEntity> add(
    DateTime date, {
    CashFlowType type = CashFlowType.income,
  }) async {
    await notifier().addCashFlow(
      investmentId: 'inv',
      type: type,
      amount: 500,
      date: date,
    );
    return repo.cashFlows.single;
  }

  test(
    'a payment dated in the future is saved awaiting confirmation',
    () async {
      final flow = await add(daysFromToday(10));

      expect(flow.awaitingConfirmation, isTrue);
      expect(SettledCashFlows.upTo(repo.cashFlows, DateTime.now()), isEmpty);
    },
  );

  test('a payment dated today or earlier counts at once', () async {
    final flow = await add(daysFromToday(0));

    expect(flow.awaitingConfirmation, isFalse);
    expect(SettledCashFlows.upTo(repo.cashFlows, DateTime.now()), hasLength(1));
  });

  test('editing a payment that awaits keeps it awaiting, even if the new '
      'date is in the past', () async {
    final flow = await add(daysFromToday(10));

    await notifier().updateCashFlow(
      id: flow.id,
      investmentId: 'inv',
      type: flow.type,
      amount: 600,
      date: daysFromToday(-1),
      createdAt: flow.createdAt,
      awaitingConfirmation: flow.awaitingConfirmation,
    );

    final saved = repo.cashFlows.single;
    expect(saved.amount, 600);
    expect(saved.awaitingConfirmation, isTrue);
  });

  test('editing a confirmed payment to a future date makes it await', () async {
    final flow = await add(daysFromToday(0));

    await notifier().updateCashFlow(
      id: flow.id,
      investmentId: 'inv',
      type: flow.type,
      amount: 500,
      date: daysFromToday(5),
      createdAt: flow.createdAt,
      awaitingConfirmation: flow.awaitingConfirmation,
    );

    expect(repo.cashFlows.single.awaitingConfirmation, isTrue);
  });

  test('Received on or after the day makes the payment count', () async {
    final flow = await add(daysFromToday(10));
    // Its day arrives.
    await repo.updateCashFlow(flow.copyWith(date: daysFromToday(0)));
    final due = repo.cashFlows.single;

    await notifier().confirmCashFlowReceived(due);

    final saved = repo.cashFlows.single;
    expect(saved.awaitingConfirmation, isFalse);
    expect(SettledCashFlows.upTo(repo.cashFlows, DateTime.now()), hasLength(1));
  });

  test('Received before the day is refused and nothing changes', () async {
    final flow = await add(daysFromToday(10));

    await expectLater(
      notifier().confirmCashFlowReceived(flow),
      throwsA(isA<StateError>()),
    );
    expect(repo.cashFlows.single.awaitingConfirmation, isTrue);
  });

  test('Not received deletes the payment', () async {
    final flow = await add(daysFromToday(10));

    await notifier().deleteCashFlow(flow.id);

    expect(repo.cashFlows, isEmpty);
  });

  test('money going out is never held for confirmation: a future instalment '
      'or fee counts from its day, as before', () async {
    for (final type in [CashFlowType.invest, CashFlowType.fee]) {
      repo.reset();
      final flow = await add(daysFromToday(10), type: type);

      expect(flow.awaitingConfirmation, isFalse, reason: type.name);
    }
  });

  test(
    'editing a waiting payment into money going out clears the wait',
    () async {
      final flow = await add(daysFromToday(10));

      await notifier().updateCashFlow(
        id: flow.id,
        investmentId: 'inv',
        type: CashFlowType.invest,
        amount: 500,
        date: flow.date,
        createdAt: flow.createdAt,
        awaitingConfirmation: true,
      );

      expect(repo.cashFlows.single.awaitingConfirmation, isFalse);
    },
  );
}
