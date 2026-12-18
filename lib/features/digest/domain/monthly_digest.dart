import 'package:inv_tracker/core/calculations/models/cash_flow_interface.dart';
import 'package:inv_tracker/core/calculations/period_inflows.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_stats.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

/// A calendar month as the half-open range [1st, next 1st) (rule 5).
class DigestMonth {
  final int year;
  final int month;

  const DigestMonth(this.year, this.month);

  /// The month before the one [now] falls in: the month a recap sent on
  /// [now] is about.
  factory DigestMonth.before(DateTime now) =>
      DigestMonth._normalised(now.year, now.month - 1);

  /// Parses a `yyyy-MM` key, as carried by a notification payload.
  factory DigestMonth.parse(String key) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key);
    final month = match == null ? 0 : int.parse(match.group(2)!);
    if (match == null || month < 1 || month > 12) {
      throw FormatException('Not a yyyy-MM month', key);
    }
    return DigestMonth(int.parse(match.group(1)!), month);
  }

  factory DigestMonth._normalised(int year, int month) {
    final date = DateTime(year, month);
    return DigestMonth(date.year, date.month);
  }

  DateTime get start => DateTime(year, month);
  DateTime get end => DateTime(year, month + 1);
  DigestMonth get next => DigestMonth._normalised(year, month + 1);
  DigestMonth get previous => DigestMonth._normalised(year, month - 1);

  String get key => '$year-${month.toString().padLeft(2, '0')}';

  bool contains(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(start) && day.isBefore(end);
  }

  @override
  bool operator ==(Object other) =>
      other is DigestMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

/// One payout (INCOME or RETURN) behind a month's total, in the base
/// currency.
class DigestPayout {
  final String investmentId;
  final String name;
  final DateTime date;
  final double amount;

  /// Built-in type of the investment (never its custom label).
  final InvestmentType type;

  const DigestPayout({
    required this.investmentId,
    required this.name,
    required this.date,
    required this.amount,
    this.type = InvestmentType.other,
  });
}

/// A finished month that had payouts, for the list of past summaries.
class PastSummary {
  final DigestMonth month;
  final int count;
  final double total;

  const PastSummary({
    required this.month,
    required this.count,
    required this.total,
  });
}

/// The finished months a user can reopen a summary for. Nothing is stored:
/// each one is rebuilt from its month key.
class PastSummaries {
  const PastSummaries._();

  /// The last [limit] months before the one [now] falls in that had at least
  /// one payout from an active investment (rule 9), newest first.
  /// [convertedFlows] must already be in the base currency (rule 2).
  static List<PastSummary> of({
    required DateTime now,
    required Iterable<CashFlowEntity> convertedFlows,
    required Set<String> activeInvestmentIds,
    int limit = 12,
  }) {
    final flows = convertedFlows
        .where((f) => activeInvestmentIds.contains(f.investmentId))
        .toList();
    final result = <PastSummary>[];
    var month = DigestMonth.before(now);
    for (var i = 0; i < limit; i++) {
      final inflows = PeriodInflows.of(
        flows,
        start: month.start,
        end: month.end,
      );
      if (inflows.count > 0) {
        result.add(
          PastSummary(month: month, count: inflows.count, total: inflows.total),
        );
      }
      month = month.previous;
    }
    return result;
  }
}

/// What a month brought in and what the next one needs, for the monthly
/// recap screen and its notification. Archived investments are left out
/// (rule 9): callers pass the active ones.
class MonthlyDigest {
  final DigestMonth month;

  /// The currency every amount here is in.
  final String baseCurrency;

  final PeriodInflows moneyIn;
  final PeriodInflows previousMoneyIn;

  /// Each payout behind [moneyIn], newest first.
  final List<DigestPayout> payouts;

  /// Open investments maturing in the month after [month], soonest first.
  final List<InvestmentEntity> maturingNextMonth;

  /// Open investments whose returns wait on a current value (rule 4).
  final List<InvestmentEntity> needingValue;

  const MonthlyDigest({
    required this.month,
    required this.baseCurrency,
    required this.moneyIn,
    required this.previousMoneyIn,
    this.payouts = const [],
    required this.maturingNextMonth,
    required this.needingValue,
  });

  /// [convertedFlows] must already be in [baseCurrency]; [statsById] are the
  /// per-investment stats from the same snapshot.
  factory MonthlyDigest.build({
    required DigestMonth month,
    required String baseCurrency,
    required Iterable<CashFlowEntity> convertedFlows,
    required Iterable<InvestmentEntity> activeInvestments,
    required Map<String, InvestmentStats> statsById,
  }) {
    final names = {for (final i in activeInvestments) i.id: i.name};
    final types = {for (final i in activeInvestments) i.id: i.type};
    // Archived investments are left out of rows and totals alike (rule 9).
    final flows = convertedFlows
        .where((f) => names.containsKey(f.investmentId))
        .toList();
    final payouts =
        flows
            .where(
              (f) =>
                  month.contains(f.date) &&
                  (f.calculationType == CalculationCashFlowType.income ||
                      f.calculationType == CalculationCashFlowType.returnFlow),
            )
            .map(
              (f) => DigestPayout(
                investmentId: f.investmentId,
                name: names[f.investmentId]!,
                date: DateTime(f.date.year, f.date.month, f.date.day),
                amount: f.amount,
                type: types[f.investmentId] ?? InvestmentType.other,
              ),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final open = activeInvestments.where((i) => i.isOpen).toList();
    final next = month.next;
    final maturing =
        open
            .where(
              (i) => i.maturityDate != null && next.contains(i.maturityDate!),
            )
            .toList()
          ..sort((a, b) => a.maturityDate!.compareTo(b.maturityDate!));
    return MonthlyDigest(
      month: month,
      baseCurrency: baseCurrency,
      moneyIn: PeriodInflows.of(flows, start: month.start, end: month.end),
      payouts: payouts,
      previousMoneyIn: PeriodInflows.of(
        flows,
        start: month.previous.start,
        end: month.previous.end,
      ),
      maturingNextMonth: maturing,
      needingValue: open
          .where((i) => statsById[i.id]?.needsCurrentValue ?? false)
          .toList(),
    );
  }

  /// Money in this month less money in the month before.
  double get change => moneyIn.total - previousMoneyIn.total;

  bool get isQuiet =>
      moneyIn.count == 0 && maturingNextMonth.isEmpty && needingValue.isEmpty;
}
