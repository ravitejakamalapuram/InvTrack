import 'package:flutter/material.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/features/investment/presentation/utils/return_display.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// The picture sent when someone shares InvTrack. Percentages only (the
/// optional XIRR), never an amount or a name. Fixed size and colours so it
/// looks the same whatever the sender's theme.
class AppShareCard extends StatelessWidget {
  static const double width = 360;
  static const double height = 360;

  /// Shown only when the user opted in; the caller has already checked it may
  /// be shared (not privacy mode, an annualised figure).
  final ReturnDisplay? xirr;

  const AppShareCard({super.key, this.xirr});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const onFill = Colors.white;
    final figure = xirr;
    return MediaQuery.withNoTextScaling(
      child: Semantics(
        label: [
          'InvTrack',
          l10n.shareMessageIntro,
          if (figure != null)
            l10n.shareMessageXirrLine(
              figure.metricLabel(l10n),
              figure.primaryText(l10n, showSign: true),
            ),
        ].join('. '),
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
                Row(
                  children: [
                    Image.asset(
                      'assets/icons/app_icon_mark.png',
                      width: 40,
                      height: 40,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      'InvTrack',
                      style: AppTypography.h2.copyWith(color: onFill),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  l10n.shareMessageIntro,
                  style: AppTypography.h3.copyWith(color: onFill),
                ),
                if (figure != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    figure.metricLabel(l10n),
                    style: AppTypography.caption.copyWith(
                      color: onFill.withValues(alpha: 0.85),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      figure.primaryText(l10n, showSign: true),
                      maxLines: 1,
                      style: AppTypography.number.copyWith(color: onFill),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  l10n.shareCardFooter,
                  style: AppTypography.bodyMedium.copyWith(
                    color: onFill,
                    fontWeight: FontWeight.w700,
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
