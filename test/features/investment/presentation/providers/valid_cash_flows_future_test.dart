// Future-dated payments are saved but do not count anywhere until their day.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/presentation/providers/providers.dart';

CashFlowEntity _flow(String id, DateTime date) => CashFlowEntity(
  id: id,
  investmentId: 'inv',
  type: CashFlowType.income,
  amount: 100,
  currency: 'INR',
  date: date,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  test(
    'validCashFlowsProvider leaves out payments dated after today',
    () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final investment = InvestmentEntity(
        id: 'inv',
        name: 'FD',
        type: InvestmentType.fixedDeposit,
        currency: 'INR',
        status: InvestmentStatus.open,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final container = ProviderContainer(
        overrides: [
          activeInvestmentsProvider.overrideWithValue(
            AsyncValue.data([investment]),
          ),
          allCashFlowsStreamProvider.overrideWith(
            (ref) => Stream.value([
              _flow('past', today.subtract(const Duration(days: 1))),
              _flow('today', today),
              _flow('future', today.add(const Duration(days: 30))),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(allCashFlowsStreamProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);

      final ids = container
          .read(validCashFlowsProvider)
          .requireValue
          .map((f) => f.id);

      expect(ids, ['past', 'today']);
    },
  );
}
