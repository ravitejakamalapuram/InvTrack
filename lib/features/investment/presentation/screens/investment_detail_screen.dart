import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/analytics/analytics_screens.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/utils/app_feedback.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/core/widgets/loading_skeletons.dart';
import 'package:inv_tracker/core/widgets/screen_layout.dart';
import 'package:inv_tracker/core/widgets/tonal_icon_action.dart';
import 'package:inv_tracker/features/investment/domain/services/metal_holding.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/metal_held_line.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/metal_rate_card.dart';
import 'package:inv_tracker/features/investment/presentation/providers/providers.dart';
import 'package:inv_tracker/features/investment/presentation/screens/add_investment_screen.dart';
import 'package:inv_tracker/features/investment/presentation/screens/add_transaction_screen.dart';
import 'package:inv_tracker/features/investment/presentation/screens/value_history_screen.dart';
import 'package:inv_tracker/features/investment/presentation/providers/valuation_providers.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/add_document_sheet.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/archive_investment_confirm.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/cash_flow_card_widget.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/document_list_widget.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/investment_detail_fab_widgets.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/investment_detail_segment_control.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/current_value_dialog.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/investment_detail_stats_section.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/renew_fd_sheet.dart';
import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/utils/money_precision.dart';
import 'package:inv_tracker/features/investment/domain/services/investment_renewal.dart';
import 'package:inv_tracker/features/investment/presentation/ui_extensions/investment_ui.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

class InvestmentDetailScreen extends ConsumerStatefulWidget {
  final InvestmentEntity investment;

  const InvestmentDetailScreen({super.key, required this.investment});

  @override
  ConsumerState<InvestmentDetailScreen> createState() =>
      _InvestmentDetailScreenState();
}

/// Height of the expanded header, which holds fixed-size text that grows with
/// the text scale, so the room for it grows too (up to a text scale of x2).
double _heroExpandedHeight(BuildContext context, {required bool hasNotes}) {
  const probe = 14.0;
  final scale = MediaQuery.textScalerOf(context).scale(probe) / probe;
  final growth = (scale - 1).clamp(0.0, 1.0);
  return hasNotes ? 200 + 120 * growth : 160 + 24 * growth;
}

class _InvestmentDetailScreenState extends ConsumerState<InvestmentDetailScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  /// 0 = Transactions, 1 = Documents
  int _selectedSegment = 0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isArchived = widget.investment.isArchived;
    // Use the appropriate providers based on whether investment is archived
    final cashFlowsAsync = isArchived
        ? ref.watch(archivedCashFlowsByInvestmentProvider(widget.investment.id))
        : ref.watch(cashFlowsByInvestmentProvider(widget.investment.id));
    // Payments dated after today are listed but not held yet.
    final settledFlows = SettledCashFlows.upTo(
      cashFlowsAsync.value ?? const <CashFlowEntity>[],
      ref.watch(valuationDateProvider),
    );

    // Amounts are shown under the base-currency symbol, so archived
    // investments need converted stats too (CLAUDE.md money rule 2).
    final statsAsync = isArchived
        ? ref.watch(
            multiCurrencyArchivedInvestmentStatsProvider(widget.investment.id),
          )
        : ref.watch(multiCurrencyInvestmentStatsProvider(widget.investment.id));

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currencyFormat = ref.watch(currencyFormatProvider);
    final isClosed = widget.investment.status == InvestmentStatus.closed;
    final typeName = investmentTypeName(widget.investment);
    final isPrivacyMode = ref.watch(privacyModeProvider);
    final selectedSegment = _selectedSegment;

    final primaryColor = isClosed ? Colors.grey : widget.investment.type.color;

    // Everything on the header takes white or ink, whichever reads better on
    // its colour (4.5:1 or more; a luminance threshold used to leave white on
    // gold at 1.4:1). The icon disc, the pills and the notes sit on a 20% veil
    // of the other tone, which only adds to the margin.
    final foregroundColor = AppColors.onFill(primaryColor);
    final veilTone = foregroundColor == Colors.white
        ? Colors.black
        : Colors.white;
    final scrimColor = veilTone.withValues(alpha: 0.2);

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.backgroundDark
          : AppColors.backgroundLight,
      body: CustomScrollView(
        // Pre-render items 500 pixels before they come into view for smoother fast scrolling
        cacheExtent: 500,
        slivers: [
          // Hero App Bar with pinned navigation
          SliverAppBar(
            expandedHeight: _heroExpandedHeight(
              context,
              hasNotes: widget.investment.notes?.isNotEmpty ?? false,
            ),
            pinned: true,
            backgroundColor: primaryColor,
            surfaceTintColor: Colors.transparent,
            leading: TonalIconAction.leading(
              TonalIconAction(
                icon: Icons.arrow_back_rounded,
                tooltip: l10n.tooltipBack,
                tone: TonalIconActionTone.onHero,
                heroFill: primaryColor,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            leadingWidth: AppSpacing.appBarLeadingWidth,
            // The expanded header below already shows the name, so the bar
            // carries it only once that header has scrolled away (#942). The
            // heading semantics are set by hand: the app bar would otherwise
            // mark the title as a heading even while it is empty.
            excludeHeaderSemantics: true,
            title: _InvestmentNameHeading(
              inToolbar: true,
              child: Text(
                widget.investment.name,
                style: AppTypography.body.copyWith(
                  color: foregroundColor,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            actions: [
              TonalIconAction(
                icon: Icons.more_vert_rounded,
                tooltip: l10n.tooltipMoreOptions,
                tone: TonalIconActionTone.onHero,
                heroFill: primaryColor,
                onPressed: () => _showOptionsSheet(context, isDark),
              ),
            ],
            actionsPadding: const EdgeInsetsDirectional.only(
              end: AppSpacing.appBarTrailingGap,
            ),
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.pin,
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [primaryColor, primaryColor.withValues(alpha: 0.8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      AppSpacing.screenEdge,
                      56,
                      AppSpacing.screenEdge,
                      16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: scrimColor,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Center(
                                child: Icon(
                                  widget.investment.type.icon,
                                  color: foregroundColor,
                                  size: 24,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _InvestmentNameHeading(
                                    inToolbar: false,
                                    child: Text(
                                      widget.investment.name,
                                      style: AppTypography.h3.copyWith(
                                        color: foregroundColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  // A Wrap: at large text sizes the CLOSED
                                  // badge drops below the type instead of
                                  // overflowing.
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scrimColor,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          typeName,
                                          style: AppTypography.small.copyWith(
                                            color: foregroundColor,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      if (isClosed) ...[
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: veilTone.withValues(
                                              alpha: 0.3,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            'CLOSED',
                                            style: AppTypography.small.copyWith(
                                              color: foregroundColor,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        // Notes section - only show if notes exist
                        if (widget.investment.notes?.isNotEmpty ?? false) ...[
                          const SizedBox(height: 12),
                          Semantics(
                            label:
                                '${l10n.notesLabel}: ${widget.investment.notes!}',
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: scrimColor,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.edit_note_rounded,
                                    color: foregroundColor,
                                    size: 16,
                                    semanticLabel: l10n.notesLabel,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      widget.investment.notes!,
                                      style: AppTypography.caption.copyWith(
                                        color: foregroundColor,
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Stats Cards
          SliverToBoxAdapter(
            child: FadeTransition(
              opacity: _fadeAnim,
              child: ScreenEdge(
                top: AppSpacing.md,
                bottom: AppSpacing.md,
                child: statsAsync.when(
                  data: (stats) => InvestmentDetailStatsSection(
                    stats: stats,
                    investment: widget.investment,
                    isDark: isDark,
                    currencyFormat: currencyFormat,
                    isPrivacyMode: isPrivacyMode,
                    onMarkClosed: () =>
                        _toggleInvestmentStatus(context, isDark),
                    onRecordPayout: () =>
                        _navigateToAddTransaction(cashFlowsAsync),
                    onRenew: () => _renewInvestment(
                      cashFlowsAsync.value ?? const [],
                      isPrivacyMode,
                    ),
                    currentHolding: stats.currentValueIsEstimate
                        ? null
                        : ref
                              .watch(
                                investmentValuationSnapshotsProvider(
                                  widget.investment.id,
                                ),
                              )
                              .firstOrNull
                              ?.holding,
                    onViewValueHistory:
                        widget.investment.isOpen &&
                            ref.watch(valuationSnapshotsActiveProvider)
                        ? () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ValueHistoryScreen(
                                investment: widget.investment,
                                firstCashFlowDate: stats.firstCashFlowDate,
                              ),
                            ),
                          )
                        : null,
                    onUpdateCurrentValue:
                        widget.investment.isOpen && !isArchived
                        ? () => showCurrentValueDialog(
                            context,
                            ref,
                            investment: widget.investment,
                            hasUserValue:
                                stats.currentValue != null &&
                                !stats.currentValueIsEstimate,
                            firstCashFlowDate: stats.firstCashFlowDate,
                          )
                        : null,
                  ),
                  loading: () => const StatsCardsSkeleton(),
                  error: (e, s) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),

          // Segmented Control for Transactions / Expected Income / Documents
          SliverToBoxAdapter(
            child: ScreenEdge(
              top: AppSpacing.xs,
              bottom: AppSpacing.md,
              child: InvestmentDetailSegmentControl(
                isDark: isDark,
                selectedSegment: selectedSegment,
                transactionCount: cashFlowsAsync.value?.length ?? 0,
                documentCount:
                    ref
                        .watch(
                          documentsByInvestmentProvider(widget.investment.id),
                        )
                        .value
                        ?.length ??
                    0,
                onSegmentChanged: (index) =>
                    setState(() => _selectedSegment = index),
              ),
            ),
          ),

          if (widget.investment.type == InvestmentType.gold &&
              selectedSegment == 0 &&
              heldGrams(settledFlows) != null)
            SliverToBoxAdapter(
              child: ScreenEdge(
                top: 0,
                bottom: AppSpacing.xs,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MetalHeldLine(
                      grams: heldGrams(settledFlows)!,
                      metal: widget.investment.metal,
                    ),
                    MetalRateCard(
                      investment: widget.investment,
                      grams: heldGrams(settledFlows)!,
                    ),
                  ],
                ),
              ),
            ),

          if (isArchived)
            SliverToBoxAdapter(
              child: ScreenEdge(
                top: AppSpacing.xs,
                bottom: AppSpacing.xs,
                child: Semantics(
                  container: true,
                  child: Text(
                    l10n.archivedReadOnlyBanner,
                    style: AppTypography.caption.copyWith(
                      color: isDark
                          ? AppColors.neutral400Dark
                          : AppColors.neutral500Light,
                    ),
                  ),
                ),
              ),
            ),

          // Content based on selected segment
          if (selectedSegment == 0) ...[
            // Cash Flows List (Transactions)
            cashFlowsAsync.when(
              data: (cashFlows) {
                if (cashFlows.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyCashFlows(isDark),
                  );
                }
                // Sort by date descending
                final sortedFlows = List<CashFlowEntity>.from(cashFlows)
                  ..sort((a, b) => b.date.compareTo(a.date));
                return ScreenSliver(
                  top: 0,
                  bottom: 0,
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final cashFlow = sortedFlows[index];
                        return CashFlowCardWidget(
                          cashFlow: cashFlow,
                          isDark: isDark,
                          currencyFormat: currencyFormat,
                          onTap: () => _navigateToEditTransaction(cashFlow),
                          onEdit: () => _navigateToEditTransaction(cashFlow),
                          onConfirmDelete: () =>
                              _confirmDeleteCashFlow(context, isDark),
                          onDeleted: () => _deleteCashFlow(cashFlow.id),
                          // A closed investment takes no new cash flows.
                          onDuplicate: isClosed
                              ? null
                              : () => _navigateToDuplicateTransaction(cashFlow),
                          isReadOnly: isArchived,
                          onReceived: () => _confirmReceived(cashFlow),
                          onNotReceived: () async {
                            if (await _confirmDeleteCashFlow(context, isDark) ==
                                true) {
                              _deleteCashFlow(cashFlow.id);
                            }
                          },
                        );
                      },
                      childCount: sortedFlows.length,
                      addAutomaticKeepAlives: true,
                      addRepaintBoundaries: true,
                    ),
                  ),
                );
              },
              loading: () => ScreenSliver(
                top: 0,
                bottom: 0,
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: const CashFlowCardSkeleton(),
                    ),
                    childCount: 4,
                  ),
                ),
              ),
              error: (err, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: _buildErrorState(isDark, err.toString()),
              ),
            ),
          ] else ...[
            // Documents Section
            SliverToBoxAdapter(
              child: ScreenEdge(
                child: DocumentListWidget(
                  investmentId: widget.investment.id,
                  isReadOnly: isClosed || isArchived,
                ),
              ),
            ),
          ],

          // Foot: the last item scrolls clear of the add button.
          const SliverFabClearance(),
        ],
      ),
      floatingActionButton: isClosed || isArchived
          ? null
          : selectedSegment == 0
          ? TransactionFab(
              hasTransactions: cashFlowsAsync.value?.isNotEmpty ?? false,
              onTap: () => _navigateToAddTransaction(cashFlowsAsync),
            )
          : DocumentFab(onTap: () => _showAddDocumentSheet(context, isDark)),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }

  void _navigateToEditTransaction(CashFlowEntity cashFlow) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AddTransactionScreen(
          investmentId: widget.investment.id,
          cashFlowToEdit: cashFlow,
        ),
      ),
    );
  }

  void _navigateToDuplicateTransaction(CashFlowEntity cashFlow) {
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: AnalyticsScreens.addCashFlow),
        builder: (context) => AddTransactionScreen(
          investmentId: widget.investment.id,
          cashFlowToDuplicate: cashFlow,
        ),
      ),
    );
  }

  void _navigateToAddTransaction(
    AsyncValue<List<CashFlowEntity>> cashFlowsAsync,
  ) {
    final hasTransactions = cashFlowsAsync.value?.isNotEmpty ?? false;
    final smartDefaultType = TransactionFab.getSmartDefaultType(
      hasTransactions,
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: AnalyticsScreens.addCashFlow),
        builder: (context) => AddTransactionScreen(
          investmentId: widget.investment.id,
          initialType: smartDefaultType,
        ),
      ),
    );
  }

  void _deleteCashFlow(String cashFlowId) {
    ref.read(investmentNotifierProvider.notifier).deleteCashFlow(cashFlowId);
    AppFeedback.showSuccess(context, 'Transaction deleted');
  }

  /// "Received" on a payment awaiting confirmation: it counts from now on.
  Future<void> _confirmReceived(CashFlowEntity cashFlow) async {
    try {
      await ref
          .read(investmentNotifierProvider.notifier)
          .confirmCashFlowReceived(cashFlow);
    } catch (_) {
      if (mounted) {
        AppFeedback.showError(context, 'Could not confirm the payment');
      }
    }
  }

  Widget _buildEmptyCashFlows(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_rounded,
              size: 40,
              color: widget.investment.type.textColor(
                isDark ? Brightness.dark : Brightness.light,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'No Cash Flows Yet',
              style: AppTypography.body.copyWith(
                color: isDark ? Colors.white : AppColors.neutral900Light,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (!(widget.investment.status == InvestmentStatus.closed ||
                widget.investment.isArchived)) ...[
              const SizedBox(height: 4),
              Text(
                'Tap + Add to start tracking',
                textAlign: TextAlign.center,
                style: AppTypography.caption.copyWith(
                  color: isDark
                      ? AppColors.neutral400Dark
                      : AppColors.neutral500Light,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(bool isDark, String error) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.dangerTintLight.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: isDark ? AppColors.errorDark : AppColors.errorLight,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Unable to load data',
              style: AppTypography.body.copyWith(
                color: isDark ? Colors.white : AppColors.neutral900Light,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Check your connection and try again',
              textAlign: TextAlign.center,
              style: AppTypography.caption.copyWith(
                color: isDark
                    ? AppColors.neutral400Dark
                    : AppColors.neutral500Light,
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () {
                if (widget.investment.isArchived) {
                  ref.invalidate(
                    archivedCashFlowsByInvestmentProvider(widget.investment.id),
                  );
                } else {
                  ref.invalidate(
                    cashFlowsByInvestmentProvider(widget.investment.id),
                  );
                }
              },
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool?> _confirmDeleteCashFlow(
    BuildContext context,
    bool isDark,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await AppFeedback.showConfirmDialog(
      context: context,
      title: l10n.deleteTransaction,
      message: l10n.actionCannotBeUndone,
      confirmText: l10n.delete,
    );
    return confirmed;
  }

  Future<void> _confirmDeleteInvestment(
    BuildContext context,
    bool isDark,
  ) async {
    // Capture navigator and messenger upfront before any async operations
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);

    final confirmed = await AppFeedback.showConfirmDialog(
      context: context,
      title: l10n.deleteInvestment,
      message: l10n.deleteInvestmentKeptMessage(widget.investment.name),
      confirmText: l10n.delete,
    );

    if (confirmed && mounted) {
      try {
        final notifier = ref.read(investmentNotifierProvider.notifier);
        await notifier.moveToBin(widget.investment.id);
        HapticFeedback.mediumImpact();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.investmentMovedToBin)),
              ],
            ),
            backgroundColor: isDark
                ? AppColors.successDark
                : AppColors.successLight,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        navigator.pop();
      } catch (e) {
        HapticFeedback.heavyImpact();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  Icons.error_rounded,
                  color: AppColors.onFill(
                    isDark ? AppColors.errorDark : AppColors.errorLight,
                  ),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.failedToDeleteInvestment)),
              ],
            ),
            backgroundColor: isDark
                ? AppColors.errorDark
                : AppColors.errorLight,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  /// Asks for the new term and renews the matured deposit in one write. The
  /// screen then closes, like closing does: it holds the old term.
  bool _renewing = false;

  Future<void> _renewInvestment(
    List<CashFlowEntity> cashFlows,
    bool isPrivacyMode,
  ) async {
    if (_renewing) return;
    if (InvestmentRenewal.hasPayoutRecorded(widget.investment, cashFlows)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).renewPayoutRecorded),
        ),
      );
      return;
    }
    final investment = widget.investment;
    final maturity = investment.maturityDate;
    if (maturity == null) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    // What the deposit is worth on its maturity day: the one implementation
    // of current value (money rule 3), or nothing to prefill.
    final guess = CurrentValueCalculator.valuationOf(
      investment,
      cashFlows,
      asOf: maturity,
    );
    final input = await showRenewFdSheet(
      context,
      maturityDate: maturity,
      currencySymbol: getCurrencySymbol(investment.currency),
      locale: getCurrencyLocale(investment.currency),
      // Only an estimate of the maturity amount; an older manual value or
      // snapshot is not what the bank paid.
      paidOutGuess:
          guess != null &&
              guess.currency == investment.currency &&
              (guess.source == ValuationSource.accruedInterest ||
                  guess.source == ValuationSource.outstandingPrincipal)
          ? MoneyPrecision.round(
              guess.amount,
              currencyCode: investment.currency,
            )
          : null,
      currentRate: investment.expectedRate,
      currentTenureMonths: investment.tenureMonths,
      hideGuess: isPrivacyMode,
    );
    if (input == null || !mounted) return;
    _renewing = true;
    try {
      await ref
          .read(investmentNotifierProvider.notifier)
          .renewInvestment(
            id: investment.id,
            maturityAmount: input.maturityAmount,
            renewedAmount: input.renewedAmount,
            ratePercent: input.ratePercent,
            tenureMonths: input.tenureMonths,
          );
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(SnackBar(content: Text(l10n.renewDone)));
      navigator.pop();
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.renewFailed)));
      }
    } finally {
      _renewing = false;
    }
  }

  void _toggleInvestmentStatus(BuildContext context, bool isDark) async {
    final isClosed = widget.investment.status == InvestmentStatus.closed;
    // Capture navigator and messenger upfront before any async operations
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final successMessage = 'Investment ${isClosed ? 'reopened' : 'closed'}';
    final errorMessage =
        'Failed to ${isClosed ? 'reopen' : 'close'} investment';

    final confirmed = await AppFeedback.showConfirmDialog(
      context: context,
      title: '${isClosed ? 'Reopen' : 'Close'} Investment?',
      message: isClosed
          ? 'This will reopen the investment and allow adding new transactions.'
          : 'This will mark the investment as closed. You can reopen it later if needed.',
      confirmText: isClosed ? 'Reopen' : 'Close',
      isDestructive: false,
    );

    if (confirmed && mounted) {
      try {
        if (isClosed) {
          await ref
              .read(investmentNotifierProvider.notifier)
              .reopenInvestment(widget.investment.id);
        } else {
          await ref
              .read(investmentNotifierProvider.notifier)
              .closeInvestment(widget.investment.id);
        }
        HapticFeedback.mediumImpact();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(successMessage)),
              ],
            ),
            backgroundColor: isDark
                ? AppColors.successDark
                : AppColors.successLight,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        navigator.pop();
      } catch (e) {
        HapticFeedback.heavyImpact();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  Icons.error_rounded,
                  color: AppColors.onFill(
                    isDark ? AppColors.errorDark : AppColors.errorLight,
                  ),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(errorMessage)),
              ],
            ),
            backgroundColor: isDark
                ? AppColors.errorDark
                : AppColors.errorLight,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  void _showAddDocumentSheet(BuildContext context, bool isDark) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          AddDocumentSheet(investmentId: widget.investment.id),
    );
  }

  void _showOptionsSheet(BuildContext context, bool isDark) {
    final isClosed = widget.investment.status == InvestmentStatus.closed;
    final isArchived = widget.investment.isArchived;
    // Store a reference to screen's context before entering the builder
    final screenContext = context;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.neutral600Dark
                      : AppColors.neutral300Light,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              if (!isArchived)
                ListTile(
                  leading: Icon(
                    Icons.edit_rounded,
                    color: AppColors.primaryLight,
                  ),
                  title: Text(
                    'Edit Investment',
                    style: AppTypography.body.copyWith(
                      color: isDark ? Colors.white : AppColors.neutral900Light,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    final navigator = Navigator.of(screenContext);
                    navigator
                        .push(
                          MaterialPageRoute(
                            builder: (_) => AddInvestmentScreen(
                              investmentToEdit: widget.investment,
                            ),
                          ),
                        )
                        .then((result) {
                          if (result == true && mounted) {
                            navigator.pop();
                          }
                        });
                  },
                ),
              if (!isArchived)
                ListTile(
                  leading: Icon(
                    isClosed ? Icons.lock_open_rounded : Icons.lock_rounded,
                    color: AppColors.graphAmber,
                  ),
                  title: Text(
                    isClosed ? 'Reopen Investment' : 'Close Investment',
                    style: AppTypography.body.copyWith(
                      color: isDark ? Colors.white : AppColors.neutral900Light,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _toggleInvestmentStatus(screenContext, isDark);
                  },
                ),
              ListTile(
                leading: Icon(
                  isArchived ? Icons.unarchive_rounded : Icons.archive_rounded,
                  color: AppColors.graphTeal,
                ),
                title: Text(
                  isArchived ? 'Unarchive Investment' : 'Archive Investment',
                  style: AppTypography.body.copyWith(
                    color: isDark ? Colors.white : AppColors.neutral900Light,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _toggleArchiveStatus(screenContext, isDark);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_rounded,
                  color: isDark ? AppColors.errorDark : AppColors.errorLight,
                ),
                title: Text(
                  'Delete Investment',
                  style: AppTypography.body.copyWith(
                    color: isDark ? AppColors.errorDark : AppColors.errorLight,
                  ),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _confirmDeleteInvestment(screenContext, isDark);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleArchiveStatus(BuildContext context, bool isDark) async {
    final isArchived = widget.investment.isArchived;
    // Capture navigator and messenger upfront before any async operations
    final navigator = Navigator.of(context);
    final detailRoute = ModalRoute.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final successMessage = isArchived
        ? l10n.investmentRestored
        : l10n.investmentArchived;
    final errorMessage = isArchived
        ? l10n.unarchiveInvestmentFailed
        : l10n.archiveInvestmentFailed;

    // Says what archiving does to the totals, goals and FIRE, and which
    // goals it changes.
    final confirmed = await confirmArchiveToggle(
      context,
      ref,
      widget.investment,
    );

    if (confirmed && mounted) {
      try {
        if (isArchived) {
          await ref
              .read(investmentNotifierProvider.notifier)
              .unarchiveInvestment(widget.investment.id);
        } else {
          await ref
              .read(investmentNotifierProvider.notifier)
              .archiveInvestment(widget.investment.id);
        }
        HapticFeedback.mediumImpact();
        messenger.showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(successMessage)),
              ],
            ),
            backgroundColor: isDark
                ? AppColors.successDark
                : AppColors.successLight,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        // Navigate back after either change: this screen holds the old entity,
        // and after unarchive its Delete would target a stale archived copy.
        // Remove this screen's own route: pop() would close whatever is on
        // top, such as an options sheet opened while the write was pending.
        if (mounted) {
          if (detailRoute != null) {
            // Close sheets and dialogs above this screen first: they would
            // outlive it with a stale context.
            navigator.popUntil((r) => r == detailRoute || r is! PopupRoute);
            navigator.removeRoute(detailRoute);
          } else {
            navigator.pop();
          }
        }
      } catch (e) {
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(
                    Icons.error_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(errorMessage)),
                ],
              ),
              backgroundColor: isDark
                  ? AppColors.errorDark
                  : AppColors.errorLight,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
        }
      }
    }
  }
}

/// The investment name as the page heading, either in the expanded header or
/// in the pinned app bar (#942). The two hand over at one collapse point: the
/// header copy fades out before it, the app bar copy fades in after it, so the
/// name is never visible twice and exactly one copy is a heading for screen
/// readers. The handoff depends only on how far the bar has collapsed, so it
/// holds for both header heights (with and without notes).
class _InvestmentNameHeading extends StatelessWidget {
  const _InvestmentNameHeading({required this.inToolbar, required this.child});

  /// Collapse fraction where the heading moves to the app bar.
  static const double _handoff = 0.5;

  /// How much of the collapse each copy takes to fade.
  static const double _fade = 0.2;

  final bool inToolbar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final settings = context
        .dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final range = settings == null
        ? 0.0
        : settings.maxExtent - settings.minExtent;
    // 0 when fully expanded, 1 when fully collapsed. A bar that cannot
    // collapse keeps the name in the header.
    final collapsed = range <= 0
        ? 0.0
        : (1 - (settings!.currentExtent - settings.minExtent) / range).clamp(
            0.0,
            1.0,
          );
    final heading = Semantics(
      header: true,
      // Names the screen for screen readers, as the app bar title did, except
      // on Apple platforms (same as AppBar).
      namesRoute: switch (Theme.of(context).platform) {
        TargetPlatform.iOS || TargetPlatform.macOS => null,
        _ => true,
      },
      child: child,
    );
    if (inToolbar) {
      if (collapsed < _handoff) return const SizedBox.shrink();
      return Opacity(
        opacity: Interval(_handoff, _handoff + _fade).transform(collapsed),
        // Stays the heading from the handoff on, even before it shows.
        alwaysIncludeSemantics: true,
        child: heading,
      );
    }
    // At zero opacity the header copy also leaves the semantics tree, which
    // happens exactly at the handoff. It keeps its size so the header does
    // not reflow while scrolling.
    return Opacity(
      opacity: 1 - Interval(_handoff - _fade, _handoff).transform(collapsed),
      child: heading,
    );
  }
}
