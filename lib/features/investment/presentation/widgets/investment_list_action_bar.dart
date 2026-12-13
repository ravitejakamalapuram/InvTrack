/// Action bar widget for bulk operations on selected investments.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/utils/app_feedback.dart';
import 'package:inv_tracker/core/widgets/selection_list_action_bar.dart';
import 'package:inv_tracker/features/investment/presentation/providers/providers.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/investment_list_enums.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/merge_investments_dialog.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Bottom action bar shown during selection mode
class InvestmentListActionBar extends ConsumerWidget {
  const InvestmentListActionBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listState = ref.watch(investmentListStateProvider);
    final isArchived = listState.filter == InvestmentFilter.archived;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Bulk operations are not supported for archived investments
    if (isArchived) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[900] : Colors.grey[100],
          border: Border(
            top: BorderSide(
              color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
            ),
          ),
        ),
        child: SafeArea(
          child: Text(
            'Bulk operations are not available for archived investments.\n'
            'Use swipe actions to delete or unarchive individual items.',
            textAlign: TextAlign.center,
            style: AppTypography.caption.copyWith(
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ),
      );
    }

    return SelectionListActionBar(
      selectedCount: listState.selectedIds.length,
      actions: [
        SelectionActionConfig(
          label: 'Merge',
          icon: Icons.merge_rounded,
          minSelection: 2,
          onPressed: () => _showMergeDialog(context, ref),
        ),
        SelectionActionConfig(
          label: 'Delete',
          icon: Icons.delete_rounded,
          color: isDark ? AppColors.errorDark : AppColors.errorLight,
          minSelection: 1,
          onPressed: () => _showDeleteConfirmation(context, ref),
        ),
      ],
    );
  }

  Future<void> _showDeleteConfirmation(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final listState = ref.read(investmentListStateProvider);
    final selectedCount = listState.selectedIds.length;
    final l10n = AppLocalizations.of(context);
    final plural = selectedCount > 1 ? 's' : '';

    final confirmed = await AppFeedback.showConfirmDialog(
      context: context,
      title: l10n.deleteInvestmentsCount(selectedCount, plural),
      message: l10n.deleteInvestmentsKeptMessage,
      confirmText: l10n.delete,
    );

    if (confirmed && context.mounted) {
      final notifier = ref.read(investmentNotifierProvider.notifier);
      final idsToDelete = listState.selectedIds.toList();
      try {
        final deletedCount = await notifier.bulkMoveToBin(idsToDelete);
        if (context.mounted) {
          AppFeedback.showSuccess(
            context,
            l10n.investmentsMovedToBin(deletedCount),
          );
        }
      } catch (_) {
        if (context.mounted) {
          AppFeedback.showError(context, l10n.failedToDeleteInvestment);
        }
      } finally {
        ref.read(investmentListStateProvider.notifier).clearSelection();
      }
    }
  }

  Future<void> _showMergeDialog(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final listState = ref.read(investmentListStateProvider);
    final allInvestments = ref.read(allInvestmentsProvider).value ?? [];

    // Optimization: Single pass loop for multiple metrics replacing sequential .where().toList() calls
    final typeCount = <InvestmentType, int>{};
    final investmentTypesSet = <InvestmentType>{};

    for (final inv in allInvestments) {
      if (listState.selectedIds.contains(inv.id)) {
        typeCount[inv.type] = (typeCount[inv.type] ?? 0) + 1;
        investmentTypesSet.add(inv.type);
      }
    }

    // Optimization: Replace .reduce() with a standard loop to avoid closure overhead
    int maxCount = -1;
    InvestmentType? mostCommonType;
    for (final entry in typeCount.entries) {
      if (entry.value > maxCount) {
        maxCount = entry.value;
        mostCommonType = entry.key;
      }
    }
    final defaultType = mostCommonType ?? InvestmentType.other;

    final result = await MergeInvestmentsDialog.show(
      context: context,
      selectedCount: listState.selectedIds.length,
      defaultType: defaultType,
      investmentTypes: investmentTypesSet.toList(),
    );

    if (result != null && result.name.isNotEmpty && context.mounted) {
      final notifier = ref.read(investmentNotifierProvider.notifier);
      var message = l10n.investmentsMerged(result.name);
      try {
        await notifier.mergeInvestments(
          listState.selectedIds.toList(),
          result.name,
          type: result.type,
        );
      } on MergeSourcesNotRemovedException catch (e) {
        message = l10n.mergeSourcesNotRemoved(e.remainingIds.length);
      }
      ref.read(investmentListStateProvider.notifier).clearSelection();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }
}
