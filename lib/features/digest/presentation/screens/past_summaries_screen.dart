import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/router/navigation_extensions.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/utils/accessibility_utils.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/core/widgets/empty_state_widget.dart';
import 'package:inv_tracker/core/widgets/glass_card.dart';
import 'package:inv_tracker/core/widgets/privacy_mask.dart';
import 'package:inv_tracker/core/widgets/tonal_icon_action.dart';
import 'package:inv_tracker/features/digest/domain/monthly_digest.dart';
import 'package:inv_tracker/features/digest/presentation/providers/past_summaries_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// The finished months a monthly summary can be reopened for. Mocked in
/// design/system/components/MonthlyDigest.
class PastSummariesScreen extends ConsumerWidget {
  const PastSummariesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).toString();
    final summaries = ref.watch(pastSummariesProvider);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        backgroundColor: isDark
            ? AppColors.surfaceDark
            : AppColors.surfaceLight,
        surfaceTintColor: Colors.transparent,
        leading: TonalIconAction.leading(
          TonalIconAction(
            icon: Icons.arrow_back_rounded,
            tooltip: l10n.tooltipBack,
            onPressed: () => context.safePop(),
          ),
        ),
        leadingWidth: AppSpacing.appBarLeadingWidth,
        title: Text(
          l10n.pastSummariesTitle,
          style: AppTypography.h2.copyWith(
            color: isDark ? Colors.white : AppColors.neutral900Light,
          ),
        ),
      ),
      body: summaries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) {
          LoggerService.warn('Past summaries failed to load', error: error);
          return EmptyStateWidget(
            icon: Icons.cloud_off_rounded,
            title: l10n.monthlyRecapLoadError,
            message: l10n.pleaseTryAgain,
            actionLabel: l10n.retry,
            actionIcon: Icons.refresh_rounded,
            onAction: () {
              ref.invalidate(convertedCashFlowsSnapshotProvider);
              ref.invalidate(activeInvestmentsProvider);
            },
          );
        },
        data: (rows) => rows.isEmpty
            ? EmptyStateWidget(
                icon: Icons.event_note_outlined,
                title: l10n.pastSummariesEmptyTitle,
                message: l10n.pastSummariesEmptyHint,
              )
            : ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.screenEdge,
                  AppSpacing.md,
                  AppSpacing.screenEdge,
                  AppSpacing.xxl,
                ),
                children: [
                  for (final row in rows) _SummaryRow(row: row, locale: locale),
                ],
              ),
      ),
    );
  }
}

class _SummaryRow extends ConsumerWidget {
  final PastSummary row;
  final String locale;

  const _SummaryRow({required this.row, required this.locale});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPrivate = ref.watch(privacyModeProvider);
    final format = ref.watch(currencyFormatProvider);
    final symbol = ref.watch(currencySymbolProvider);
    final currencyLocale = ref.watch(currencyLocaleProvider);
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final month = DateFormat.yMMMM(locale).format(row.month.start);
    final payouts = l10n.pastSummaryPayoutCount(row.count);
    final spoken = isPrivate
        ? l10n.hiddenAmount
        : AccessibilityUtils.formatCurrencyForScreenReader(
            row.total,
            symbol,
            locale: currencyLocale,
          );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.listItemSpacing),
      child: GlassCard(
        semanticLabel: l10n.pastSummaryRowSemantics(month, payouts, spoken),
        onTap: () => context.push('/recap/${row.month.key}'),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(month, style: AppTypography.bodyMedium),
                  Text(
                    payouts,
                    style: AppTypography.small.copyWith(color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            MaskedAmountText(
              text: format.formatSmart(row.total),
              style: AppTypography.bodyMedium,
            ),
            Icon(Icons.chevron_right, color: muted),
          ],
        ),
      ),
    );
  }
}
