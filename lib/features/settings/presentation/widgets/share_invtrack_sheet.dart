/// The Share InvTrack bottom sheet. See design/system/screens/share-and-rate.md.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/growth/app_share_message.dart';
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
  bool _busy = false;
  bool _failed = false;

  Future<void> _share(ShareChannel channel) async {
    if (_busy) return;
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _failed = false;
    });
    final opened = await shareInvTrack(
      context,
      ref,
      channel: channel,
      includeXirr: _includeXirr,
    );
    if (!mounted) return;
    if (opened) {
      navigator.pop();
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
    final xirr = ref.watch(shareableXirrProvider);
    final privacy = ref.watch(privacyModeProvider);
    // The figure can vanish while the sheet is open (privacy mode turned on).
    final include = _includeXirr && xirr != null;
    // Switch off again when the figure goes away, so it never comes back on.
    ref.listen(shareableXirrProvider, (_, next) {
      if (next == null && _includeXirr) setState(() => _includeXirr = false);
    });
    final preview = AppShareMessage.build(
      l10n,
      channel: ShareChannel.whatsapp,
      xirr: include ? xirr : null,
    );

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
            Container(
              padding: EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                border: Border.all(color: Theme.of(context).dividerColor),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(preview, style: AppTypography.bodyMedium),
            ),
            SizedBox(height: AppSpacing.sm),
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
            if (_failed)
              Padding(
                padding: EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  l10n.shareOpenFailed,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: _busy ? null : () => _share(ShareChannel.whatsapp),
              icon: const Icon(Icons.chat),
              label: Text(l10n.shareOnWhatsApp),
            ),
            SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _share(ShareChannel.shareSheet),
              icon: const Icon(Icons.ios_share),
              label: Text(l10n.shareMoreApps),
            ),
          ],
        ),
      ),
    );
  }
}
