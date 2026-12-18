import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/calculations/upcoming_events.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';

/// The calendar plus the investments it refers to (for names).
class UpcomingCalendar {
  final UpcomingEvents events;
  final Map<String, InvestmentEntity> investments;

  const UpcomingCalendar({required this.events, required this.investments});
}

/// Upcoming maturities and future-dated payouts of open investments.
/// Dates only: nothing here changes a metric.
final upcomingCalendarProvider = Provider<AsyncValue<UpcomingCalendar>>((ref) {
  final investments = ref.watch(allInvestmentsProvider);
  final flows = ref.watch(allCashFlowsStreamProvider);
  if (investments.hasError) {
    return AsyncError(investments.error!, investments.stackTrace!);
  }
  if (flows.hasError) return AsyncError(flows.error!, flows.stackTrace!);
  if (!investments.hasValue || !flows.hasValue) return const AsyncLoading();
  final list = investments.requireValue;
  return AsyncData(
    UpcomingCalendar(
      events: UpcomingEvents.build(
        investments: list,
        cashFlows: flows.requireValue,
        today: ref.watch(valuationDateProvider),
      ),
      investments: {for (final i in list) i.id: i},
    ),
  );
});
