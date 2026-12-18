/// Stream-based providers for investments and cash flows.
/// These are the single source of truth - all other providers derive from these.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/utils/async_value_utils.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

// Re-export entities for convenience
export 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
export 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

// Re-export auth state for convenience
export 'package:inv_tracker/core/di/database_module.dart'
    show isAuthenticatedProvider;

// ============ INVESTMENT STREAM PROVIDERS ============

/// Watch all investments (reactive).
/// Returns empty list if user is not authenticated.
/// Errors propagate to UI for proper error handling with retry buttons.
final allInvestmentsProvider = StreamProvider<List<InvestmentEntity>>((ref) {
  // Check auth first to avoid exception when user signs out
  final isAuthenticated = ref.watch(isAuthenticatedProvider);
  if (!isAuthenticated) {
    return Stream.value([]);
  }

  // Let errors propagate to UI - screens handle AsyncValue.error properly
  return ref.watch(investmentRepositoryProvider).watchAllInvestments();
});

/// Watch investments by status.
/// Returns empty list if user is not authenticated.
/// Errors propagate to UI for proper error handling.
final investmentsByStatusProvider =
    StreamProvider.family<List<InvestmentEntity>, InvestmentStatus>((
      ref,
      status,
    ) {
      // Check auth first to avoid exception when user signs out
      final isAuthenticated = ref.watch(isAuthenticatedProvider);
      if (!isAuthenticated) {
        return Stream.value([]);
      }
      // Let errors propagate to UI
      return ref
          .watch(investmentRepositoryProvider)
          .watchInvestmentsByStatus(status);
    });

/// Get a single investment by ID.
/// Returns null if user is not authenticated.
final investmentByIdProvider = FutureProvider.family<InvestmentEntity?, String>(
  (ref, id) async {
    // Check auth first to avoid exception when user signs out
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    if (!isAuthenticated) {
      return null;
    }
    return ref.watch(investmentRepositoryProvider).getInvestmentById(id);
  },
);

/// Live status of one investment, read from the [allInvestmentsProvider]
/// stream so it changes when the investment is closed or reopened (on this
/// device or another). `null` while the list is loading, on error, or when
/// the investment is not in it; callers treat that as "not known to be
/// closed", so a form never flashes blocked.
final investmentStatusProvider = Provider.autoDispose
    .family<InvestmentStatus?, String>((ref, id) {
      final investments = ref.watch(allInvestmentsProvider).value;
      if (investments == null) return null;
      for (final investment in investments) {
        if (investment.id == id) return investment.status;
      }
      return null;
    });

// ============ CASH FLOW STREAM PROVIDERS ============

/// Watch cash flows for an investment (reactive).
/// Returns empty list if user is not authenticated.
/// Errors propagate to UI for proper error handling.
/// Uses .autoDispose.family to prevent memory leaks from cached instances
final cashFlowsByInvestmentProvider = StreamProvider.autoDispose
    .family<List<CashFlowEntity>, String>((ref, investmentId) {
      // Check auth first to avoid exception when user signs out
      final isAuthenticated = ref.watch(isAuthenticatedProvider);
      if (!isAuthenticated) {
        return Stream.value([]);
      }
      // Let errors propagate to UI
      return ref
          .watch(investmentRepositoryProvider)
          .watchCashFlowsByInvestment(investmentId);
    });

/// Watch all cash flows (reactive stream - single source of truth).
/// Returns empty list if user is not authenticated.
/// Errors propagate to UI for proper error handling.
final allCashFlowsStreamProvider = StreamProvider<List<CashFlowEntity>>((ref) {
  // Check auth first to avoid exception when user signs out
  final isAuthenticated = ref.watch(isAuthenticatedProvider);
  if (!isAuthenticated) {
    return Stream.value([]);
  }
  // Let errors propagate to UI
  return ref.watch(investmentRepositoryProvider).watchAllCashFlows();
});

// ============ VALUATION SNAPSHOT STREAM PROVIDERS ============

/// Whether dated valuations are on, as the data providers read it. They are
/// on for everyone; tests override this to exercise the single-current-value
/// path.
final valuationSnapshotsActiveProvider = Provider<bool>((ref) => true);

/// Watch every valuation snapshot of the user, cleared ones included.
/// Reads nothing, and opens no listener, when the feature is off or nobody is
/// signed in.
final allValuationSnapshotsProvider =
    StreamProvider<List<InvestmentValuationSnapshot>>((ref) {
      if (!ref.watch(valuationSnapshotsActiveProvider)) {
        return Stream.value(const []);
      }
      if (!ref.watch(isAuthenticatedProvider)) return Stream.value(const []);
      return ref.watch(valuationRepositoryProvider).watchAll();
    });

/// Re-subscribes to the base portfolio streams; all derived stats follow.
/// Used by Retry actions and pull-to-refresh after a load error.
void reloadPortfolio(WidgetRef ref) {
  ref.invalidate(allInvestmentsProvider);
  ref.invalidate(allCashFlowsStreamProvider);
  ref.invalidate(allValuationSnapshotsProvider);
  ref.invalidate(archivedInvestmentsProvider);
  ref.invalidate(hasNoInvestmentsProvider);
}

/// Watch cash flows in a specific date range (optimized for reports).
/// Uses server-side filtering to reduce data transfer by ~90% for time-based reports.
/// Returns empty list if user is not authenticated.
/// Errors propagate to UI for proper error handling.
final cashFlowsInDateRangeProvider = StreamProvider.autoDispose
    .family<List<CashFlowEntity>, ({DateTime start, DateTime end})>((
      ref,
      dateRange,
    ) {
      // Check auth first to avoid exception when user signs out
      final isAuthenticated = ref.watch(isAuthenticatedProvider);
      if (!isAuthenticated) {
        return Stream.value([]);
      }
      // Let errors propagate to UI - server-side filtering by date
      return ref
          .watch(investmentRepositoryProvider)
          .watchCashFlowsInDateRange(
            startDate: dateRange.start,
            endDate: dateRange.end,
          );
    });

/// Active (non-archived) investments only.
/// With separate collections, allInvestmentsProvider already returns only active investments.
/// This provider is kept for backward compatibility.
final activeInvestmentsProvider = Provider<AsyncValue<List<InvestmentEntity>>>((
  ref,
) {
  return ref.watch(allInvestmentsProvider);
});

/// Whether the user has no active and no archived investments, confirmed by
/// the server: loading until that is known, which offline with an empty cache
/// is not (A121). For the new-account decision only; lists read
/// [allInvestmentsProvider] and [archivedInvestmentsProvider].
/// False when not authenticated.
final hasNoInvestmentsProvider = StreamProvider<bool>((ref) {
  final isAuthenticated = ref.watch(isAuthenticatedProvider);
  if (!isAuthenticated) {
    return Stream.value(false);
  }
  return ref.watch(investmentRepositoryProvider).watchHasNoInvestments();
});

// ============ ARCHIVED INVESTMENT STREAM PROVIDERS ============

/// Watch all archived investments (reactive).
/// Returns empty list if user is not authenticated.
/// Errors propagate to UI for proper error handling.
final archivedInvestmentsProvider = StreamProvider<List<InvestmentEntity>>((
  ref,
) {
  final isAuthenticated = ref.watch(isAuthenticatedProvider);
  if (!isAuthenticated) {
    return Stream.value([]);
  }
  // Let errors propagate to UI
  return ref.watch(investmentRepositoryProvider).watchArchivedInvestments();
});

/// Watch the investments in the "Recently deleted" bin (reactive), newest
/// first as the repository returns them. Empty if not authenticated.
final deletedInvestmentsProvider = StreamProvider<List<InvestmentEntity>>((
  ref,
) {
  if (!ref.watch(isAuthenticatedProvider)) return Stream.value([]);
  return ref.watch(investmentRepositoryProvider).watchDeletedInvestments();
});

/// Watch archived cash flows for an investment (reactive).
/// Returns empty list if user is not authenticated.
/// Errors propagate to UI for proper error handling.
final archivedCashFlowsByInvestmentProvider =
    StreamProvider.family<List<CashFlowEntity>, String>((ref, investmentId) {
      final isAuthenticated = ref.watch(isAuthenticatedProvider);
      if (!isAuthenticated) {
        return Stream.value([]);
      }
      // Let errors propagate to UI
      return ref
          .watch(investmentRepositoryProvider)
          .watchArchivedCashFlowsByInvestment(investmentId);
    });

/// Filtered cash flows for valid investments only (derived from streams)
/// This is the SINGLE SOURCE OF TRUTH for all stats calculations.
/// IMPORTANT: Only includes cash flows from NON-ARCHIVED investments.
final validCashFlowsProvider = Provider<AsyncValue<List<CashFlowEntity>>>((
  ref,
) {
  // errorFirst: an error Riverpod is retrying must reach the screens as an
  // error, not as loading, or they show skeletons while the retries last.
  final investmentsAsync = errorFirst(ref.watch(activeInvestmentsProvider));
  final cashFlowsAsync = errorFirst(ref.watch(allCashFlowsStreamProvider));
  // Moves to the new day after midnight, so a payment starts counting on its day.
  final today = ref.watch(valuationDateProvider);

  return investmentsAsync.when(
    data: (investments) {
      // Only include cash flows from active (non-archived) investments
      // Optimization: Single pass loop replacing .map, .toSet
      final activeIds = <String>{};
      for (final i in investments) {
        activeIds.add(i.id);
      }
      return cashFlowsAsync.when(
        data: (cashFlows) {
          // Optimization: Replace .where().toList() with standard loop
          // Payments dated after today are saved but do not count yet.
          final validFlows = <CashFlowEntity>[];
          for (final cf in SettledCashFlows.upTo(cashFlows, today)) {
            if (activeIds.contains(cf.investmentId)) {
              validFlows.add(cf);
            }
          }
          return AsyncValue.data(validFlows);
        },
        loading: () => const AsyncValue.loading(),
        error: (e, st) => AsyncValue.error(e, st),
      );
    },
    loading: () => const AsyncValue.loading(),
    error: (e, st) => AsyncValue.error(e, st),
  );
});
