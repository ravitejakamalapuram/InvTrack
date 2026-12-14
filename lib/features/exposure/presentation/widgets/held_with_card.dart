import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/widgets/glass_card.dart';
import 'package:inv_tracker/features/exposure/presentation/providers/held_with_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Overview entry to the "Held with" screen: a bank above the ₹5 lakh
/// deposit-insurance cover (not in privacy mode), or else the largest bank or
/// platform's share. Hidden until an open investment has a bank or platform.
/// No amounts.
class HeldWithCard extends ConsumerWidget {
  const HeldWithCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Loading and error show nothing: the card is only a shortcut, and the
    // screen itself shows the error with a retry.
    final data = switch (ref.watch(heldWithExposureProvider)) {
      AsyncData(:final value) => value,
      AsyncLoading() || AsyncError() => null,
    };
    if (data == null || !data.hasNamedGroup) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    // Privacy mode hides the warning: "above ₹5 lakh" tells an onlooker how
    // much is held (owner decision on #1288).
    final above = ref.watch(privacyModeProvider) ? const [] : data.aboveCover;
    final largest = data.named.first;
    final String line;
    if (above.length == 1) {
      line = l10n.heldWithCardAboveCover(above.single.name!);
    } else if (above.length > 1) {
      line = l10n.heldWithCardAboveCoverMany(above.length);
    } else if (largest.total > 0) {
      line = l10n.heldWithCardLargest(
        largest.name!,
        NumberFormat.percentPattern(
          Localizations.localeOf(context).toString(),
        ).format(largest.share),
      );
    } else {
      // Nothing valued yet: no share to show.
      return const SizedBox.shrink();
    }
    final warn = above.isNotEmpty;
    final lineColor = warn
        ? (isDark ? AppColors.warningDark : AppColors.warningTextLight)
        : muted;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: GlassCard(
        semanticLabel: l10n.heldWithCardSemantics(line),
        onTap: () => context.push('/held-with'),
        child: Row(
          children: [
            Icon(
              warn
                  ? Icons.warning_amber_rounded
                  : Icons.account_balance_outlined,
              color: warn ? lineColor : muted,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.heldWithTitle, style: AppTypography.bodyMedium),
                  Text(
                    line,
                    style: AppTypography.small.copyWith(color: lineColor),
                  ),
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
