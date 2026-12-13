import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:inv_tracker/core/utils/financial_year.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

/// What the profit or loss of an investment closed in the year is.
///
/// This is a label for the user's accountant, not tax advice: the app does
/// not know the user's slab, the asset's listing status or the exemptions
/// that apply.
enum ClosingResultKind {
  /// Profit on a fixed-income investment (FD, bond, P2P loan, ...). In India
  /// this is interest, taxed at slab rates, never a capital gain (CALC-09).
  interest,

  /// Profit on any other asset (gold, property, equity, ...).
  capitalGain,

  /// Less came back than went in.
  loss,
}

/// One investment's line in a tax-year statement. Amounts are in the
/// statement's currency.
class TaxYearStatementRow {
  final InvestmentEntity investment;

  /// Money put in during the year (INVEST).
  final double invested;

  /// Interest, dividends, rent and other income received during the year
  /// (INCOME).
  final double income;

  /// Money paid back during the year (RETURN): principal, and for a
  /// cumulative deposit the interest that came with it.
  final double returned;

  /// Fees and charges paid during the year (FEE).
  final double fees;

  /// The day the investment closed, when that is in the year.
  final DateTime? closedOn;

  /// For an investment closed in the year: everything returned minus
  /// everything invested and every fee, over the whole holding. Income was
  /// already reported in the years it was received, so it is left out.
  final double? closingResult;

  final ClosingResultKind? closingResultKind;

  /// Whole months from the first investment to [closedOn].
  final int? heldMonths;

  const TaxYearStatementRow({
    required this.investment,
    required this.invested,
    required this.income,
    required this.returned,
    required this.fees,
    this.closedOn,
    this.closingResult,
    this.closingResultKind,
    this.heldMonths,
  });
}

/// The money that moved in one Indian financial year (money rule 5), per
/// investment, for an accountant.
///
/// It reports cash flows only. It does not invent capital gains from
/// payouts (CALC-09), and it has no XIRR: a year's return needs opening and
/// closing values the app does not keep per year (CALC-10).
class TaxYearStatement {
  /// 1 April of the year.
  final DateTime start;

  /// 1 April of the next year (exclusive).
  final DateTime end;

  /// Investments with money moving in the year, or closed in it, by name.
  final List<TaxYearStatementRow> rows;

  /// The flows dated in the year, oldest first.
  final List<CashFlowEntity> flows;

  const TaxYearStatement({
    required this.start,
    required this.end,
    required this.rows,
    required this.flows,
  });

  double get invested => _sum((r) => r.invested);
  double get income => _sum((r) => r.income);
  double get returned => _sum((r) => r.returned);
  double get fees => _sum((r) => r.fees);

  /// Profit on fixed-income investments closed in the year.
  double get interestOnClosing => _sumKind(ClosingResultKind.interest);

  /// Profit on other investments closed in the year.
  double get capitalGainOnClosing => _sumKind(ClosingResultKind.capitalGain);

  /// Losses (as a negative number) on investments closed in the year.
  double get lossOnClosing => _sumKind(ClosingResultKind.loss);

  double _sum(double Function(TaxYearStatementRow) of) =>
      _roundToPaisa(rows.fold(0.0, (total, row) => total + of(row)));

  double _sumKind(ClosingResultKind kind) => _roundToPaisa(
    rows.fold(
      0.0,
      (total, row) => row.closingResultKind == kind
          ? total + (row.closingResult ?? 0)
          : total,
    ),
  );

  /// Fixed-income types: what they pay over cost is interest.
  static const interestTypes = {
    InvestmentType.fixedDeposit,
    InvestmentType.bonds,
    InvestmentType.p2pLending,
    InvestmentType.invoiceDiscounting,
    InvestmentType.financing,
    InvestmentType.chitFunds,
  };

  /// Builds the statement for the financial year that starts on [fyStart]
  /// (any day in the year works).
  ///
  /// [cashFlows] are every flow of [investments] (active and archived), all
  /// already in one currency (money rule 2). Flows dated after [today] have
  /// not happened and are left out.
  static TaxYearStatement build({
    required DateTime fyStart,
    required List<InvestmentEntity> investments,
    required List<CashFlowEntity> cashFlows,
    required DateTime today,
  }) {
    final start = FinancialYear.startOf(fyStart);
    final end = DateTime(start.year + 1, DateTime.april);
    final settled = SettledCashFlows.upTo(cashFlows, today);

    final byInvestment = <String, List<CashFlowEntity>>{};
    for (final flow in settled) {
      byInvestment.putIfAbsent(flow.investmentId, () => []).add(flow);
    }

    final rows = <TaxYearStatementRow>[];
    for (final investment in investments) {
      final all = byInvestment[investment.id] ?? const <CashFlowEntity>[];
      var invested = 0.0, income = 0.0, returned = 0.0, fees = 0.0;
      var hasFlowInYear = false;
      for (final flow in all) {
        if (!FinancialYear.contains(start, end, flow.date)) continue;
        hasFlowInYear = true;
        switch (flow.type) {
          case CashFlowType.invest:
            invested += flow.amount;
          case CashFlowType.income:
            income += flow.amount;
          case CashFlowType.returnFlow:
            returned += flow.amount;
          case CashFlowType.fee:
            fees += flow.amount;
        }
      }

      final closedOn = _closedOn(investment, all);
      final closedInYear =
          closedOn != null && FinancialYear.contains(start, end, closedOn);
      if (!hasFlowInYear && !closedInYear) continue;

      double? result;
      ClosingResultKind? kind;
      int? heldMonths;
      if (closedInYear) {
        var lifetimeIn = 0.0, lifetimeOut = 0.0;
        DateTime? firstInvest;
        // Only flows up to the end of the year: a later correction must not
        // change a year already filed.
        for (final flow in all) {
          if (!DateTime(
            flow.date.year,
            flow.date.month,
            flow.date.day,
          ).isBefore(end)) {
            continue;
          }
          switch (flow.type) {
            case CashFlowType.invest:
              lifetimeOut += flow.amount;
              if (firstInvest == null || flow.date.isBefore(firstInvest)) {
                firstInvest = flow.date;
              }
            case CashFlowType.fee:
              lifetimeOut += flow.amount;
            case CashFlowType.returnFlow:
              lifetimeIn += flow.amount;
            case CashFlowType.income:
              break;
          }
        }
        result = _roundToPaisa(lifetimeIn - lifetimeOut);
        kind = result < 0
            ? ClosingResultKind.loss
            : interestTypes.contains(investment.type)
            ? ClosingResultKind.interest
            : ClosingResultKind.capitalGain;
        if (firstInvest != null) {
          heldMonths = _wholeMonths(firstInvest, closedOn);
        }
      }

      rows.add(
        TaxYearStatementRow(
          investment: investment,
          invested: _roundToPaisa(invested),
          income: _roundToPaisa(income),
          returned: _roundToPaisa(returned),
          fees: _roundToPaisa(fees),
          closedOn: closedInYear ? closedOn : null,
          closingResult: result,
          closingResultKind: kind,
          heldMonths: heldMonths,
        ),
      );
    }
    rows.sort(
      (a, b) => a.investment.name.toLowerCase().compareTo(
        b.investment.name.toLowerCase(),
      ),
    );

    // Only flows of the listed investments, so the two files reconcile.
    final known = {for (final i in investments) i.id};
    final inYear = [
      for (final flow in settled)
        if (known.contains(flow.investmentId) &&
            FinancialYear.contains(start, end, flow.date))
          flow,
    ]..sort((a, b) => a.date.compareTo(b.date));

    return TaxYearStatement(start: start, end: end, rows: rows, flows: inYear);
  }

  /// The financial years that have at least one settled flow, newest first.
  static List<DateTime> yearsWithFlows(
    Iterable<CashFlowEntity> cashFlows,
    DateTime today,
  ) {
    final years = {
      for (final flow in SettledCashFlows.upTo(cashFlows, today))
        FinancialYear.startOf(flow.date),
    }.toList()..sort((a, b) => b.compareTo(a));
    return years;
  }

  /// When a closed investment closed, date-only, or null while it is open.
  ///
  /// The money decides the year, not the moment the user tapped close
  /// (`closedAt` is a server timestamp and can be days or years late): the
  /// last RETURN, else the last flow. `closedAt` is used only when there are
  /// no flows.
  static DateTime? _closedOn(
    InvestmentEntity investment,
    List<CashFlowEntity> flows,
  ) {
    if (investment.status != InvestmentStatus.closed) return null;
    DateTime? latest(Iterable<CashFlowEntity> of) => of.isEmpty
        ? null
        : of.map((f) => f.date).reduce((a, b) => a.isAfter(b) ? a : b);
    final last =
        latest(flows.where((f) => f.type == CashFlowType.returnFlow)) ??
        latest(flows) ??
        investment.closedAt;
    if (last == null) return null;
    return DateTime(last.year, last.month, last.day);
  }

  /// The investments a statement for the year starting [fyStart] covers:
  /// those with a settled flow in the year or that closed in it. Lets the
  /// caller convert only the flows it needs, so a missing rate on an
  /// unrelated old flow does not block the export.
  static Set<String> coveredInvestmentIds({
    required DateTime fyStart,
    required List<InvestmentEntity> investments,
    required List<CashFlowEntity> cashFlows,
    required DateTime today,
  }) {
    final start = FinancialYear.startOf(fyStart);
    final end = DateTime(start.year + 1, DateTime.april);
    final byInvestment = <String, List<CashFlowEntity>>{};
    for (final flow in SettledCashFlows.upTo(cashFlows, today)) {
      byInvestment.putIfAbsent(flow.investmentId, () => []).add(flow);
    }
    return {
      for (final investment in investments)
        if (_covers(
          investment,
          byInvestment[investment.id] ?? const [],
          start,
          end,
        ))
          investment.id,
    };
  }

  /// The investments whose closing result belongs to the year starting
  /// [fyStart] (they closed in it). Their earlier INVEST, RETURN and FEE
  /// flows are needed to work the result out.
  static Set<String> closingInYearIds({
    required DateTime fyStart,
    required List<InvestmentEntity> investments,
    required List<CashFlowEntity> cashFlows,
    required DateTime today,
  }) {
    final start = FinancialYear.startOf(fyStart);
    final end = DateTime(start.year + 1, DateTime.april);
    final byInvestment = <String, List<CashFlowEntity>>{};
    for (final flow in SettledCashFlows.upTo(cashFlows, today)) {
      byInvestment.putIfAbsent(flow.investmentId, () => []).add(flow);
    }
    return {
      for (final investment in investments)
        if (_closedOn(investment, byInvestment[investment.id] ?? const [])
            case final closedOn?
            when FinancialYear.contains(start, end, closedOn))
          investment.id,
    };
  }

  static bool _covers(
    InvestmentEntity investment,
    List<CashFlowEntity> flows,
    DateTime start,
    DateTime end,
  ) {
    if (flows.any((f) => FinancialYear.contains(start, end, f.date))) {
      return true;
    }
    final closedOn = _closedOn(investment, flows);
    return closedOn != null && FinancialYear.contains(start, end, closedOn);
  }

  static int _wholeMonths(DateTime from, DateTime to) {
    var months = (to.year - from.year) * 12 + to.month - from.month;
    if (to.day < from.day) months--;
    return months < 0 ? 0 : months;
  }

  static double _roundToPaisa(double amount) =>
      (amount * 100).roundToDouble() / 100;
}
