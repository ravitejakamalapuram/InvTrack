import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/calculations/upcoming_events.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/widgets/glass_card.dart';
import 'package:inv_tracker/features/upcoming/presentation/providers/upcoming_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Overview entry to the calendar: the next date, or how many investments are
/// past maturity. Hidden when there is nothing to show. Dates only, no amounts.
class UpcomingCard extends ConsumerWidget {
  const UpcomingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Loading and error both show nothing: the card is only a shortcut. The
    // calendar screen itself shows the error with a retry.
    final data = ref.watch(upcomingCalendarProvider).asData?.value;
    if (data == null) return const SizedBox.shrink();
    final next = data.events.next;
    final matured = data.events.matured.length;
    if (next == null && matured == 0) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final locale = Localizations.localeOf(context).toString();
    final line = next != null
        ? (next.kind == UpcomingEventKind.maturity
              ? l10n.upcomingCardNextMaturity(
                  data.investments[next.investmentId]?.name ?? '',
                  DateFormat.yMMMd(locale).format(next.date),
                )
              : l10n.upcomingCardNextPayment(
                  data.investments[next.investmentId]?.name ?? '',
                  DateFormat.yMMMd(locale).format(next.date),
                ))
        : l10n.upcomingCardMaturedOnly(matured);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: GlassCard(
        semanticLabel: l10n.upcomingCardSemantics(line),
        onTap: () => context.push('/upcoming'),
        child: Row(
          children: [
            Icon(Icons.event_outlined, color: muted),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.upcomingTitle, style: AppTypography.bodyMedium),
                  Text(line, style: AppTypography.small.copyWith(color: muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: muted),
          ],
        ),
      ),
    );
  }
}
