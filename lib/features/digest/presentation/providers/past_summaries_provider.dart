import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/digest/domain/monthly_digest.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';

/// Now, refreshed when the calendar month rolls over, so a screen left open
/// across midnight on the 1st picks up the month that just finished.
final _monthClockProvider = Provider.autoDispose<DateTime>((ref) {
  final now = DateTime.now();
  final timer = Timer(DateTime(now.year, now.month + 1).difference(now), () {
    ref.invalidateSelf();
  });
  ref.onDispose(timer.cancel);
  return now;
});

/// The finished months that had payouts, built from the one converted
/// snapshot (no new Firestore reads, nothing stored).
final pastSummariesProvider =
    Provider.autoDispose<AsyncValue<List<PastSummary>>>((ref) {
      final flowsAsync = ref.watch(convertedCashFlowsSnapshotProvider);
      final investmentsAsync = ref.watch(activeInvestmentsProvider);
      final baseCurrency = ref.watch(currencyCodeProvider);
      final now = ref.watch(_monthClockProvider);

      for (final async in [flowsAsync, investmentsAsync]) {
        if (async.hasError) {
          return AsyncValue.error(
            async.error!,
            async.stackTrace ?? StackTrace.current,
          );
        }
      }
      // After a base-currency change the old snapshot lingers until the new
      // conversion lands; its amounts must not show under the new symbol.
      final snapshot = flowsAsync.value;
      if (snapshot == null ||
          snapshot.baseCurrency != baseCurrency ||
          !investmentsAsync.hasValue) {
        return const AsyncValue.loading();
      }
      return AsyncValue.data(
        PastSummaries.of(
          now: now,
          convertedFlows: snapshot.cashFlows,
          activeInvestmentIds: {
            for (final i in investmentsAsync.requireValue) i.id,
          },
        ),
      );
    });
