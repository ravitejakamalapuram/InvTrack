import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/features/goals/domain/entities/goal_progress.dart';
import 'package:inv_tracker/features/goals/presentation/widgets/goal_share_card.dart';
import 'package:inv_tracker/features/settings/presentation/providers/app_share_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// The highest milestone worth sharing (25% or more), or null when the goal
/// has none yet.
GoalMilestone? shareableGoalMilestone(GoalProgress? progress) {
  if (progress == null) return null;
  final reached = progress.achievedMilestones.where(
    (m) => m.percentage >= GoalMilestone.quarter.percentage,
  );
  if (reached.isEmpty) return null;
  return reached.reduce((a, b) => a.percentage >= b.percentage ? a : b);
}

Future<void> showGoalShareSheet(
  BuildContext context, {
  required GoalMilestone milestone,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => GoalShareSheet(milestone: milestone),
);

class GoalShareSheet extends ConsumerStatefulWidget {
  final GoalMilestone milestone;

  const GoalShareSheet({super.key, required this.milestone});

  @override
  ConsumerState<GoalShareSheet> createState() => _GoalShareSheetState();
}

class _GoalShareSheetState extends ConsumerState<GoalShareSheet> {
  final _cardKey = GlobalKey();
  bool _busy = false;
  bool _failed = false;

  Future<void> _share({required bool whatsApp}) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final analytics = ref.read(analyticsServiceProvider);
    final boundary = _cardKey.currentContext?.findRenderObject();
    final caption =
        '${l10n.goalShareCaption(widget.milestone.percentage)}\n'
        '${AppShareLinks.playListing(ShareChannel.goalShare)}';
    setState(() {
      _busy = true;
      _failed = false;
    });
    final opened = await shareCardPicture(
      ref,
      boundary: boundary is RenderRepaintBoundary ? boundary : null,
      whatsApp: whatsApp,
      caption: caption,
      log: (channel) => analytics.logGoalShared(
        channel: channel,
        milestone: widget.milestone.percentage,
      ),
    );
    if (!mounted) return;
    if (opened) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.goalShareTitle, style: AppTypography.h3),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: FittedBox(
                child: RepaintBoundary(
                  key: _cardKey,
                  child: GoalShareCard(milestone: widget.milestone),
                ),
              ),
            ),
            if (_failed)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  l10n.shareOpenFailed,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: _busy ? null : () => _share(whatsApp: true),
              icon: const Icon(Icons.chat),
              label: Text(l10n.shareOnWhatsApp),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _share(whatsApp: false),
              icon: const Icon(Icons.ios_share),
              label: Text(l10n.shareMoreApps),
            ),
          ],
        ),
      ),
    );
  }
}
