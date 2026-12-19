/// The Share InvTrack bottom sheet. See design/system/screens/share-and-rate.md.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/features/settings/presentation/providers/app_share_provider.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/app_share_card.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

class ShareInvTrackSheet extends ConsumerStatefulWidget {
  const ShareInvTrackSheet({super.key, required this.onShared});

  /// Called once something opened, so the screen that owns the route closes it.
  final VoidCallback onShared;

  @override
  ConsumerState<ShareInvTrackSheet> createState() => _ShareInvTrackSheetState();
}

class _ShareInvTrackSheetState extends ConsumerState<ShareInvTrackSheet> {
  // Opt-in, per share: always off when the sheet opens.
  bool _includeXirr = false;
  bool _busy = false;
  bool _failed = false;
  final _cardKey = GlobalKey();

  /// The card as a picture, or null when it cannot be drawn (text is sent).
  Future<Uint8List?> _renderCard() async {
    final render = ref.read(shareCardRendererProvider);
    final boundary = _cardKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return null;
    return render(boundary);
  }

  Future<void> _share(ShareChannel channel) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final png = await _renderCard();
    if (!mounted) return;
    final opened = await shareInvTrack(
      context,
      ref,
      channel: channel,
      includeXirr: _includeXirr,
      png: png,
    );
    if (!mounted) return;
    if (opened) {
      widget.onShared();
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
            // What you see is the picture that is sent.
            Center(
              child: FittedBox(
                child: RepaintBoundary(
                  key: _cardKey,
                  child: AppShareCard(xirr: include ? xirr : null),
                ),
              ),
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
