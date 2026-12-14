import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/router/navigation_extensions.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/utils/app_feedback.dart';
import 'package:inv_tracker/core/widgets/empty_state_widget.dart';
import 'package:inv_tracker/core/widgets/glass_card.dart';
import 'package:inv_tracker/core/widgets/tonal_icon_action.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/repositories/investment_repository.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_notifier.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Investments the user deleted in the last 30 days, with Restore and Delete
/// Forever. Mocked in design/system/screens/recently-deleted.md. Shows no
/// amounts, so privacy mode has nothing to hide here.
class RecentlyDeletedScreen extends ConsumerWidget {
  const RecentlyDeletedScreen({super.key});

  /// Whole days left before [investment] is purged, never below 0.
  @visibleForTesting
  static int daysLeft(InvestmentEntity investment, DateTime now) {
    final purgeAt = investment.purgeAt;
    if (purgeAt == null) return 0;
    final left = purgeAt.difference(now);
    if (left.isNegative) return 0;
    return (left.inHours / 24).ceil();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final deleted = ref.watch(deletedInvestmentsProvider);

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
          l10n.recentlyDeleted,
          style: AppTypography.h2.copyWith(
            color: isDark ? Colors.white : AppColors.neutral900Light,
          ),
        ),
      ),
      body: deleted.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) {
          LoggerService.warn('Recently deleted failed to load', error: error);
          return EmptyStateWidget(
            icon: Icons.cloud_off_rounded,
            title: l10n.recentlyDeletedLoadError,
            message: l10n.pleaseTryAgain,
            actionLabel: l10n.retry,
            actionIcon: Icons.refresh_rounded,
            onAction: () => ref.invalidate(deletedInvestmentsProvider),
          );
        },
        data: (items) => items.isEmpty
            ? EmptyStateWidget(
                icon: Icons.delete_outline_rounded,
                title: l10n.recentlyDeletedEmptyTitle,
                message: l10n.recentlyDeletedEmptyHint,
              )
            : ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  AppSpacing.screenEdge,
                  AppSpacing.md,
                  AppSpacing.screenEdge,
                  AppSpacing.xxl,
                ),
                children: [for (final item in items) _DeletedRow(item: item)],
              ),
      ),
    );
  }
}

class _DeletedRow extends ConsumerWidget {
  const _DeletedRow({required this.item});

  final InvestmentEntity item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final days = RecentlyDeletedScreen.daysLeft(item, DateTime.now());
    final daysText = l10n.recentlyDeletedDaysLeft(days);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.name, style: AppTypography.bodyMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(
                daysText,
                style: AppTypography.caption.copyWith(color: muted),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    // Distinct per row for tests; the label below names the investment.
                    key: ValueKey('delete-forever-${item.id}'),
                    onPressed: () => _deleteForever(context, ref),
                    style: TextButton.styleFrom(
                      foregroundColor: isDark
                          ? AppColors.errorDark
                          : AppColors.errorLight,
                    ),
                    child: Semantics(
                      label: l10n.deleteForeverNamed(item.name),
                      excludeSemantics: true,
                      child: Text(l10n.deleteForever),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: () => _restore(context, ref),
                    child: Semantics(
                      label: l10n.restoreNamed(item.name),
                      excludeSemantics: true,
                      child: Text(l10n.restore),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await ref
          .read(investmentNotifierProvider.notifier)
          .restoreDeleted(item.id);
      messenger.showSnackBar(
        SnackBar(
          content: Text(switch (outcome) {
            RestoreOutcome.active => l10n.investmentRestored,
            RestoreOutcome.archive => l10n.restoredToArchive,
            RestoreOutcome.notFound => l10n.restoreDeletedGone,
          }),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.restoreDeletedFailed)),
      );
    }
  }

  Future<void> _deleteForever(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await AppFeedback.showConfirmDialog(
      context: context,
      title: l10n.deleteForever,
      message: l10n.deleteForeverMessage(item.name),
      confirmText: l10n.deleteForever,
    );
    if (!confirmed) return;
    try {
      await ref
          .read(investmentNotifierProvider.notifier)
          .deleteArchivedInvestment(item.id);
      messenger.showSnackBar(SnackBar(content: Text(l10n.investmentDeleted)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.deleteForeverFailed)));
    }
  }
}
