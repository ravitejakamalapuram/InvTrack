import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/calculations/upcoming_events.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

/// What the Android home-screen widget shows.
enum HomeWidgetState {
  /// Nobody is signed in: the widget asks the user to open the app.
  signedOut,

  /// Privacy mode is on: the widget shows no amount and no name.
  hidden,

  /// Figures may be shown (each can still be missing).
  ready,
}

/// The few strings the home-screen widget draws, built from the portfolio.
///
/// Pure and UI-free. Only [ready] carries data; for [signedOut] and [hidden]
/// nothing about the portfolio is built at all, so there is nothing to leak or
/// to forget to mask (money rule 8).
class HomeWidgetSnapshot {
  final HomeWidgetState state;

  /// Total current value of open investments in the base currency, or null
  /// when it cannot be stated honestly (money rule 4).
  final String? netWorth;

  /// "Name · 14 Jan" for the next payout or maturity, or null. Never an
  /// amount.
  final String? next;

  const HomeWidgetSnapshot._(this.state, {this.netWorth, this.next});

  static const signedOut = HomeWidgetSnapshot._(HomeWidgetState.signedOut);
  static const hidden = HomeWidgetSnapshot._(HomeWidgetState.hidden);

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// The map sent to the Android side; keys with no value are left out.
  Map<String, String> toMap() => {
    'state': state.name,
    'netWorth': ?netWorth,
    'next': ?next,
  };

  factory HomeWidgetSnapshot.build({
    required bool signedIn,
    required bool privacyMode,
    required Iterable<InvestmentEntity> investments,
    required Iterable<CashFlowEntity> cashFlows,
    required Iterable<InvestmentValuationSnapshot> snapshots,
    required String baseCurrency,
    required DateTime today,
  }) {
    if (!signedIn) return signedOut;
    if (privacyMode) return hidden;

    final open = [
      for (final i in investments)
        if (!i.isArchived && i.status == InvestmentStatus.open) i,
    ];
    final flows = cashFlows.toList();
    final bySnapshots = <String, List<InvestmentValuationSnapshot>>{};
    for (final s in snapshots) {
      (bySnapshots[s.investmentId] ??= []).add(s);
    }

    // One missing or foreign-currency value makes the total unknown: a partial
    // sum would understate it, and an unconverted one would carry the wrong
    // symbol (money rules 2 and 4).
    double total = 0;
    var known = open.isNotEmpty;
    for (final inv in open) {
      final v = CurrentValueCalculator.valuationOf(
        inv,
        flows.where((f) => f.investmentId == inv.id).toList(),
        asOf: today,
        snapshots: bySnapshots,
      );
      if (v == null || v.currency != baseCurrency || !v.amount.isFinite) {
        known = false;
        break;
      }
      total += v.amount;
    }

    final event = UpcomingEvents.build(
      investments: open,
      cashFlows: flows,
      today: today,
    ).next;
    String? next;
    if (event != null) {
      final name = open.firstWhere((i) => i.id == event.investmentId).name;
      next = '$name · ${event.date.day} ${_months[event.date.month - 1]}';
    }

    return HomeWidgetSnapshot._(
      HomeWidgetState.ready,
      netWorth: known
          ? formatCurrencyForCode(total, baseCurrency, decimalDigits: 0)
          : null,
      next: next,
    );
  }
}
