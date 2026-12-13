import 'package:inv_tracker/features/digest/domain/monthly_digest.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';

/// One row of the type mix on the share card.
class DigestShareSlice {
  /// The built-in type, or null for the folded "Other types" row.
  final InvestmentType? type;

  /// Whole percent of the month's payouts.
  final int percent;

  const DigestShareSlice({required this.type, required this.percent});
}

/// How the month's payouts compare with the month before.
enum DigestShareTrend {
  up,
  down,
  same,

  /// The month before had no payouts.
  first,

  /// The month before has no net total to compare with.
  unknown,
}

/// What may leave the app from a monthly recap: percentages only. It holds no
/// amount, name, count or custom label, so it is safe whatever the privacy
/// setting (money rule 8). Built from the recap's base-currency payouts, so
/// every figure uses converted amounts (rule 2).
class DigestShare {
  static const int maxRows = 3;
  static const int changeCap = 999;

  final DigestMonth month;
  final DigestShareTrend trend;

  /// Whole percent change against the previous month, always >= 0 (the
  /// direction is [trend]); capped at [changeCap]. Null for same and first.
  final int? changePercent;

  /// True when the real change was above [changeCap] (shown as "999+").
  final bool changeCapped;

  /// Biggest types first, then one "Other types" row (type null) for the
  /// rest and for [InvestmentType.other]; at most [maxRows] rows, adding up
  /// to 100.
  final List<DigestShareSlice> mix;

  const DigestShare({
    required this.month,
    required this.trend,
    required this.changePercent,
    this.changeCapped = false,
    required this.mix,
  });

  /// Null when the month had no payouts: there is nothing to share.
  static DigestShare? from(MonthlyDigest digest) {
    final total = digest.moneyIn.total;
    if (digest.moneyIn.count == 0 || total <= 0) return null;
    final previous = digest.previousMoneyIn.total;

    DigestShareTrend trend;
    int? changePercent;
    var capped = false;
    if (digest.previousMoneyIn.count == 0) {
      trend = DigestShareTrend.first;
    } else {
      // A previous month with payouts but no net total has no base to
      // compare with: say nothing about the change.
      if (previous <= 0) {
        return DigestShare(
          month: digest.month,
          trend: DigestShareTrend.unknown,
          changePercent: null,
          mix: _mix(digest.payouts),
        );
      }
      final raw = (total - previous) / previous * 100;
      final rounded = raw.abs().round();
      if (rounded == 0) {
        trend = DigestShareTrend.same;
      } else {
        trend = raw > 0 ? DigestShareTrend.up : DigestShareTrend.down;
        capped = rounded > changeCap;
        changePercent = capped ? changeCap : rounded;
      }
    }
    return DigestShare(
      month: digest.month,
      trend: trend,
      changePercent: changePercent,
      changeCapped: capped,
      mix: _mix(digest.payouts),
    );
  }

  /// Percent per type by largest remainder so the rows add up to 100, then
  /// everything past the top rows folds into one "Other types" row.
  static List<DigestShareSlice> _mix(List<DigestPayout> payouts) {
    final byType = <InvestmentType, double>{};
    var total = 0.0;
    for (final p in payouts) {
      if (p.amount <= 0) continue;
      byType[p.type] = (byType[p.type] ?? 0) + p.amount;
      total += p.amount;
    }
    if (total <= 0) return const [];

    final entries = byType.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.index.compareTo(b.key.index);
      });
    final exact = [for (final e in entries) e.value / total * 100];
    final floors = [for (final x in exact) x.floor()];
    var left = 100 - floors.fold<int>(0, (a, b) => a + b);
    final order = List<int>.generate(entries.length, (i) => i)
      ..sort((a, b) {
        final c = (exact[b] - floors[b]).compareTo(exact[a] - floors[a]);
        return c != 0 ? c : a.compareTo(b);
      });
    for (final i in order) {
      if (left <= 0) break;
      floors[i]++;
      left--;
    }

    final named = <DigestShareSlice>[];
    var tail = 0;
    for (var i = 0; i < entries.length; i++) {
      if (floors[i] == 0) continue;
      if (entries[i].key == InvestmentType.other) {
        tail += floors[i];
      } else {
        named.add(DigestShareSlice(type: entries[i].key, percent: floors[i]));
      }
    }
    var shown = named;
    if (named.length + (tail > 0 ? 1 : 0) > DigestShare.maxRows) {
      shown = named.take(DigestShare.maxRows - 1).toList();
      tail += named
          .skip(DigestShare.maxRows - 1)
          .fold<int>(0, (a, s) => a + s.percent);
    }
    return [
      ...shown,
      if (tail > 0) DigestShareSlice(type: null, percent: tail),
    ];
  }
}
