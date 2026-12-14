/// The "Portfolio value over time" Overview card.
library;

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/utils/accessibility_utils.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/core/widgets/glass_card.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/overview/presentation/providers/portfolio_value_history_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// The portfolio's value at each month end, then today. A month with no
/// known value is a gap in the line, never a guess. Hidden while nothing has
/// been held. Mock: design/system/screens/portfolio-value-over-time.md.
class PortfolioValueHistoryCard extends ConsumerStatefulWidget {
  final NumberFormat currencyFormat;

  const PortfolioValueHistoryCard({super.key, required this.currencyFormat});

  /// Points in the 1Y range: twelve month ends and today.
  static const yearPoints = 13;

  @override
  ConsumerState<PortfolioValueHistoryCard> createState() =>
      _PortfolioValueHistoryCardState();
}

class _PortfolioValueHistoryCardState
    extends ConsumerState<PortfolioValueHistoryCard> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final seriesAsync = ref.watch(portfolioValueHistoryProvider);
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (seriesAsync.hasError && !seriesAsync.isLoading) {
      // No amounts or names go to the log (money rule 7).
      _logError(seriesAsync.error!, seriesAsync.stackTrace);
      return _buildError(l10n, isDark);
    }
    final series = seriesAsync.value;
    if (series == null || series.points.isEmpty) return const SizedBox.shrink();
    // Right after a switch of base currency the previous series (in the old
    // currency) is still here while the new one loads: never show it under
    // the new symbol.
    if (series.currency != null &&
        series.currency != ref.watch(currencyCodeProvider)) {
      return const SizedBox.shrink();
    }

    final isPrivacyMode = ref.watch(privacyModeProvider);
    final hasArchived =
        ref.watch(archivedInvestmentsProvider).value?.isNotEmpty ?? false;
    final secondary = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;

    final canShowAll =
        series.points.length > PortfolioValueHistoryCard.yearPoints;
    final points = _showAll || !canShowAll
        ? series.points
        : series.points.sublist(
            series.points.length - PortfolioValueHistoryCard.yearPoints,
          );
    // Gaps from a missing rate are counted apart: adding a value would not
    // fill them.
    final unconverted = points.where((p) => p.unconverted).length;
    final gaps = points.where((p) => p.value == null).length - unconverted;
    final hasEstimate = points.any((p) => p.value != null && p.isEstimate);

    final latest = points.last;
    final latestSpoken = isPrivacyMode
        ? l10n.hiddenAmount
        : latest.value == null
        ? l10n.portfolioValueNoValue
        : AccessibilityUtils.formatCurrencyForScreenReader(
            latest.value!,
            widget.currencyFormat.currencySymbol,
            locale: widget.currencyFormat.locale,
          ).trim();

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.portfolioValueTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
              if (canShowAll) ...[
                ChoiceChip(
                  label: Text(l10n.portfolioValueRangeYear),
                  selected: !_showAll,
                  onSelected: (_) => setState(() => _showAll = false),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text(l10n.portfolioValueRangeAll),
                  selected: _showAll,
                  onSelected: (_) => setState(() => _showAll = true),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            l10n.portfolioValueCaption,
            style: TextStyle(color: secondary, fontSize: 12),
          ),
          const SizedBox(height: 16),
          Semantics(
            container: true,
            excludeSemantics: true,
            label: l10n.portfolioValueSemantics(points.length, latestSpoken),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              // Faded in privacy mode, like the cash flow trend, so the
              // shape gives away little; amounts are not drawn at all.
              opacity: isPrivacyMode ? 0.15 : 1.0,
              child: SizedBox(
                height: 180,
                child: LineChart(
                  // A new range starts with no touch: a touched index from
                  // the longer range must never reach the shorter one.
                  key: ValueKey(points.length),
                  _chartData(context, points, isDark, isPrivacyMode, l10n),
                ),
              ),
            ),
          ),
          if (gaps > 0) _note(l10n.portfolioValueGaps(gaps), secondary),
          if (unconverted > 0)
            _note(l10n.portfolioValueUnconverted(unconverted), secondary),
          if (hasEstimate) _note(l10n.portfolioValueEstimates, secondary),
          if (points.any((p) => p.staleRate))
            _note(l10n.portfolioValueLastKnownRates, secondary)
          else if (points.any((p) => p.converted))
            _note(l10n.portfolioValueTodaysRates, secondary),
          if (hasArchived) _note(l10n.portfolioValueArchivedNote, secondary),
        ],
      ),
    );
  }

  Object? _loggedError;

  void _logError(Object error, StackTrace? stackTrace) {
    if (identical(error, _loggedError)) return;
    _loggedError = error;
    LoggerService.error(
      'PortfolioValueHistoryCard failed to load',
      error: error,
      stackTrace: stackTrace,
      metadata: {'widget': 'PortfolioValueHistoryCard'},
    );
  }

  Widget _buildError(AppLocalizations l10n, bool isDark) {
    final secondary = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.portfolioValueTitle,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ExcludeSemantics(
                child: Icon(Icons.error_outline, size: 20, color: secondary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.failedToLoadChartData,
                  style: TextStyle(color: secondary, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: () => ref.invalidate(portfolioValueHistoryProvider),
                child: Text(l10n.retry),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _note(String text, Color color) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Icon(Icons.info_outline, size: 14, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(color: color, fontSize: 12)),
        ),
      ],
    ),
  );

  LineChartData _chartData(
    BuildContext context,
    List<PortfolioValueChartPoint> points,
    bool isDark,
    bool isPrivacyMode,
    AppLocalizations l10n,
  ) {
    final color = isDark ? AppColors.primaryDark : AppColors.primaryLight;
    final secondary = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    var maxValue = 0.0;
    for (final p in points) {
      if (p.value != null) maxValue = math.max(maxValue, p.value!);
    }
    final maxY = maxValue <= 0 ? 1.0 : maxValue * 1.1;
    final labelEvery = math.max(1, (points.length / 5).ceil());
    final monthFormat = DateFormat.MMM(l10n.localeName);
    final dayFormat = DateFormat.yMMMd(l10n.localeName);

    String label(int i) {
      final p = points[i];
      if (p.isToday) return l10n.portfolioValueToday;
      final sameYear = points.every((q) => q.date.year == p.date.year);
      return sameYear
          ? monthFormat.format(p.date)
          : DateFormat("MMM ''yy", l10n.localeName).format(p.date);
    }

    return LineChartData(
      minX: 0,
      maxX: math.max(1, points.length - 1).toDouble(),
      minY: 0,
      maxY: maxY,
      gridData: FlGridData(
        drawVerticalLine: false,
        horizontalInterval: maxY / 4,
        getDrawingHorizontalLine: (_) =>
            FlLine(color: secondary.withValues(alpha: 0.15), strokeWidth: 1),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(),
        rightTitles: const AxisTitles(),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            // No amounts at all in privacy mode (money rule 8).
            // nor when every value is zero (no "₹0.25" steps).
            showTitles: !isPrivacyMode && maxValue > 0,
            reservedSize: 44,
            interval: maxY / 4,
            getTitlesWidget: (value, meta) {
              if (value == meta.max) return const SizedBox.shrink();
              return Text(
                widget.currencyFormat.formatCompact(value),
                style: TextStyle(fontSize: 10, color: secondary),
              );
            },
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 22,
            interval: 1,
            getTitlesWidget: (value, meta) {
              final i = value.round();
              if (i != value || i < 0 || i >= points.length) {
                return const SizedBox.shrink();
              }
              final isLast = i == points.length - 1;
              // Every few months and always the last; a label just before
              // the last is skipped so the two do not collide.
              if (!isLast &&
                  (i % labelEvery != 0 || points.length - 1 - i < labelEvery)) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  label(i),
                  style: TextStyle(fontSize: 10, color: secondary),
                ),
              );
            },
          ),
        ),
      ),
      lineTouchData: LineTouchData(
        enabled: !isPrivacyMode,
        touchTooltipData: LineTouchTooltipData(
          getTooltipItems: (spots) => [
            for (final spot in spots)
              LineTooltipItem(
                '${points[spot.spotIndex].isToday ? l10n.portfolioValueToday : dayFormat.format(points[spot.spotIndex].date)}\n'
                '${widget.currencyFormat.format(spot.y)}',
                const TextStyle(fontSize: 12, color: Colors.white),
              ),
          ],
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: [
            for (var i = 0; i < points.length; i++)
              points[i].value == null
                  ? FlSpot.nullSpot
                  : FlSpot(i.toDouble(), points[i].value!),
          ],
          color: color,
          barWidth: 2.5,
          isCurved: false,
          // A month between two gaps is still drawn, as a dot.
          dotData: FlDotData(
            show: true,
            getDotPainter: (spot, _, _, _) =>
                FlDotCirclePainter(radius: 2.5, color: color, strokeWidth: 0),
          ),
          belowBarData: BarAreaData(
            show: true,
            color: color.withValues(alpha: 0.12),
          ),
        ),
      ],
    );
  }
}
