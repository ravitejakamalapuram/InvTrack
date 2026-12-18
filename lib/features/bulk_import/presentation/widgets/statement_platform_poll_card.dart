import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/widgets/glass_card.dart';
import 'package:inv_tracker/features/bulk_import/data/statement_platform.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Asks which platform's statements the user would import, and counts the
/// answers with `import_platform_requested` (A48, #809), so one importer is
/// built for the platform people ask for most.
///
/// Mock: `design/system/screens/import-platform-poll.md`.
class StatementPlatformPollCard extends ConsumerStatefulWidget {
  const StatementPlatformPollCard({super.key});

  @override
  ConsumerState<StatementPlatformPollCard> createState() =>
      _StatementPlatformPollCardState();
}

class _StatementPlatformPollCardState
    extends ConsumerState<StatementPlatformPollCard> {
  /// Remembered on this device, so the question is asked once and each person
  /// is counted once, not once per visit.
  static const _answeredKey = 'import_platform_poll_answered';

  late bool _answered =
      ref.read(sharedPreferencesProvider).getBool(_answeredKey) ?? false;

  Future<void> _choose() async {
    final l10n = AppLocalizations.of(context);
    // Read before the await: the answer is counted even if the screen closes
    // while the sheet is open.
    final analytics = ref.read(analyticsServiceProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    final platform = await showModalBottomSheet<StatementPlatform>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.importPlatformPollSheetTitle,
                    style: AppTypography.h4,
                  ),
                ),
              ),
              for (final option in StatementPlatform.values)
                ListTile(
                  title: Text(platformLabel(option, l10n)),
                  onTap: () => Navigator.of(context).pop(option),
                ),
            ],
          ),
        ),
      ),
    );
    if (platform == null) return;
    await prefs.setBool(_answeredKey, true);
    if (mounted) setState(() => _answered = true);
    await analytics.logImportPlatformRequested(platform: platform.analyticsId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.importPlatformPollTitle,
                style: AppTypography.h4,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Semantics(
              liveRegion: _answered,
              child: Text(
                _answered
                    ? l10n.importPlatformPollThanks
                    : l10n.importPlatformPollBody,
                style: AppTypography.caption,
              ),
            ),
            if (!_answered) ...[
              const SizedBox(height: AppSpacing.xs),
              TextButton(
                onPressed: _choose,
                child: Text(l10n.importPlatformPollButton),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The name shown for [platform]: its brand name, or the translated label of
/// a generic option.
String platformLabel(StatementPlatform platform, AppLocalizations l10n) =>
    platform.brandName ??
    switch (platform) {
      StatementPlatform.bankFd => l10n.importPlatformBankFd,
      StatementPlatform.incomeTaxAis => l10n.importPlatformIncomeTaxAis,
      StatementPlatform.other => l10n.importPlatformOther,
      // Brand-named platforms never reach here (brandName is set).
      _ => platform.analyticsId,
    };
