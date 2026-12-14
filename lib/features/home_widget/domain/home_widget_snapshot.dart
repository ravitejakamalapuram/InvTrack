import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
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

  /// The portfolio could not be read: the widget drops its figures and asks
  /// the user to open the app, rather than keep showing old ones unmarked.
  unavailable,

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

  /// The next payouts and maturities, earliest first, at most [maxUpcoming].
  /// Names and dates only, never an amount.
  final List<HomeWidgetEvent> upcoming;

  /// Open investments with no current value. It explains a "—" net worth.
  final int awaitingValue;

  /// Open investments whose maturity date has passed. The user may want to
  /// close them or record the payout.
  final int maturedOpen;

  /// Date-only maturity dates still ahead. The phone counts the ones that pass
  /// while the app is closed, so "matured, still open" stays right.
  final List<DateTime> maturities;

  const HomeWidgetSnapshot._(
    this.state, {
    this.netWorth,
    this.upcoming = const [],
    this.awaitingValue = 0,
    this.maturedOpen = 0,
    this.maturities = const [],
  });

  /// How many events are stored. The widget shows three; the rest let the
  /// phone pick the next three when some pass while the app is closed.
  static const maxStored = 10;

  static const signedOut = HomeWidgetSnapshot._(HomeWidgetState.signedOut);
  static const hidden = HomeWidgetSnapshot._(HomeWidgetState.hidden);
  static const unavailable = HomeWidgetSnapshot._(HomeWidgetState.unavailable);

  /// The map sent to the Android side; keys with no value are left out.
  Map<String, String> toMap() => {
    'state': state.name,
    'netWorth': ?netWorth,
    if (awaitingValue > 0) 'awaiting': '$awaitingValue',
    if (maturedOpen > 0) 'matured': '$maturedOpen',
    if (maturities.isNotEmpty) 'maturities': maturities.map(_iso).join(','),
    // The date is sent as yyyy-MM-dd: the Android side words the countdown
    // ("in 32 days") and the day-month in the phone's language.
    for (var i = 0; i < upcoming.length; i++) ...{
      'name${i + 1}': upcoming[i].name,
      'date${i + 1}': upcoming[i].isoDate,
    },
  };

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Compact, in the currency's own number style (lakh and crore for INR).
  /// A currency we have no symbol for is shown by its code, never by another
  /// currency's symbol.
  static String _formatAmount(double amount, String currency, String locale) {
    final symbol = getValidCurrencyCodes().contains(currency)
        ? getCurrencySymbol(currency)
        : currency;
    return formatCompactCurrency(amount, symbol: symbol, locale: locale);
  }

  factory HomeWidgetSnapshot.build({
    required bool signedIn,
    required bool privacyMode,
    required Iterable<InvestmentEntity> investments,
    required Iterable<CashFlowEntity> cashFlows,
    required Iterable<InvestmentValuationSnapshot> snapshots,
    required String baseCurrency,
    required String locale,
    required DateTime today,
  }) {
    if (!signedIn) return signedOut;
    if (privacyMode) return hidden;

    final open = [
      for (final i in investments)
        if (!i.isArchived && i.status == InvestmentStatus.open) i,
    ];
    final flows = cashFlows.toList();
    // A payout dated in the future has not happened: it must not reduce the
    // value, but the calendar below still lists it.
    final settled = SettledCashFlows.upTo(flows, today);
    final bySnapshots = <String, List<InvestmentValuationSnapshot>>{};
    for (final s in snapshots) {
      (bySnapshots[s.investmentId] ??= []).add(s);
    }

    // One missing or foreign-currency value makes the total unknown: a partial
    // sum would understate it, and an unconverted one would carry the wrong
    // symbol (money rules 2 and 4).
    double total = 0;
    var known = open.isNotEmpty;
    var awaiting = 0;
    for (final inv in open) {
      final v = CurrentValueCalculator.valuationOf(
        inv,
        settled.where((f) => f.investmentId == inv.id).toList(),
        asOf: today,
        snapshots: bySnapshots,
      );
      if (v == null) awaiting++;
      if (v == null || v.currency != baseCurrency || !v.amount.isFinite) {
        known = false;
        continue;
      }
      total += v.amount;
    }

    final names = {for (final i in open) i.id: i.name};
    final calendar = UpcomingEvents.build(
      investments: open,
      cashFlows: flows,
      today: today,
    );
    final events = calendar.upcoming.take(maxStored);

    return HomeWidgetSnapshot._(
      HomeWidgetState.ready,
      netWorth: known ? _formatAmount(total, baseCurrency, locale) : null,
      awaitingValue: awaiting,
      maturedOpen: calendar.matured.length,
      maturities: [
        for (final e in calendar.upcoming)
          if (e.kind == UpcomingEventKind.maturity) e.date,
      ].take(maxStored * 2).toList(),
      upcoming: [
        for (final e in events)
          HomeWidgetEvent(name: names[e.investmentId] ?? '', date: e.date),
      ],
    );
  }
}

/// One dated line of the widget: an investment name and a date.
class HomeWidgetEvent {
  final String name;

  /// Date only.
  final DateTime date;

  const HomeWidgetEvent({required this.name, required this.date});

  String get isoDate => HomeWidgetSnapshot._iso(date);
}
