import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/core/utils/date_utils.dart';
import 'package:flutter/semantics.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/investment/presentation/providers/providers.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/core/widgets/privacy_mask.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';

enum _CardAction { edit, duplicate, delete }

/// A card widget displaying a single cash flow transaction.
/// Supports swipe-to-edit (right) and swipe-to-delete (left) gestures.
/// Shows exchange rate information when currency differs from base currency.
class CashFlowCardWidget extends ConsumerWidget {
  final CashFlowEntity cashFlow;
  final bool isDark;
  final NumberFormat currencyFormat;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final Future<bool?> Function() onConfirmDelete;
  final VoidCallback onDeleted;

  /// Starts a new cash flow copied from this one. Offered in the long-press
  /// action sheet and as an accessibility action.
  final VoidCallback? onDuplicate;

  /// A read-only card has no swipe, edit or delete: used for archived
  /// investments, whose flows are not in the collection those actions write to.
  final bool isReadOnly;

  /// "Received" / "Not received" on a payment that awaits confirmation and
  /// whose day has come. Without both the prompt is not shown.
  final VoidCallback? onReceived;
  final VoidCallback? onNotReceived;

  const CashFlowCardWidget({
    super.key,
    required this.cashFlow,
    required this.isDark,
    required this.currencyFormat,
    required this.onTap,
    required this.onEdit,
    required this.onConfirmDelete,
    required this.onDeleted,
    this.onDuplicate,
    this.isReadOnly = false,
    this.onReceived,
    this.onNotReceived,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOutflow = cashFlow.type.isOutflow;
    final color = isOutflow
        ? (isDark ? AppColors.errorDark : AppColors.errorLight)
        : (isDark ? AppColors.successDark : AppColors.successLight);

    if (isReadOnly) {
      return RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildCardContent(context, color, isOutflow, ref),
        ),
      );
    }

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Semantics(
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Edit'): () {
              onEdit();
            },
            if (onDuplicate != null)
              CustomSemanticsAction(
                label: AppLocalizations.of(context).duplicate,
              ): onDuplicate!,
            const CustomSemanticsAction(label: 'Delete'): () async {
              final confirmed = await onConfirmDelete();
              if (confirmed == true) {
                onDeleted();
              }
            },
          },
          child: Dismissible(
            key: Key(cashFlow.id),
            direction: DismissDirection.horizontal,
            // Swipe right (startToEnd) - Edit action
            background: Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 24),
              child: const Icon(Icons.edit_rounded, color: Colors.white),
            ),
            // Swipe left (endToStart) - Delete action
            secondaryBackground: Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                gradient: AppColors.dangerGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              child: const Icon(Icons.delete_rounded, color: Colors.white),
            ),
            confirmDismiss: (direction) async {
              if (direction == DismissDirection.startToEnd) {
                // Swipe right - Navigate to edit screen
                onEdit();
                return false; // Don't dismiss, just navigate
              } else {
                // Swipe left - Confirm delete
                return onConfirmDelete();
              }
            },
            onDismissed: (direction) {
              // Only called for delete action
              onDeleted();
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // A payment that waits (future-dated, or not yet confirmed)
                // is not counted, so the whole card is dimmed (owner decision,
                // 2026-12-20; the dimmed text is below 4.5:1 contrast on
                // purpose, the label says why).
                Opacity(
                  opacity: _isWaiting ? 0.6 : 1,
                  child: _buildCardContent(context, color, isOutflow, ref),
                ),
                if (_asksIfReceived) _buildReceivedPrompt(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardContent(
    BuildContext context,
    Color color,
    bool isOutflow,
    WidgetRef ref,
  ) {
    final baseCurrency = ref.watch(currencyCodeProvider);

    return Material(
      color: isDark ? AppColors.cardDark : AppColors.cardLight,
      borderRadius: BorderRadius.circular(16),
      elevation: isDark ? 0 : 1,
      shadowColor: Colors.black.withValues(alpha: 0.1),
      child: InkWell(
        onTap: isReadOnly ? null : onTap,
        onLongPress: isReadOnly ? null : () => _showActions(context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.05),
            ),
          ),
          child: Row(
            children: [
              // Icon
              _buildIcon(color, isOutflow),
              const SizedBox(width: 14),
              // Details
              Expanded(child: _buildDetails(color, baseCurrency, ref)),
              // Amount
              _buildAmount(color, isOutflow),
            ],
          ),
        ),
      ),
    );
  }

  /// Not counted yet: dated in the future, or awaiting the user's say-so.
  bool get _isWaiting =>
      cashFlow.awaitingConfirmation ||
      SettledCashFlows.isUpcoming(cashFlow, DateTime.now());

  /// The day has come and the user has not said whether it arrived.
  bool get _asksIfReceived =>
      !isReadOnly &&
      cashFlow.awaitingConfirmation &&
      onReceived != null &&
      onNotReceived != null &&
      !SettledCashFlows.isUpcoming(cashFlow, DateTime.now());

  Widget _buildReceivedPrompt(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      // Wraps, so large text or a narrow screen never overflows.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 4,
        children: [
          Text(
            l10n.paymentReceivedPrompt,
            style: AppTypography.small.copyWith(
              color: isDark
                  ? AppColors.neutral400Dark
                  : AppColors.neutral500Light,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: onNotReceived,
                child: Text(l10n.paymentNotReceived),
              ),
              FilledButton(
                onPressed: onReceived,
                child: Text(l10n.paymentReceived),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The long-press menu: the same actions as the swipes, plus Duplicate.
  Future<void> _showActions(BuildContext context) async {
    HapticFeedback.mediumImpact();
    final l10n = AppLocalizations.of(context);
    var chosen = false;
    // A second quick tap must not pop the screen under the sheet.
    void pick(BuildContext sheetContext, _CardAction a) {
      if (chosen) return;
      chosen = true;
      Navigator.pop(sheetContext, a);
    }

    final action = await showModalBottomSheet<_CardAction>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: Text(l10n.edit),
              onTap: () => pick(sheetContext, _CardAction.edit),
            ),
            if (onDuplicate != null)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: Text(l10n.duplicate),
                onTap: () => pick(sheetContext, _CardAction.duplicate),
              ),
            ListTile(
              leading: Icon(
                Icons.delete_rounded,
                color: isDark ? AppColors.errorDark : AppColors.errorLight,
              ),
              title: Text(l10n.delete),
              onTap: () => pick(sheetContext, _CardAction.delete),
            ),
          ],
        ),
      ),
    );
    switch (action) {
      case _CardAction.edit:
        onEdit();
      case _CardAction.duplicate:
        onDuplicate?.call();
      case _CardAction.delete:
        if (await onConfirmDelete() == true) onDeleted();
      case null:
        break;
    }
  }

  /// What the icon disc and the type label are tinted with: the brighter hue
  /// in light. On a tint of the deeper red or green the label would be under
  /// 4.5:1.
  Color get _tint => cashFlow.type.isOutflow
      ? (isDark ? AppColors.errorDark : AppColors.dangerTintLight)
      : (isDark ? AppColors.successDark : AppColors.successTintLight);

  Widget _buildIcon(Color color, bool isOutflow) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: _tint.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        isOutflow ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
        color: color,
      ),
    );
  }

  Widget _buildDetails(Color color, String baseCurrency, WidgetRef ref) {
    final showExchangeRate = cashFlow.currency != baseCurrency;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: _tint.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            cashFlow.type.displayName,
            style: AppTypography.small.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Builder(
          builder: (context) {
            final date = AppDateUtils.formatShort(cashFlow.date);
            // A payment dated after today is saved but not counted yet.
            final upcoming = SettledCashFlows.isUpcoming(
              cashFlow,
              DateTime.now(),
            );
            // Looked up only when a label is shown.
            return Text(
              upcoming
                  ? '$date · ${AppLocalizations.of(context).upcoming}'
                  : cashFlow.awaitingConfirmation
                  ? '$date · ${AppLocalizations.of(context).paymentAwaitingConfirmation}'
                  : date,
              style: AppTypography.small.copyWith(
                color: isDark
                    ? AppColors.neutral400Dark
                    : AppColors.neutral500Light,
              ),
            );
          },
        ),
        // Show exchange rate info if currency differs from base
        if (showExchangeRate) ...[
          const SizedBox(height: 2),
          _buildExchangeRateInfo(ref, baseCurrency),
        ],
        if (cashFlow.notes != null && cashFlow.notes!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            cashFlow.notes!,
            style: AppTypography.small.copyWith(
              color: isDark
                  ? AppColors.neutral400Dark
                  : AppColors.neutral500Light,
              fontStyle: FontStyle.italic,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
  }

  Widget _buildExchangeRateInfo(WidgetRef ref, String baseCurrency) {
    final conversionService = ref.watch(currencyConversionServiceProvider);

    // BUG FIX (2026-05-04): Handle null service when user is not authenticated
    if (conversionService == null) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<double>(
      future: conversionService.getRate(
        from: cashFlow.currency,
        to: baseCurrency,
        date: cashFlow.date,
      ),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox.shrink();
        }

        final rate = snapshot.data!;
        final convertedAmount = cashFlow.amount * rate;

        return Row(
          children: [
            Icon(
              Icons.currency_exchange_rounded,
              size: 11,
              color: isDark
                  ? AppColors.neutral500Dark
                  : AppColors.neutral400Light,
            ),
            const SizedBox(width: 3),
            Expanded(
              child: Consumer(
                builder: (context, ref, child) {
                  final isPrivacyMode = ref.watch(privacyModeProvider);
                  final exchangeText =
                      '1 ${cashFlow.currency} = ${rate.toStringAsFixed(4)} $baseCurrency • ${currencyFormat.formatSmart(convertedAmount)}';

                  return isPrivacyMode
                      ? MaskedAmountText(
                          text: exchangeText,
                          style: AppTypography.small.copyWith(
                            color: isDark
                                ? AppColors.neutral500Dark
                                : AppColors.neutral400Light,
                            fontSize: 10,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : Text(
                          exchangeText,
                          style: AppTypography.small.copyWith(
                            color: isDark
                                ? AppColors.neutral500Dark
                                : AppColors.neutral400Light,
                            fontSize: 10,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAmount(Color color, bool isOutflow) {
    return Consumer(
      builder: (context, ref, child) {
        final isPrivacyMode = ref.watch(privacyModeProvider);
        // The stored amount is in the flow's own currency, so print it with
        // that currency's symbol; the converted base value is shown beside it
        // (see _buildExchangeRateInfo).
        final amountText =
            '${isOutflow ? '-' : '+'}${formatSmartCurrency(cashFlow.amount, symbol: getCurrencySymbol(cashFlow.currency), locale: getCurrencyLocale(cashFlow.currency))}';

        return isPrivacyMode
            ? MaskedAmountText(
                text: amountText,
                style: AppTypography.bodyLarge.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              )
            : Text(
                amountText,
                style: AppTypography.bodyLarge.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              );
      },
    );
  }
}
