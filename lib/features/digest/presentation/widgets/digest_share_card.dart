import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/features/digest/domain/digest_share.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// The one-line headline of a share card, e.g. "Payouts up 12%". Percent
/// words only; it never carries an amount.
String digestShareHeadline(
  AppLocalizations l10n,
  DigestShare share,
  String locale,
) {
  final percent = share.changePercent;
  final shown = percent == null
      ? ''
      : (share.changeCapped ? '$percent+' : '$percent');
  switch (share.trend) {
    case DigestShareTrend.up:
      return l10n.digestShareUp(shown);
    case DigestShareTrend.down:
      return l10n.digestShareDown(shown);
    case DigestShareTrend.same:
      return l10n.digestShareSame(
        DateFormat.MMMM(locale).format(share.month.previous.start),
      );
    case DigestShareTrend.first:
      return l10n.digestShareFirst;
    case DigestShareTrend.unknown:
      return l10n.digestShareUnknown;
  }
}

String _typeName(AppLocalizations l10n, DigestShareSlice slice) =>
    slice.type?.displayName ?? l10n.digestShareOtherTypes;

/// Plain-text version of the mix for screen readers.
String digestShareMixSpoken(AppLocalizations l10n, DigestShare share) => share
    .mix
    .map((s) => l10n.digestShareMixRowSemantics(_typeName(l10n, s), s.percent))
    .join(', ');

/// The image that is shared: percentages only, the same in privacy mode and
/// out of it because it holds no amount, name or count. Fixed size and
/// colours so the shared picture does not depend on the sender's theme.
class DigestShareCard extends StatelessWidget {
  static const double width = 360;
  static const double height = 450;

  final DigestShare share;

  const DigestShareCard({super.key, required this.share});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final monthName = DateFormat.MMMM(locale).format(share.month.start);
    final headline = digestShareHeadline(l10n, share, locale);
    const onFill = Colors.white;

    return MediaQuery.withNoTextScaling(
      child: Semantics(
        label: l10n.digestShareSemantics(
          monthName,
          headline,
          digestShareMixSpoken(l10n, share),
        ),
        excludeSemantics: true,
        child: Container(
          width: width,
          height: height,
          padding: const EdgeInsets.all(AppSpacing.xl),
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(24),
          ),
          child: DefaultTextStyle(
            style: AppTypography.body.copyWith(color: onFill),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.digestShareTitle(monthName),
                  style: AppTypography.h2.copyWith(color: onFill),
                ),
                const SizedBox(height: AppSpacing.md),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    headline,
                    maxLines: 1,
                    style: AppTypography.number.copyWith(color: onFill),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                for (final slice in share.mix) _MixRow(slice: slice),
                const Spacer(),
                Text(
                  'InvTrack',
                  style: AppTypography.bodyMedium.copyWith(
                    color: onFill,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  l10n.monthlyRecapArchivedNote,
                  style: AppTypography.caption.copyWith(
                    color: onFill.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MixRow extends StatelessWidget {
  final DigestShareSlice slice;

  const _MixRow({required this.slice});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              _typeName(l10n, slice),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(color: Colors.white),
            ),
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: slice.percent / 100,
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            '${slice.percent}%',
            style: AppTypography.caption.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
