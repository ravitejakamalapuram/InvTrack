import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/features/digest/domain/digest_share.dart';
import 'package:inv_tracker/features/digest/presentation/widgets/digest_share_card.dart';
import 'package:inv_tracker/features/settings/presentation/providers/app_share_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Hands a rendered card to the system share sheet. Replaceable in tests.
typedef DigestShareSender =
    Future<void> Function({required Uint8List png, required String caption});

Future<void> _defaultSend({
  required Uint8List png,
  required String caption,
}) async {
  // Temp directory: the image is only for the share sheet.
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/invtrack_monthly_recap.png');
  try {
    await file.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: caption,
      ),
    );
  } finally {
    // On Android the receiving app may still be reading the file when share()
    // returns, so it is deleted a little later there.
    if (Platform.isAndroid) {
      Timer(const Duration(minutes: 2), () => _deleteQuietly(file));
    } else {
      await _deleteQuietly(file);
    }
  }
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {
    // Best effort: the share already went through.
  }
}

/// Shows the card preview with a Share button.
Future<void> showDigestShareSheet(
  BuildContext context, {
  required DigestShare share,
  DigestShareSender sender = _defaultSend,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => DigestShareSheet(share: share, sender: sender),
);

class DigestShareSheet extends ConsumerStatefulWidget {
  final DigestShare share;
  final DigestShareSender sender;

  const DigestShareSheet({
    super.key,
    required this.share,
    this.sender = _defaultSend,
  });

  @override
  ConsumerState<DigestShareSheet> createState() => _DigestShareSheetState();
}

class _DigestShareSheetState extends ConsumerState<DigestShareSheet> {
  final _boundaryKey = GlobalKey();
  bool _busy = false;

  /// Sends the card straight to WhatsApp (the share sheet when it cannot).
  Future<void> _shareWhatsApp() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final analytics = ref.read(analyticsServiceProvider);
    final boundary = _boundaryKey.currentContext?.findRenderObject();
    final caption = _caption(l10n);
    setState(() => _busy = true);
    final opened = await shareCardPicture(
      ref,
      boundary: boundary is RenderRepaintBoundary ? boundary : null,
      whatsApp: true,
      caption: caption,
      log: (_) => analytics.logMonthlyRecapShared(),
    );
    if (!opened) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.digestShareFailed)));
    }
    if (mounted) setState(() => _busy = false);
  }

  String _caption(AppLocalizations l10n) {
    final locale = Localizations.localeOf(context).toString();
    final monthName = DateFormat.MMMM(locale).format(widget.share.month.start);
    // The tagged Play link, so a friend who sees the card can install.
    return '${l10n.digestShareCaption(monthName, digestShareHeadline(l10n, widget.share, locale))}\n'
        '${AppShareLinks.playListing(ShareChannel.monthlyRecap)}';
  }

  Future<void> _share() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final caption = _caption(l10n);
    final analytics = ref.read(analyticsServiceProvider);
    setState(() => _busy = true);
    try {
      final boundary =
          _boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await widget.sender(png: bytes!.buffer.asUint8List(), caption: caption);
      await analytics.logMonthlyRecapShared();
    } catch (error) {
      // Type only: a file error carries the temp path (money rule 7).
      LoggerService.warn(
        'Sharing the monthly card failed',
        metadata: {'error_type': error.runtimeType.toString()},
      );
      messenger.showSnackBar(SnackBar(content: Text(l10n.digestShareFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.screenEdge),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              child: RepaintBoundary(
                key: _boundaryKey,
                child: DigestShareCard(share: widget.share),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy ? null : _shareWhatsApp,
                icon: const Icon(Icons.chat),
                label: Text(l10n.shareOnWhatsApp),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _share,
                icon: const Icon(Icons.ios_share_rounded),
                label: Text(l10n.share),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
