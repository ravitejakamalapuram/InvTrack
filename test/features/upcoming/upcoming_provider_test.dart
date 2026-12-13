import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';
import 'package:inv_tracker/features/upcoming/presentation/providers/upcoming_provider.dart';

void main() {
  test('the calendar moves to the new day without any data change', () {
    fakeAsync((async) {
      var now = DateTime(2026, 12, 13, 23, 59);
      final investment = InvestmentEntity(
        id: 'a',
        name: 'FD',
        type: InvestmentType.fixedDeposit,
        status: InvestmentStatus.open,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
        currency: 'INR',
        maturityDate: DateTime(2026, 12, 13),
      );
      final payout = CashFlowEntity(
        id: 'f',
        investmentId: 'a',
        type: CashFlowType.income,
        amount: 100,
        currency: 'INR',
        date: DateTime(2026, 12, 13),
        createdAt: DateTime(2026, 1, 1),
      );
      final container = ProviderContainer(
        overrides: [
          valuationClockProvider.overrideWithValue(() => now),
          allInvestmentsProvider.overrideWith(
            (_) => Stream.value([investment]),
          ),
          allCashFlowsStreamProvider.overrideWith(
            (_) => Stream.value([payout]),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(upcomingCalendarProvider, (_, _) {});
      async.elapse(const Duration(milliseconds: 10));

      var events = container.read(upcomingCalendarProvider).requireValue.events;
      expect(events.upcoming.map((e) => e.kind.name), ['payout', 'maturity']);
      expect(events.matured, isEmpty);

      // Midnight passes; the minute check notices the new day.
      now = DateTime(2026, 12, 14, 0, 1);
      async.elapse(const Duration(minutes: 2));
      async.flushMicrotasks();

      events = container.read(upcomingCalendarProvider).requireValue.events;
      expect(events.upcoming, isEmpty);
      expect(events.matured.single.investmentId, 'a');
    });
  });
}
