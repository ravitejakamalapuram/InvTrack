import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/calculations/financial_calculator.dart';
import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

/// One open investment as it appears on the family handover sheet.
class HandoverHolding {
  const HandoverHolding({
    required this.name,
    required this.typeLabel,
    required this.currency,
    this.type = InvestmentType.other,
    this.platform,
    this.maturityDate,
    this.invested,
    this.currentValue,
    this.valueDate,
    this.valueIsEstimate = false,
    this.autoRenews = false,
    this.notes,
    this.details,
  });

  final String name;
  final InvestmentType type;
  final String typeLabel;
  final String? platform;
  final DateTime? maturityDate;

  /// Currency of [invested] and [currentValue]. Never converted: the sheet
  /// shows each holding in its own currency and adds nothing up.
  final String currency;

  /// Net principal put in, or null when amounts are left out or the cash
  /// flows are in more than one currency (money rule 2).
  final double? invested;

  /// Null when amounts are left out or the investment has no current value
  /// yet (money rule 4: the sheet says "awaiting", never 0).
  final double? currentValue;
  final DateTime? valueDate;
  final bool valueIsEstimate;

  /// The investment renews by itself at maturity, so it locks in again unless
  /// someone acts before the date.
  final bool autoRenews;
  final String? notes;

  /// Nominee, last 4 of the account number, papers and contact. Kept in
  /// privacy mode: they are not amounts, and they are what the family needs.
  final HandoverDetails? details;
}

/// Holdings kept at one bank or platform. [platform] is null for the ones
/// with no platform recorded.
class HandoverGroup {
  const HandoverGroup({required this.platform, required this.holdings});
  final String? platform;
  final List<HandoverHolding> holdings;
}

class HandoverSheet {
  const HandoverSheet({
    required this.generatedOn,
    required this.groups,
    required this.includesAmounts,
    required this.closedCount,
    this.familyNote,
    this.claimTypes = const [],
  });

  final DateTime generatedOn;
  final List<HandoverGroup> groups;
  final bool includesAmounts;

  /// Closed investments left out of the sheet.
  final int closedCount;

  /// Free text the user typed for this sheet (contacts, where papers are
  /// kept). It is not stored anywhere.
  final String? familyNote;

  /// Investment types to print claim guidance for, in a fixed order;
  /// empty when the guidance does not apply (it is written for India).
  final List<InvestmentType> claimTypes;

  List<HandoverHolding> get holdings => [for (final g in groups) ...g.holdings];

  /// Holdings with a maturity date, nearest first. Overdue ones come first.
  List<HandoverHolding> get datesToActOn =>
      holdings.where((h) => h.maturityDate != null).toList()
        ..sort((a, b) => a.maturityDate!.compareTo(b.maturityDate!));

  HandoverSheet withFamilyNote(String? note) {
    final trimmed = note?.trim();
    return HandoverSheet(
      generatedOn: generatedOn,
      groups: groups,
      includesAmounts: includesAmounts,
      closedCount: closedCount,
      familyNote: trimmed == null || trimmed.isEmpty ? null : trimmed,
      claimTypes: claimTypes,
    );
  }
}

/// Builds the [HandoverSheet] from open investments. Amounts come from
/// `lib/core/calculations` (money rule 3).
abstract final class HandoverSheetBuilder {
  static HandoverSheet build({
    required List<InvestmentEntity> investments,
    required List<CashFlowEntity> cashFlows,
    required DateTime asOf,
    required bool includeAmounts,
    Map<String, List<InvestmentValuationSnapshot>>? snapshots,
    String? familyNote,
    bool includeClaimGuidance = false,
  }) {
    // A payment saved with a future date does not count until its day.
    final byInvestment = <String, List<CashFlowEntity>>{};
    for (final cf in SettledCashFlows.upTo(cashFlows, asOf)) {
      byInvestment.putIfAbsent(cf.investmentId, () => []).add(cf);
    }

    final open = investments.where((i) => i.isOpen && !i.isArchived).toList();
    final holdings = [
      for (final i in open)
        _holding(
          i,
          byInvestment[i.id] ?? const [],
          asOf: asOf,
          includeAmounts: includeAmounts,
          snapshots: snapshots,
        ),
    ]..sort(_byMaturity);

    final byPlatform = <String?, List<HandoverHolding>>{};
    for (final h in holdings) {
      byPlatform.putIfAbsent(h.platform, () => []).add(h);
    }
    final named = byPlatform.keys.whereType<String>().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final groups = [
      for (final p in named)
        HandoverGroup(platform: p, holdings: byPlatform[p]!),
      if (byPlatform.containsKey(null))
        HandoverGroup(platform: null, holdings: byPlatform[null]!),
    ];

    final note = familyNote?.trim();
    return HandoverSheet(
      generatedOn: DateTime(asOf.year, asOf.month, asOf.day),
      groups: groups,
      includesAmounts: includeAmounts,
      closedCount: investments.where((i) => i.isClosed && !i.isArchived).length,
      familyNote: note == null || note.isEmpty ? null : note,
      claimTypes: includeClaimGuidance
          ? [
              for (final t in InvestmentType.values)
                if (t != InvestmentType.other &&
                    holdings.any((h) => h.type == t))
                  t,
            ]
          : const [],
    );
  }

  static int _byMaturity(HandoverHolding a, HandoverHolding b) {
    final x = a.maturityDate;
    final y = b.maturityDate;
    if (x == null && y == null) return a.name.compareTo(b.name);
    if (x == null) return 1;
    if (y == null) return -1;
    return x.compareTo(y);
  }

  static HandoverHolding _holding(
    InvestmentEntity i,
    List<CashFlowEntity> flows, {
    required DateTime asOf,
    required bool includeAmounts,
    Map<String, List<InvestmentValuationSnapshot>>? snapshots,
  }) {
    final platform = i.platform?.trim();
    final notes = i.notes?.trim();
    double? invested;
    double? value;
    DateTime? valueDate;
    var estimate = false;
    if (includeAmounts) {
      final sameCurrency = flows.every((f) => f.currency == i.currency);
      if (sameCurrency && flows.isNotEmpty) {
        final principal = flows
            .where(
              (f) =>
                  f.type == CashFlowType.invest ||
                  f.type == CashFlowType.returnFlow,
            )
            .toList();
        final put = FinancialCalculator.calculateTotalInvested(principal);
        final back = FinancialCalculator.calculateTotalReturned(principal);
        invested = FinancialCalculator.roundMoney(put - back);
      }
      final v = CurrentValueCalculator.valuationOf(
        i,
        flows,
        asOf: asOf,
        snapshots: snapshots,
      );
      if (v != null && v.currency == i.currency) {
        value = v.amount;
        valueDate = v.date;
        estimate = v.isEstimate;
      }
    }
    return HandoverHolding(
      name: i.name,
      type: i.type,
      typeLabel: i.typeLabel,
      currency: i.currency,
      platform: platform == null || platform.isEmpty ? null : platform,
      maturityDate: i.calculatedMaturityDate,
      invested: invested,
      currentValue: value,
      valueDate: valueDate,
      valueIsEstimate: estimate,
      autoRenews: i.autoRenewal ?? false,
      details: i.handover,
      notes: !includeAmounts || notes == null || notes.isEmpty ? null : notes,
    );
  }
}
