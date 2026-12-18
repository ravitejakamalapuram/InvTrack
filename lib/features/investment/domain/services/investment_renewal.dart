import 'package:inv_tracker/core/calculations/investment_projector.dart';
import 'package:inv_tracker/core/config/app_constants.dart';
import 'package:inv_tracker/core/error/app_exception.dart';
import 'package:inv_tracker/core/utils/money_precision.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/investment/domain/models/investment_form_config.dart';

/// Renewing a matured deposit for another term, in the same investment.
///
/// The renewal is recorded on the maturity day as a RETURN of what matured
/// and an INVEST of what was renewed, and that day becomes the new start
/// date. XIRR and paid-in capital (MOIC, absolute return) net the same-day
/// pair (CALC-07). The gross "Invested" total (hero, cards, Cash Out) does
/// not, so it grows by the renewed amount. A manual current value is cleared,
/// and the estimate restarts from the renewed amount at the new rate.
class InvestmentRenewal {
  /// The investment with the new term: start date, tenure, maturity date and
  /// rate, and no manual current value. Everything else is kept.
  final InvestmentEntity renewed;

  /// RETURN of what the deposit paid at maturity.
  final CashFlowEntity payout;

  /// INVEST of what was renewed.
  final CashFlowEntity reinvest;

  const InvestmentRenewal._({
    required this.renewed,
    required this.payout,
    required this.reinvest,
  });

  /// Longest tenure accepted, in months (100 years).
  static const maxTenureMonths = 1200;

  /// Whether a RETURN is already recorded on or after the maturity day. A
  /// renewal would then record the payout a second time.
  static bool hasPayoutRecorded(
    InvestmentEntity investment,
    Iterable<CashFlowEntity> flows,
  ) {
    final maturity = investment.maturityDate;
    if (maturity == null) return false;
    final day = _dateOnly(maturity);
    return flows.any(
      (cf) =>
          cf.investmentId == investment.id &&
          cf.type == CashFlowType.returnFlow &&
          !_dateOnly(cf.date).isBefore(day),
    );
  }

  /// Whether [investment] can be renewed on [today]: an open, not archived
  /// investment of a type that renews (a fixed deposit), on or after its
  /// maturity day. Dates compare as dates (money rule 5).
  static bool canRenew(InvestmentEntity investment, {required DateTime today}) {
    final maturity = investment.maturityDate;
    // A record whose currency was assumed is stamped only after the user
    // confirms it (A03-F1), so new flows are not written to it yet.
    return investment.isOpen &&
        !investment.isArchived &&
        !investment.currencyAssumed &&
        InvestmentFormConfig.forType(investment.type).showAutoRenewal &&
        maturity != null &&
        !_dateOnly(maturity).isAfter(_dateOnly(today));
  }

  /// The renewal of [investment] for [tenureMonths] at [ratePercent] a year,
  /// with [maturityAmount] paid at maturity and [renewedAmount] renewed, both
  /// in the investment's currency. [newId] makes the cash flow ids.
  ///
  /// Throws [ValidationException] when the investment cannot be renewed on
  /// [now], or for an amount that is not positive, finite and under the
  /// maximum, a rate outside (0, 100] or a tenure outside 1 to
  /// [maxTenureMonths]. Messages never carry an amount (money rule 7).
  static InvestmentRenewal plan({
    required InvestmentEntity investment,
    required double maturityAmount,
    required double renewedAmount,
    required double ratePercent,
    required int tenureMonths,
    required DateTime now,
    required String Function() newId,
    Iterable<CashFlowEntity> existingFlows = const [],
    String? note,
  }) {
    if (hasPayoutRecorded(investment, existingFlows)) {
      throw ValidationException(
        userMessage:
            'A payout is already recorded for this maturity. Record the new '
            'deposit instead of renewing.',
        technicalMessage: 'Renewal refused: payout already recorded',
      );
    }
    if (!canRenew(investment, today: now)) {
      throw ValidationException(
        userMessage: 'This investment cannot be renewed yet.',
        technicalMessage: 'Renewal refused: not an open, matured deposit',
      );
    }
    final currency = investment.currency;
    final paid = _amount(maturityAmount, currency);
    final again = _amount(renewedAmount, currency);
    if (!ratePercent.isFinite || ratePercent <= 0 || ratePercent > 100) {
      throw ValidationException(
        userMessage: 'Enter a rate above 0% and up to 100%.',
        technicalMessage: 'Renewal refused: rate out of range',
      );
    }
    if (tenureMonths < 1 || tenureMonths > maxTenureMonths) {
      throw ValidationException(
        userMessage: 'Enter a tenure of 1 to $maxTenureMonths months.',
        technicalMessage: 'Renewal refused: tenure out of range',
      );
    }

    final day = _dateOnly(investment.maturityDate!);
    final trimmed = note?.trim();
    final notes = trimmed == null || trimmed.isEmpty ? null : trimmed;
    CashFlowEntity flow(CashFlowType type, double amount) => CashFlowEntity(
      id: newId(),
      investmentId: investment.id,
      date: day,
      type: type,
      amount: amount,
      notes: notes,
      createdAt: now,
      currency: currency,
    );

    return InvestmentRenewal._(
      renewed: investment.copyWith(
        startDate: day,
        tenureMonths: tenureMonths,
        maturityDate: InvestmentProjector.calculateMaturityDate(
          startDate: day,
          tenureMonths: tenureMonths,
        ),
        expectedRate: ratePercent,
        updatedAt: now,
        // The user's value is of the old term; it would count what the
        // payout already returned a second time. The estimate takes over.
        clearCurrentValue: true,
      ),
      payout: flow(CashFlowType.returnFlow, paid),
      reinvest: flow(CashFlowType.invest, again),
    );
  }

  static double _amount(double amount, String currency) {
    if (!amount.isFinite || amount <= 0) {
      throw ValidationException(
        userMessage: 'Amount must be greater than zero.',
        technicalMessage: 'Renewal refused: amount not positive',
      );
    }
    final rounded = MoneyPrecision.round(amount, currencyCode: currency);
    if (rounded <= 0 || rounded >= ValidationConstants.maxAmount) {
      throw ValidationException(
        userMessage: rounded <= 0
            ? 'Amount must be greater than zero.'
            : 'Amount is too large.',
        technicalMessage: 'Renewal refused: amount out of range',
      );
    }
    return rounded;
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
