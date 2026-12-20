import 'package:inv_tracker/core/calculations/models/cash_flow_interface.dart';

/// Which cash flows count today.
///
/// A payment may be saved with a date in the future (an instalment or payout
/// still to come). It stays awaiting confirmation until the user says it was
/// received. It must not be counted in invested, returned, XIRR, MOIC,
/// the estimated current value, goals or reminders until its day arrives, so
/// every reader of "the flows that count" goes through here (money rule 5:
/// dates compare as dates, not instants).
abstract final class SettledCashFlows {
  /// The flows dated [today] or earlier that are not awaiting the user's
  /// confirmation, in their original order.
  static List<T> upTo<T extends ICashFlow>(Iterable<T> flows, DateTime today) {
    final day = _dateOnly(today);
    return [
      for (final flow in flows)
        if (!flow.awaitingConfirmation && !_dateOnly(flow.date).isAfter(day))
          flow,
    ];
  }

  /// Whether [flow] is dated after [today].
  static bool isUpcoming(ICashFlow flow, DateTime today) =>
      _dateOnly(flow.date).isAfter(_dateOnly(today));

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
