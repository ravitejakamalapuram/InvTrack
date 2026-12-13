import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/calculations/upcoming_events.dart';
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
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/upcoming/presentation/providers/upcoming_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Maturity and payout calendar: what is coming up, month by month.
/// Mock: design/system/screens/upcoming-calendar.md
class UpcomingScreen extends ConsumerWidget {
  const UpcomingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).toString();
    final calendar = ref.watch(upcomingCalendarProvider);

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
          l10n.upcomingTitle,
          style: AppTypography.h2.copyWith(
            color: isDark ? Colors.white : AppColors.neutral900Light,
          ),
        ),
      ),
      body: calendar.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) {
          LoggerService.warn('Upcoming calendar failed to load', error: error);
          return EmptyStateWidget(
            icon: Icons.cloud_off_rounded,
            title: l10n.upcomingLoadError,
            message: l10n.pleaseTryAgain,
            actionLabel: l10n.retry,
            actionIcon: Icons.refresh_rounded,
            onAction: () {
              ref.invalidate(allInvestmentsProvider);
              ref.invalidate(allCashFlowsStreamProvider);
            },
          );
        },
        data: (data) {
          final events = data.events;
          if (events.upcoming.isEmpty && events.matured.isEmpty) {
            return EmptyStateWidget(
              icon: Icons.event_available_outlined,
              title: l10n.upcomingEmptyTitle,
              message: l10n.upcomingEmptyHint,
            );
          }
          final muted = isDark
              ? AppColors.textSecondaryDark
              : AppColors.textSecondaryLight;
          // Lightweight entries only; widgets and date labels are built
          // lazily by the builder.
          final items = <_Entry>[
            const _Entry.note(),
            if (events.matured.isNotEmpty) const _Entry.maturedHeading(),
            for (final e in events.matured) _Entry.event(e, matured: true),
          ];
          DateTime? month;
          for (final e in events.upcoming) {
            final first = DateTime(e.date.year, e.date.month);
            if (first != month) {
              month = first;
              items.add(_Entry.month(first));
            }
            items.add(_Entry.event(e));
          }
          return ListView.builder(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.screenEdge,
              AppSpacing.md,
              AppSpacing.screenEdge,
              AppSpacing.xxl,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              switch (item.kind) {
                case _EntryKind.note:
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Text(
                      l10n.upcomingNote,
                      style: AppTypography.small.copyWith(color: muted),
                    ),
                  );
                case _EntryKind.maturedHeading:
                  return _Heading(l10n.upcomingMaturedHeading);
                case _EntryKind.month:
                  return _Heading(DateFormat.yMMMM(locale).format(item.month!));
                case _EntryKind.event:
                  final e = item.event!;
                  return _EventRow(
                    event: e,
                    name: data.investments[e.investmentId]?.name ?? '',
                    locale: locale,
                    matured: item.matured,
                  );
              }
            },
          );
        },
      ),
    );
  }
}

enum _EntryKind { note, maturedHeading, month, event }

/// One list position, without any widget: built lazily by the list.
class _Entry {
  final _EntryKind kind;
  final DateTime? month;
  final UpcomingEvent? event;
  final bool matured;

  const _Entry.note() : this._(_EntryKind.note);
  const _Entry.maturedHeading() : this._(_EntryKind.maturedHeading);
  const _Entry.month(DateTime month) : this._(_EntryKind.month, month: month);
  const _Entry.event(UpcomingEvent event, {bool matured = false})
    : this._(_EntryKind.event, event: event, matured: matured);
  const _Entry._(this.kind, {this.month, this.event, this.matured = false});
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.sm),
    child: Semantics(header: true, child: Text(text, style: AppTypography.h3)),
  );
}

/// The symbol for [code]; an unsupported code is shown as itself, never as
/// another currency's symbol (getCurrencySymbol falls back to INR).
String _symbolFor(String code) {
  final symbol = getCurrencySymbol(code);
  return code != 'INR' && symbol == getCurrencySymbol('INR') ? code : symbol;
}

class _EventRow extends ConsumerWidget {
  final UpcomingEvent event;
  final String name;
  final String locale;
  final bool matured;

  const _EventRow({
    required this.event,
    required this.name,
    required this.locale,
    this.matured = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPrivate = ref.watch(privacyModeProvider);
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final isPayout = event.kind == UpcomingEventKind.payout;
    final date = DateFormat.yMMMd(locale).format(event.date);
    final label = matured
        ? l10n.upcomingMaturedOn(date)
        : isPayout
        ? l10n.upcomingPaymentDue
        : l10n.upcomingMatures;
    final subtitle = matured ? label : '$label · $date';
    // A payout keeps its own currency: never summed or converted here.
    final symbol = isPayout ? _symbolFor(event.currency!) : '';
    final amountText = isPayout
        ? formatCompactCurrency(
            event.amount!,
            symbol: symbol,
            locale: getCurrencyLocale(event.currency!),
          )
        : null;
    final spoken = amountText == null
        ? l10n.upcomingRowSemanticsNoAmount(name, label, date)
        : l10n.upcomingRowSemantics(
            name,
            label,
            date,
            isPrivate
                ? l10n.hiddenAmount
                : AccessibilityUtils.formatCurrencyForScreenReader(
                    event.amount!,
                    symbol,
                    locale: getCurrencyLocale(event.currency!),
                  ),
          );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.listItemSpacing),
      child: GlassCard(
        semanticLabel: spoken,
        onTap: () => context.push('/investments/${event.investmentId}'),
        child: Row(
          children: [
            Icon(
              matured
                  ? Icons.event_busy_outlined
                  : isPayout
                  ? Icons.payments_outlined
                  : Icons.event_outlined,
              color: muted,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: AppTypography.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.small.copyWith(color: muted),
                  ),
                ],
              ),
            ),
            if (amountText != null) ...[
              const SizedBox(width: AppSpacing.sm),
              MaskedAmountText(
                text: amountText,
                style: AppTypography.bodyMedium,
              ),
            ],
            Icon(Icons.chevron_right, color: muted),
          ],
        ),
      ),
    );
  }
}
