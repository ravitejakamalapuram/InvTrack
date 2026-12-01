import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/features/digest/domain/monthly_digest.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';

/// The finished months that had payouts, built from the one converted
/// snapshot (no new Firestore reads, nothing stored).
final pastSummariesProvider =
    Provider.autoDispose<AsyncValue<List<PastSummary>>>((ref) {
      final flowsAsync = ref.watch(convertedCashFlowsSnapshotProvider);
      final investmentsAsync = ref.watch(activeInvestmentsProvider);

      for (final async in [flowsAsync, investmentsAsync]) {
        if (async.hasError) {
          return AsyncValue.error(
            async.error!,
            async.stackTrace ?? StackTrace.current,
          );
        }
      }
      if (!flowsAsync.hasValue || !investmentsAsync.hasValue) {
        return const AsyncValue.loading();
      }
      return AsyncValue.data(
        PastSummaries.of(
          now: DateTime.now(),
          convertedFlows: flowsAsync.requireValue.cashFlows,
          activeInvestmentIds: {
            for (final i in investmentsAsync.requireValue) i.id,
          },
        ),
      );
    });
