import 'package:inv_tracker/core/calculations/financial_calculator.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';

/// Deposit insurance (DICGC) cover per depositor per bank, in INR: principal
/// and interest together. Unchanged since 4 Feb 2020. Change it here only
/// when DICGC announces a new limit.
const double dicgcCoverInr = 500000;

/// One open investment on the "Held with" screen.
class HeldWithHolding {
  const HeldWithHolding({
    required this.investment,
    required this.value,
    required this.countsForInsurance,
    this.valueInr,
  });

  final InvestmentEntity investment;

  /// Current value in the base currency, or null when the investment has no
  /// current value (money rule 4: shown as "Awaiting current value", never 0).
  final double? value;

  /// Whether this holding counts toward the deposit-insurance check: an INR
  /// fixed deposit.
  final bool countsForInsurance;

  /// Its current value in INR, before any conversion, when it counts toward
  /// the check and has one.
  final double? valueInr;
}

/// Open investments with one bank or platform, or with none recorded.
class HeldWithGroup {
  const HeldWithGroup({
    required this.name,
    required this.holdings,
    required this.total,
    required this.insuredDepositTotal,
    required this.share,
    required this.amountAboveCover,
  });

  /// The bank or platform as the user typed it, or null for investments with
  /// none recorded.
  final String? name;

  /// Largest value first; those with no value last.
  final List<HeldWithHolding> holdings;

  /// Sum of the known values, in the base currency.
  final double total;

  /// Sum of the INR fixed deposits' values, in INR and never converted: the
  /// check compares INR with INR, so exchange rates cannot move it.
  final double insuredDepositTotal;

  /// [total] as a fraction (0 to 1) of all known values on the screen.
  final double share;

  /// How far [insuredDepositTotal] is above [dicgcCoverInr], in INR, or null
  /// when it is not above it or the group has no name.
  final double? amountAboveCover;

  bool get isAboveCover => amountAboveCover != null;

  int get missingValueCount => holdings.where((h) => h.value == null).length;

  /// INR fixed deposits here with no value: the check counts only the
  /// others, so the real total may be higher.
  int get uncheckedDepositCount =>
      holdings.where((h) => h.countsForInsurance && h.valueInr == null).length;
}

class HeldWithExposure {
  const HeldWithExposure({required this.groups, required this.total});

  static const empty = HeldWithExposure(groups: [], total: 0);

  /// Named groups by [HeldWithGroup.total], largest first, then the group
  /// with no name.
  final List<HeldWithGroup> groups;

  /// Sum of every known value, in the base currency.
  final double total;

  List<HeldWithGroup> get named => [
    for (final g in groups)
      if (g.name != null) g,
  ];

  List<HeldWithGroup> get aboveCover => [
    for (final g in groups)
      if (g.isAboveCover) g,
  ];

  bool get hasNamedGroup => groups.any((g) => g.name != null);
}

/// Groups open investments by the bank or platform the user entered and
/// checks each one's INR fixed deposits against the deposit-insurance cover.
///
/// It sums values that `lib/core/calculations` worked out and converted to
/// the base currency (money rules 2 and 3); it computes no value itself.
abstract final class HeldWithExposureBuilder {
  /// [valuesInBase] holds the current value in the base currency of each
  /// investment that has one. [valuesInInr] holds the unconverted INR value
  /// of each INR investment that has one; only fixed deposits are read.
  static HeldWithExposure build({
    required List<InvestmentEntity> investments,
    required Map<String, double> valuesInBase,
    required Map<String, double> valuesInInr,
  }) {
    final open = investments.where((i) => i.isOpen && !i.isArchived);

    final byKey = <String?, List<HeldWithHolding>>{};
    final spellings = <String, Map<String, int>>{};
    for (final i in open) {
      final name = _clean(i.platform);
      final key = name?.toLowerCase();
      if (name != null) {
        final counts = spellings.putIfAbsent(key!, () => {});
        counts[name] = (counts[name] ?? 0) + 1;
      }
      final insured =
          i.type == InvestmentType.fixedDeposit &&
          i.currency.toUpperCase() == 'INR';
      byKey
          .putIfAbsent(key, () => [])
          .add(
            HeldWithHolding(
              investment: i,
              value: valuesInBase[i.id],
              countsForInsurance: insured,
              valueInr: insured ? valuesInInr[i.id] : null,
            ),
          );
    }
    if (byKey.isEmpty) {
      return HeldWithExposure.empty;
    }

    double sumOf(Iterable<HeldWithHolding> hs) =>
        FinancialCalculator.roundMoney(
          hs.fold(0.0, (s, h) => s + (h.value ?? 0)),
        );

    final total = sumOf(byKey.values.expand((h) => h));

    HeldWithGroup group(String? key, List<HeldWithHolding> holdings) {
      holdings.sort(_byValue);
      final groupTotal = sumOf(holdings);
      final deposits = FinancialCalculator.roundMoney(
        holdings.fold(0.0, (s, h) => s + (h.valueInr ?? 0)),
      );
      final above = key != null
          ? FinancialCalculator.roundMoney(deposits - dicgcCoverInr)
          : 0.0;
      return HeldWithGroup(
        name: key == null ? null : _spelling(spellings[key]!),
        holdings: holdings,
        total: groupTotal,
        insuredDepositTotal: deposits,
        share: total > 0 ? groupTotal / total : 0,
        amountAboveCover: above > 0 ? above : null,
      );
    }

    final named = [
      for (final MapEntry(:key, :value) in byKey.entries)
        if (key != null) group(key, value),
    ]..sort(_byTotal);
    return HeldWithExposure(
      groups: [
        ...named,
        if (byKey.containsKey(null)) group(null, byKey[null]!),
      ],
      total: total,
    );
  }

  /// [raw] trimmed with inner runs of spaces made one, or null when empty.
  static String? _clean(String? raw) {
    final s = raw?.trim().replaceAll(RegExp(r'\s+'), ' ');
    return s == null || s.isEmpty ? null : s;
  }

  /// The spelling typed most often; ties go to the first in sort order, so
  /// the name does not change with the order investments load in.
  static String _spelling(Map<String, int> counts) {
    final entries = counts.entries.toList()
      ..sort((a, b) {
        final byCount = b.value.compareTo(a.value);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });
    return entries.first.key;
  }

  static int _byValue(HeldWithHolding a, HeldWithHolding b) {
    final x = a.value;
    final y = b.value;
    if (x == null && y == null) {
      return a.investment.name.compareTo(b.investment.name);
    }
    if (x == null) return 1;
    if (y == null) return -1;
    final byValue = y.compareTo(x);
    return byValue != 0
        ? byValue
        : a.investment.name.compareTo(b.investment.name);
  }

  static int _byTotal(HeldWithGroup a, HeldWithGroup b) {
    final byTotal = b.total.compareTo(a.total);
    return byTotal != 0 ? byTotal : a.name!.compareTo(b.name!);
  }
}
