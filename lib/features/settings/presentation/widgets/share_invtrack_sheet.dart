/// The Share InvTrack bottom sheet. See design/system/screens/share-and-rate.md.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/features/settings/presentation/providers/app_share_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

Future<void> showShareInvTrackSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const ShareInvTrackSheet(),
    );

class ShareInvTrackSheet extends ConsumerStatefulWidget {
  const ShareInvTrackSheet({super.key});

  @override
  ConsumerState<ShareInvTrackSheet> createState() => _ShareInvTrackSheetState();
}

class _ShareInvTrackSheetState extends ConsumerState<ShareInvTrackSheet> {
  // Opt-in, per share: always off when the sheet opens.
  bool _includeXirr = false;

  Future<void> _share(ShareChannel channel) async {
    final navigator = Navigator.of(context);
    final opened = await shareInvTrack(
      context,
      ref,
      channel: channel,
      includeXirr: _includeXirr,
    );
    if (opened && navigator.mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final xirr = ref.watch(shareableXirrProvider);
    final privacy = ref.watch(privacyModeProvider);
    // The figure can vanish while the sheet is open (privacy mode turned on).
    final include = _includeXirr && xirr != null;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.shareInvTrack, style: AppTypography.h3),
            SizedBox(height: AppSpacing.xs),
            Text(l10n.shareSheetSubtitle, style: AppTypography.bodyMedium),
            SizedBox(height: AppSpacing.md),
            if (xirr != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.shareIncludeXirr),
                subtitle: Text(l10n.shareIncludeXirrHint),
                value: include,
                onChanged: (v) => setState(() => _includeXirr = v),
              )
            else if (privacy)
              Padding(
                padding: EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(l10n.shareXirrPrivacyOff),
              ),
            SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: () => _share(ShareChannel.whatsapp),
              icon: const Icon(Icons.chat),
              label: Text(l10n.shareOnWhatsApp),
            ),
            SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () => _share(ShareChannel.shareSheet),
              icon: const Icon(Icons.ios_share),
              label: Text(l10n.shareMoreApps),
            ),
          ],
        ),
      ),
    );
  }
}
