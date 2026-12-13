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
import 'package:inv_tracker/features/exposure/domain/held_with_exposure.dart';
import 'package:inv_tracker/features/exposure/presentation/providers/held_with_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Open investments grouped by the bank or platform they are held with, with
/// the ₹5 lakh deposit-insurance check. Read-only.
/// Mock: design/system/screens/bank-exposure.md
class HeldWithScreen extends ConsumerWidget {
  const HeldWithScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final exposure = ref.watch(heldWithExposureProvider);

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
          l10n.heldWithTitle,
          style: AppTypography.h2.copyWith(
            color: isDark ? Colors.white : AppColors.neutral900Light,
          ),
        ),
      ),
      body: exposure.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) {
          LoggerService.warn('Held with failed to load', error: error);
          return EmptyStateWidget(
            icon: Icons.cloud_off_rounded,
            title: l10n.heldWithLoadError,
            message: l10n.pleaseTryAgain,
            actionLabel: l10n.retry,
            actionIcon: Icons.refresh_rounded,
            onAction: () {
              ref.invalidate(allInvestmentsProvider);
              ref.invalidate(allCashFlowsStreamProvider);
            },
          );
        },
        data: (data) => data.groups.isEmpty
            ? EmptyStateWidget(
                icon: Icons.account_balance_outlined,
                title: l10n.heldWithEmptyTitle,
                message: l10n.heldWithEmptyHint,
              )
            : _HeldWithList(exposure: data),
      ),
    );
  }
}

class _HeldWithList extends ConsumerWidget {
  final HeldWithExposure exposure;
  const _HeldWithList({required this.exposure});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final archived = ref.watch(heldWithArchivedCountProvider);
    final above = exposure.aboveCover.length;
    final hasDeposits = exposure.groups.any(
      (g) => g.holdings.any((h) => h.countsForInsurance),
    );

    final items = <Widget Function()>[
      () => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Text(
          l10n.heldWithNote,
          style: AppTypography.small.copyWith(color: muted),
        ),
      ),
      if (above > 0) () => _CoverBanner(count: above),
      for (final g in exposure.groups) () => _GroupCard(group: g),
      () => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (archived > 0)
              Text(
                l10n.heldWithArchivedNote,
                style: AppTypography.small.copyWith(color: muted),
              ),
            if (hasDeposits) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.heldWithInsuranceNote,
                style: AppTypography.small.copyWith(color: muted),
              ),
            ],
          ],
        ),
      ),
    ];

    return ListView.builder(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.screenEdge,
        AppSpacing.md,
        AppSpacing.screenEdge,
        AppSpacing.xxl,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => items[i](),
    );
  }
}

Color _warningText(bool isDark) =>
    isDark ? AppColors.warningDark : AppColors.warningTextLight;

class _CoverBanner extends StatelessWidget {
  final int count;
  const _CoverBanner({required this.count});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = _warningText(isDark);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.warningLight.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.warningLight.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.heldWithAboveCoverBanner(count),
                    style: AppTypography.bodyMedium.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    l10n.heldWithCoverExplainer,
                    style: AppTypography.small.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupCard extends ConsumerWidget {
  final HeldWithGroup group;
  const _GroupCard({required this.group});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPrivate = ref.watch(privacyModeProvider);
    final format = ref.watch(currencyFormatProvider);
    final symbol = ref.watch(currencySymbolProvider);
    final currencyLocale = ref.watch(currencyLocaleProvider);
    final locale = Localizations.localeOf(context).toString();
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final name = group.name ?? l10n.heldWithNotRecorded;
    final percent = NumberFormat.percentPattern(locale).format(group.share);
    final spokenTotal = isPrivate
        ? l10n.hiddenAmount
        : AccessibilityUtils.formatCurrencyForScreenReader(
            group.total,
            symbol,
            locale: currencyLocale,
          );
    final missing = group.missingValueCount;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.listItemSpacing),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              header: true,
              label: l10n.heldWithGroupSemantics(name, spokenTotal, percent),
              excludeSemantics: true,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: AppTypography.h3,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  MaskedAmountText(
                    text: format.format(group.total),
                    style: AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    percent,
                    style: AppTypography.small.copyWith(color: muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: group.share.clamp(0.0, 1.0),
                  minHeight: 6,
                  color: group.isAboveCover
                      ? (isDark
                            ? AppColors.warningDark
                            : AppColors.warningLight)
                      : Theme.of(context).colorScheme.primary,
                  backgroundColor: muted.withValues(alpha: 0.15),
                ),
              ),
            ),
            if (group.isAboveCover) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 18,
                    color: _warningText(isDark),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      isPrivate
                          ? l10n.heldWithGroupAboveCoverPrivate
                          // The rule is in INR, so these are too, whatever
                          // the base currency.
                          : l10n.heldWithGroupAboveCover(
                              formatCurrency(
                                group.insuredDepositTotal,
                                '₹',
                                'en_IN',
                              ),
                              formatCurrency(
                                group.amountAboveCover!,
                                '₹',
                                'en_IN',
                              ),
                            ),
                      style: AppTypography.small.copyWith(
                        color: _warningText(isDark),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (group.name == null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.heldWithNotRecordedHint,
                style: AppTypography.small.copyWith(color: muted),
              ),
            ],
            if (missing > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.heldWithMissingValues(missing),
                style: AppTypography.small.copyWith(color: muted),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            for (final h in group.holdings) _HoldingRow(holding: h),
          ],
        ),
      ),
    );
  }
}

class _HoldingRow extends ConsumerWidget {
  final HeldWithHolding holding;
  const _HoldingRow({required this.holding});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPrivate = ref.watch(privacyModeProvider);
    final format = ref.watch(currencyFormatProvider);
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final value = holding.value;
    final name = holding.investment.name;
    final spokenValue = value == null
        ? l10n.returnAwaitingCurrentValue
        : isPrivate
        ? l10n.hiddenAmount
        : AccessibilityUtils.formatCurrencyForScreenReader(
            value,
            ref.watch(currencySymbolProvider),
            locale: ref.watch(currencyLocaleProvider),
          );

    return Semantics(
      button: true,
      label: l10n.heldWithRowSemantics(name, spokenValue),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => context.push('/investments/${holding.investment.id}'),
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: AppTypography.bodyMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (value == null)
                Flexible(
                  child: Text(
                    l10n.returnAwaitingCurrentValue,
                    style: AppTypography.small.copyWith(color: muted),
                    textAlign: TextAlign.end,
                  ),
                )
              else
                MaskedAmountText(
                  text: format.format(value),
                  style: AppTypography.bodyMedium,
                ),
              Icon(Icons.chevron_right, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}
