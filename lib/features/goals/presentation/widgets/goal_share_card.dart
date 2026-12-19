import 'package:flutter/material.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/features/goals/domain/entities/goal_progress.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// The picture shared for a reached goal milestone: the milestone and its
/// percentage only. It never carries the goal's name, target or an amount, so
/// it is the same in privacy mode. Fixed size and colours.
class GoalShareCard extends StatelessWidget {
  static const double width = 360;
  static const double height = 360;

  final GoalMilestone milestone;

  const GoalShareCard({super.key, required this.milestone});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const onFill = Colors.white;
    final line = l10n.goalShareCardLine(milestone.percentage);
    return MediaQuery.withNoTextScaling(
      child: Semantics(
        label: '${milestone.displayName}. $line',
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
                const Spacer(),
                Text(milestone.emoji, style: const TextStyle(fontSize: 48)),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  milestone.displayName,
                  style: AppTypography.h2.copyWith(color: onFill),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(line, style: AppTypography.h3.copyWith(color: onFill)),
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
