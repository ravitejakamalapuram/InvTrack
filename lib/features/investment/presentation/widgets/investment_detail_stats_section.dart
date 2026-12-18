import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/calculations/investment_projector.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/core/utils/date_utils.dart';
import 'package:inv_tracker/core/utils/number_format_utils.dart';
import 'package:inv_tracker/core/widgets/compact_amount_text.dart';
import 'package:inv_tracker/core/widgets/glass_card.dart';
import 'package:inv_tracker/core/widgets/privacy_mask.dart';
import 'package:inv_tracker/core/widgets/spread_row.dart';
import 'package:inv_tracker/core/widgets/stat_columns.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_stats.dart';
import 'package:inv_tracker/features/investment/presentation/utils/return_display.dart';
import 'package:inv_tracker/features/investment/presentation/utils/xirr_viewed_logger.dart';
import 'package:inv_tracker/core/widgets/metric_with_tooltip.dart';
import 'package:inv_tracker/features/investment/domain/entities/unit_holding.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/holding_text.dart';
import 'package:inv_tracker/features/investment/domain/services/investment_renewal.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Stats section widget for investment detail screen.
/// Displays net position, cash flow summary, XIRR/MOIC, and maturity info.
class InvestmentDetailStatsSection extends ConsumerWidget {
  final InvestmentStats stats;
  final InvestmentEntity investment;
  final bool isDark;
  final NumberFormat currencyFormat;
  final bool isPrivacyMode;

  /// Opens the editor for the investment's current value, or null to offer
  /// none.
  final VoidCallback? onUpdateCurrentValue;

  /// Opens the value history; null while dated values are off.
  final VoidCallback? onViewValueHistory;

  /// Closes the investment (the screen asks first). With [onRecordPayout], it
  /// is offered when an open investment is more than a week past maturity.
  final VoidCallback? onMarkClosed;

  /// Opens the add cash flow screen, offered beside [onMarkClosed].
  final VoidCallback? onRecordPayout;

  /// Opens the renew sheet, offered from the maturity day on a deposit that
  /// can be renewed (see InvestmentRenewal.canRenew).
  final VoidCallback? onRenew;

  /// Weight x price behind the current value, when it was entered that way.
  final UnitHolding? currentHolding;

  /// The moment the maturity card counts from; the real clock when null. Only
  /// the golden gallery passes one, so its picture does not change daily.
  final DateTime? now;

  const InvestmentDetailStatsSection({
    super.key,
    required this.stats,
    required this.investment,
    required this.isDark,
    required this.currencyFormat,
    required this.isPrivacyMode,
    this.onUpdateCurrentValue,
    this.onViewValueHistory,
    this.onMarkClosed,
    this.onRecordPayout,
    this.onRenew,
    this.currentHolding,
    this.now,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isPositive = stats.netCashFlow >= 0;
    final display = ReturnDisplay.resolve(
      stats: stats,
      openStats: investment.isOpen ? stats : null,
    );
    logXirrViewedOnce(
      ref,
      surface: XirrSurface.investmentDetail,
      display: display,
      isHidden: isPrivacyMode,
    );
    final hasReturnFigure =
        display.kind == ReturnDisplayKind.annualised ||
        display.kind == ReturnDisplayKind.shortHolding;
    final xirr = stats.xirr;
    final returnIsPositive = display.kind == ReturnDisplayKind.shortHolding
        ? stats.absoluteReturn >= 0
        : xirr != null && xirr >= 0;
    final projection =
        display.kind == ReturnDisplayKind.awaitingFirstPayout ||
            (investment.isOpen &&
                stats.totalReturned == 0 &&
                stats.currentValueIsEstimate)
        ? _projectedMaturityText(l10n)
        : null;
    // An archived investment cannot be closed from here.
    final paidBackHint = investment.isArchived
        ? null
        : display.paidBackHint(l10n);
    final moicText = formatMultiplier(stats.moic);
    // The annualised rate is a return figure: hide it in privacy mode like the
    // primary value. The hint is not sensitive. No holding period while MOIC
    // waits for a current value.
    final xirrSubtitle = isPrivacyMode && !display.isAwaitingValue
        ? null
        : display.secondaryText(l10n);
    final moicSubtitle = display.isAwaitingValue
        ? null
        : stats.durationFormatted;

    return Column(
      children: [
        // Net Position Hero Card
        _buildNetPositionCard(context, isPositive, display),
        if (investment.isOpen) ...[
          const SizedBox(height: 10),
          _CurrentValueCard(
            stats: stats,
            isDark: isDark,
            currencyFormat: currencyFormat,
            isPrivacyMode: isPrivacyMode,
            onUpdate: onUpdateCurrentValue,
            onHistory: onViewValueHistory,
            holding: currentHolding,
            currency: investment.currency,
          ),
        ],
        for (final caption in [?projection, ?paidBackHint]) ...[
          const SizedBox(height: 6),
          Text(
            caption,
            style: AppTypography.small.copyWith(
              color: isDark
                  ? AppColors.neutral400Dark
                  : AppColors.neutral500Light,
            ),
          ),
        ],
        const SizedBox(height: 10),
        // Cash Out and Cash In row
        _buildCashFlowSummaryCard(),
        if (stats.hasData) ...[
          const SizedBox(height: 6),
          // Money out is gross and includes fees; MOIC and return % count
          // reinvested payouts once (paid-in capital).
          Text(
            stats.hasReinvestedPayouts
                ? l10n.moneyOutIncludesFeesReinvested
                : l10n.moneyOutIncludesFees,
            style: AppTypography.small.copyWith(color: _neutralColor),
          ),
        ],
        const SizedBox(height: 10),
        // XIRR and MOIC: two tiles that share a top, a height and the baseline
        // of their values, whatever the label or note says.
        StatColumns(
          align: StatColumnsAlign.center,
          gap: 10,
          tileBuilder: (context, index) => GlassCard(
            padding: EdgeInsets.zero,
            child: const SizedBox.expand(),
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          columns: [
            _statColumn(
              label: display.metricLabel(l10n),
              tooltip: display.metricTooltip(l10n),
              value: display.primaryText(l10n),
              color: !hasReturnFigure
                  ? _neutralColor
                  : returnIsPositive
                  ? (isDark ? AppColors.graphCyan : AppColors.graphCyanLight)
                  : (isDark ? AppColors.errorDark : AppColors.errorLight),
              subtitle: xirrSubtitle,
              semanticsLabel: display.isSoFar && hasReturnFigure
                  ? display.semanticsFigure(
                      l10n,
                      _withSubtitle(
                        '${display.metricLabel(l10n, qualified: false)}: '
                        '${isPrivacyMode ? l10n.hiddenPercentage : display.primaryText(l10n)}',
                        xirrSubtitle,
                      ),
                    )
                  : null,
            ),
            _statColumn(
              label: display.moicLabel(l10n),
              tooltip: l10n.moicTooltip,
              value: display.isAwaitingValue ? ReturnDisplay.dash : moicText,
              color: isDark
                  ? AppColors.graphPurple
                  : AppColors.graphPurpleLight,
              subtitle: moicSubtitle,
              // A multiple is not a percentage: it keeps the neutral hidden
              // string the Overview quick-stats tile uses.
              semanticsLabel: display.isSoFar
                  ? display.semanticsFigure(
                      l10n,
                      _withSubtitle(
                        '${l10n.moicLabel}: '
                        '${isPrivacyMode ? l10n.hiddenAmount : moicText}',
                        moicSubtitle == null ? null : _spokenDuration(l10n),
                      ),
                    )
                  : null,
            ),
          ],
        ),
        // Maturity date card (if applicable)
        if (investment.hasMaturityDate) ...[
          const SizedBox(height: 10),
          _MaturityCard(
            maturityDate: investment.maturityDate!,
            onMarkClosed: investment.isOpen && !investment.isArchived
                ? onMarkClosed
                : null,
            onRecordPayout: investment.isOpen && !investment.isArchived
                ? onRecordPayout
                : null,
            onRenew:
                InvestmentRenewal.canRenew(
                  investment,
                  today: now ?? DateTime.now(),
                )
                ? onRenew
                : null,
            isDark: isDark,
            now: now,
          ),
        ],
      ],
    );
  }

  Color get _neutralColor =>
      isDark ? AppColors.neutral400Dark : AppColors.neutral500Light;

  /// One XIRR / MOIC figure for [StatColumns]: the label, the value in
  /// [color], and the subtitle under the value.
  ///
  /// [semanticsLabel] is what a screen reader says instead of the texts, when
  /// they need more than the label and the value.
  StatColumn _statColumn({
    required String label,
    required String value,
    required Color color,
    String? subtitle,
    String? semanticsLabel,
    String? tooltip,
  }) {
    final labelStyle = AppTypography.small.copyWith(
      color: isDark ? AppColors.neutral400Dark : AppColors.neutral500Light,
      fontSize: 11,
    );
    final valueStyle = AppTypography.bodyMedium.copyWith(
      color: color,
      fontWeight: FontWeight.w700,
    );
    return StatColumn(
      labelText: label,
      label: tooltip == null
          ? Text(label, style: labelStyle)
          : MetricWithTooltip(
              label: label,
              tooltip: tooltip,
              labelStyle: labelStyle,
              iconSize: 12,
              iconColor: labelStyle.color,
            ),
      value: isPrivacyMode
          ? MaskedAmountText(text: value, style: valueStyle)
          : Text(value, style: valueStyle),
      note: subtitle == null
          ? null
          : Text(
              subtitle,
              style: AppTypography.small.copyWith(
                color: isDark
                    ? AppColors.neutral500Dark
                    : AppColors.neutral400Light,
                fontSize: 10,
              ),
            ),
      semanticsLabel: semanticsLabel,
    );
  }

  /// [figure] followed by the card's visible subtitle, which a card that
  /// replaces its texts with one semantics label would otherwise drop.
  /// The holding period as a screen reader should say it, in place of the
  /// short visible form ("1.0y", "<1mo").
  String? _spokenDuration(AppLocalizations l10n) {
    final years = stats.durationYears;
    if (years == null) return null;
    if (years < 0.08) return l10n.durationSpokenUnderMonth;
    if (years < 1) return l10n.durationSpokenMonths((years * 12).round());
    return l10n.durationSpokenYears(years.toStringAsFixed(1));
  }

  static String _withSubtitle(String figure, String? subtitle) =>
      subtitle == null ? figure : '$figure, $subtitle';

  /// "Projected at maturity ₹1,23,144 (7.19% p.a.)" for an open investment
  /// that has not paid out yet, when its rate and tenure are known. Periodic
  /// payouts are skipped: their interest is paid out, not compounded.
  /// The principal is the INVEST total: fees do not earn interest. With no
  /// tenure in months, the days from start to maturity date are used.
  String? _projectedMaturityText(AppLocalizations l10n) {
    if (isPrivacyMode ||
        investment.interestPayoutMode == InterestPayoutMode.periodic) {
      return null;
    }
    final summary = InvestmentProjector.getProjectionSummary(
      principal: stats.principal,
      annualRate: investment.expectedRate,
      tenureMonths: investment.tenureMonths,
      tenureDays: InvestmentProjector.tenureDaysBetween(
        investment.startDate,
        investment.maturityDate,
      ),
      compounding: investment.compoundingFrequency,
      type: investment.type,
    );
    if (summary == null) return null;
    return l10n.projectedAtMaturity(
      currencyFormat.format(summary.maturityValue),
      formatPercent(summary.effectiveRate, decimals: 2),
    );
  }

  Widget _buildNetPositionCard(
    BuildContext context,
    bool isPositive,
    ReturnDisplay display,
  ) {
    final l10n = AppLocalizations.of(context);
    final status = display.statusLabel(l10n);
    // Neutral while the investment has no terminal value: a negative net
    // cash flow is money still invested, not a loss.
    final accent = status != null
        ? _neutralColor
        : isPositive
        ? (isDark ? AppColors.successDark : AppColors.successLight)
        : (isDark ? AppColors.errorDark : AppColors.errorLight);
    // The disc behind the icon is tinted with the brighter hue.
    final accentTint = status != null
        ? _neutralColor
        : isPositive
        ? (isDark ? AppColors.successDark : AppColors.successTintLight)
        : (isDark ? AppColors.errorDark : AppColors.dangerTintLight);
    final netPositionStyle = AppTypography.h2.copyWith(
      color: isDark ? Colors.white : AppColors.neutral900Light,
      fontWeight: FontWeight.w700,
    );

    return GlassCard(
      padding: const EdgeInsets.all(16),
      // The badge drops below the amount at large text sizes instead of
      // overflowing.
      child: SpreadRow(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accentTint.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  status != null
                      ? Icons.hourglass_top_rounded
                      : isPositive
                      ? Icons.trending_up_rounded
                      : Icons.trending_down_rounded,
                  size: 28,
                  color: accent,
                ),
              ),
              const SizedBox(width: 14),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MetricWithTooltip(
                      label: investment.isOpen
                          ? l10n.netCashFlowSoFar
                          : l10n.netPosition,
                      tooltip: l10n.netPositionTooltip,
                      labelStyle: AppTypography.small.copyWith(
                        color: isDark
                            ? AppColors.neutral400Dark
                            : AppColors.neutral500Light,
                      ),
                      iconColor: isDark
                          ? AppColors.neutral400Dark
                          : AppColors.neutral500Light,
                    ),
                    const SizedBox(height: 4),
                    isPrivacyMode
                        ? MaskedAmountText(
                            text: currencyFormat.formatSmart(stats.netCashFlow),
                            style: netPositionStyle,
                          )
                        : CompactAmountText(
                            amount: stats.netCashFlow,
                            compactText: currencyFormat.formatSmart(
                              stats.netCashFlow,
                            ),
                            currencySymbol: currencyFormat.currencySymbol,
                            locale: currencyFormat.locale,
                            style: netPositionStyle,
                          ),
                  ],
                ),
              ),
            ],
          ),
          // Return percentage badge
          _buildReturnBadge(isPositive, status, display.badgeText(l10n)),
        ],
      ),
    );
  }

  Widget _buildReturnBadge(bool isPositive, String? status, String text) {
    if (status != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: _neutralColor.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          status,
          style: AppTypography.small.copyWith(
            color: _neutralColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (isPrivacyMode) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const MaskedAmountText(text: '••••'),
      );
    }

    final color = isPositive
        ? (isDark ? AppColors.successDark : AppColors.successLight)
        : (isDark ? AppColors.errorDark : AppColors.errorLight);
    // The badge is tinted with the brighter hue: on a tint of the deeper text
    // colour the figure would be 4.34:1 (green) or 4.38:1 (red).
    final tint = isPositive
        ? (isDark ? AppColors.successDark : AppColors.successTintLight)
        : (isDark ? AppColors.errorDark : AppColors.dangerTintLight);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: AppTypography.bodyMedium.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildCashFlowSummaryCard() {
    final cashFlowStyle = AppTypography.bodyMedium.copyWith(
      color: isDark ? Colors.white : AppColors.neutral900Light,
      fontWeight: FontWeight.w600,
    );

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: SpreadRow(
        children: [
          // Cash out and cash in stay together; at large text sizes "in" drops
          // below "out" instead of overflowing.
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Cash Out
                  Icon(
                    Icons.arrow_upward_rounded,
                    size: 16,
                    color: isDark ? AppColors.errorDark : AppColors.errorLight,
                  ),
                  const SizedBox(width: 4),
                  isPrivacyMode
                      ? MaskedAmountText(
                          text: currencyFormat.formatCompact(
                            stats.totalInvested,
                          ),
                          style: cashFlowStyle,
                        )
                      : CompactAmountText(
                          amount: stats.totalInvested,
                          compactText: currencyFormat.formatCompact(
                            stats.totalInvested,
                          ),
                          currencySymbol: currencyFormat.currencySymbol,
                          locale: currencyFormat.locale,
                          style: cashFlowStyle,
                        ),
                  Text(
                    ' out',
                    style: AppTypography.small.copyWith(
                      color: isDark
                          ? AppColors.neutral400Dark
                          : AppColors.neutral500Light,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Cash In
                  Icon(
                    Icons.arrow_downward_rounded,
                    size: 16,
                    color: isDark
                        ? AppColors.successDark
                        : AppColors.successLight,
                  ),
                  const SizedBox(width: 4),
                  isPrivacyMode
                      ? MaskedAmountText(
                          text: currencyFormat.formatCompact(
                            stats.totalReturned,
                          ),
                          style: cashFlowStyle,
                        )
                      : CompactAmountText(
                          amount: stats.totalReturned,
                          compactText: currencyFormat.formatCompact(
                            stats.totalReturned,
                          ),
                          currencySymbol: currencyFormat.currencySymbol,
                          locale: currencyFormat.locale,
                          style: cashFlowStyle,
                        ),
                  Text(
                    ' in',
                    style: AppTypography.small.copyWith(
                      color: isDark
                          ? AppColors.neutral400Dark
                          : AppColors.neutral500Light,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Text(
            '${stats.cashFlowCount} txns',
            style: AppTypography.small.copyWith(
              color: isDark
                  ? AppColors.neutral400Dark
                  : AppColors.neutral500Light,
            ),
          ),
        ],
      ),
    );
  }
}

/// What an open investment is worth today, how that value was obtained, and
/// a button to add or update the user's own value.
class _CurrentValueCard extends StatelessWidget {
  final InvestmentStats stats;
  final bool isDark;
  final NumberFormat currencyFormat;
  final bool isPrivacyMode;
  final VoidCallback? onUpdate;
  final VoidCallback? onHistory;
  final UnitHolding? holding;
  final String currency;

  const _CurrentValueCard({
    required this.stats,
    required this.isDark,
    required this.currencyFormat,
    required this.isPrivacyMode,
    required this.onUpdate,
    required this.onHistory,
    required this.holding,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final value = stats.currentValue;
    final mutedColor = isDark
        ? AppColors.neutral400Dark
        : AppColors.neutral500Light;
    final amountText = value == null ? null : currencyFormat.format(value);
    final basis = _basis(l10n, value);
    final holdingLine = holding == null
        ? null
        : holdingText(l10n, holding!, currency);
    final semanticsLabel = isPrivacyMode && value != null
        ? l10n.currentValueHidden
        : [l10n.currentValueLabel, ?amountText, basis].join(', ');

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: SpreadRow(
        children: [
          Semantics(
            container: true,
            label: semanticsLabel,
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.currentValueLabel,
                    style: AppTypography.small.copyWith(color: mutedColor),
                  ),
                  if (amountText != null) ...[
                    const SizedBox(height: 2),
                    MaskedAmountText(
                      text: amountText,
                      style: AppTypography.bodyMedium.copyWith(
                        color: isDark
                            ? Colors.white
                            : AppColors.neutral900Light,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (holdingLine != null)
                    MaskedAmountText(
                      text: holdingLine,
                      style: AppTypography.small.copyWith(color: mutedColor),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    basis,
                    style: AppTypography.small.copyWith(color: mutedColor),
                  ),
                ],
              ),
            ),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (onHistory != null)
                TextButton(
                  onPressed: onHistory,
                  child: Text(l10n.valueHistoryLink),
                ),
              if (onUpdate != null)
                TextButton(
                  onPressed: onUpdate,
                  child: Text(
                    value == null
                        ? l10n.currentValueAdd
                        : l10n.currentValueUpdate,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _basis(AppLocalizations l10n, double? value) {
    if (value == null) return l10n.currentValueNone;
    if (!stats.currentValueIsEstimate) {
      final date = stats.currentValueDate;
      return date == null
          ? l10n.currentValueLabel
          : l10n.currentValueUpdatedOn(AppDateUtils.formatShort(date));
    }
    final rate = stats.currentValueRate;
    return rate != null
        ? l10n.currentValueEstimatedAtRate(ReturnDisplay.formatRate(rate))
        : l10n.currentValueEstimatedPrincipal;
  }
}

/// Maturity card showing days until maturity.
class _MaturityCard extends StatelessWidget {
  final DateTime maturityDate;
  final bool isDark;
  final DateTime? now;
  final VoidCallback? onMarkClosed;
  final VoidCallback? onRecordPayout;
  final VoidCallback? onRenew;

  const _MaturityCard({
    required this.maturityDate,
    this.onMarkClosed,
    this.onRecordPayout,
    this.onRenew,
    required this.isDark,
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final now = this.now ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final maturity = DateTime(
      maturityDate.year,
      maturityDate.month,
      maturityDate.day,
    );
    final daysUntilMaturity = maturity.difference(today).inDays;

    final (statusColor, statusTint, statusIcon, statusText) =
        _getMaturityStatus(daysUntilMaturity);

    final l10n = AppLocalizations.of(context);
    // A renewable deposit is asked about from its maturity day; the others
    // once it is more than a week past.
    final askToClose =
        (daysUntilMaturity < -7 ||
            (daysUntilMaturity <= 0 && onRenew != null)) &&
        onMarkClosed != null &&
        onRecordPayout != null;

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SpreadRow(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: statusTint.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(statusIcon, size: 18, color: statusColor),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Maturity Date',
                        style: AppTypography.small.copyWith(
                          color: isDark
                              ? AppColors.neutral400Dark
                              : AppColors.neutral500Light,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        AppDateUtils.formatShort(maturityDate),
                        style: AppTypography.bodyMedium.copyWith(
                          color: isDark
                              ? Colors.white
                              : AppColors.neutral900Light,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: statusTint.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: AppTypography.small.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (askToClose) ...[
            const SizedBox(height: 10),
            Text(
              l10n.maturedStillOpenPrompt(
                AppDateUtils.formatShort(maturityDate),
              ),
              style: AppTypography.small.copyWith(
                color: isDark
                    ? AppColors.neutral400Dark
                    : AppColors.neutral500Light,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                if (onRenew != null)
                  TextButton(
                    onPressed: onRenew,
                    child: Text(l10n.maturedRenew),
                  ),
                TextButton(
                  onPressed: onMarkClosed,
                  child: Text(l10n.maturedMarkClosed),
                ),
                TextButton(
                  onPressed: onRecordPayout,
                  child: Text(l10n.maturedRecordPayout),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The text and icon colour, the colour the row is tinted with, the icon and
  /// the words. The tint is the bright hue the row always had: tinted with the
  /// deeper green, amber or blue, the words would fall under 4.5:1.
  (Color, Color, IconData, String) _getMaturityStatus(int daysUntilMaturity) {
    final bool isMatured = daysUntilMaturity < 0;
    final bool isUrgent = daysUntilMaturity >= 0 && daysUntilMaturity <= 7;
    final bool isUpcoming = daysUntilMaturity > 7 && daysUntilMaturity <= 30;

    if (isMatured) {
      return (
        isDark ? AppColors.successDark : AppColors.successLight,
        isDark ? AppColors.successDark : AppColors.successTintLight,
        Icons.check_circle_rounded,
        'Matured ${-daysUntilMaturity} days ago',
      );
    } else if (daysUntilMaturity == 0) {
      return (
        isDark ? AppColors.warningDark : AppColors.warningTextLight,
        isDark ? AppColors.warningDark : AppColors.warningLight,
        Icons.schedule_rounded,
        'Matures today!',
      );
    } else if (isUrgent) {
      return (
        isDark ? AppColors.warningDark : AppColors.warningTextLight,
        isDark ? AppColors.warningDark : AppColors.warningLight,
        Icons.schedule_rounded,
        '$daysUntilMaturity days until maturity',
      );
    } else if (isUpcoming) {
      return (
        isDark ? AppColors.accentDark : AppColors.accentTextLight,
        isDark ? AppColors.accentDark : AppColors.accentLight,
        Icons.event_rounded,
        '$daysUntilMaturity days until maturity',
      );
    } else {
      final neutral = isDark
          ? AppColors.neutral400Dark
          : AppColors.neutral500Light;
      return (
        neutral,
        neutral,
        Icons.event_rounded,
        '$daysUntilMaturity days until maturity',
      );
    }
  }
}
