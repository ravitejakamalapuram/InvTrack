/// Rate and Share InvTrack: the launchers, the shareable XIRR, and the one
/// place each action opens something (Settings rows and the Share sheet).
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/growth/app_share_message.dart';
import 'package:inv_tracker/core/growth/share_image_sender.dart' as sender;
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/multi_currency_providers.dart';
import 'package:inv_tracker/features/investment/presentation/utils/return_display.dart';
import 'package:inv_tracker/features/settings/presentation/providers/sample_data_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// Wraps a URL launcher so a thrown failure counts as "not opened".
/// Android can throw when no app handles the link; the WhatsApp and Play
/// fallbacks rely on a plain `false`.
Future<bool> Function(Uri) launchSafely(Future<bool> Function(Uri) launch) =>
    (uri) async {
      try {
        return await launch(uri);
      } catch (_) {
        return false;
      }
    };

/// Opens a URL outside the app; tests replace it. False when nothing handled it.
final appShareLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => launchSafely(
    (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
  ),
);

/// Opens the system share sheet with a text and, when given, the picture;
/// tests replace it.
final systemShareProvider =
    Provider<Future<void> Function(String, {Uint8List? png})>(
      (ref) => sender.shareViaSystemSheet,
    );

/// Opens WhatsApp with the picture and a caption. False when WhatsApp is not
/// there; tests replace it.
final whatsAppImageShareProvider =
    Provider<Future<bool> Function(Uint8List, String)>(
      (ref) => sender.shareImageToWhatsApp,
    );

/// Draws the share card to PNG bytes (null when it cannot be drawn, so the
/// text is sent). Tests replace it: real image capture does not finish under
/// the widget-test clock.
final shareCardRendererProvider =
    Provider<Future<Uint8List?> Function(RenderRepaintBoundary)>(
      (ref) => (boundary) async {
        try {
          final image = await boundary.toImage(pixelRatio: 3);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          return bytes?.buffer.asUint8List();
        } catch (_) {
          return null;
        }
      },
    );

/// The portfolio XIRR the user may add to a share, or null when none may be
/// shared: privacy mode (the hero card hides it too), sample data, stats not
/// ready, or no annualised figure. Uses the hero card's own rule.
final shareableXirrProvider = Provider<ReturnDisplay?>((ref) {
  if (ref.watch(privacyModeProvider)) return null;
  if (ref.watch(sampleDataModeProvider).isActive) return null;
  // Both inputs must be ready: without the open subset the awaiting-value
  // check is skipped and a figure could be offered too early.
  final globalAsync = ref.watch(multiCurrencyGlobalStatsProvider);
  final openAsync = ref.watch(multiCurrencyOpenStatsProvider);
  if (!globalAsync.hasValue || !openAsync.hasValue) return null;
  final global = globalAsync.requireValue;
  final open = openAsync.requireValue;
  if (!global.hasData) return null;
  final display = ReturnDisplay.resolve(stats: global, openStats: open);
  return AppShareMessage.canShareXirr(display) ? display : null;
});

/// Shares InvTrack through [channel], with [png] (the card) when given. Returns whether something opened; the
/// caller tells the user when not. WhatsApp not installed falls back to the
/// system share sheet, and the event and the link then both say so.
Future<bool> shareInvTrack(
  BuildContext context,
  WidgetRef ref, {
  required ShareChannel channel,
  required bool includeXirr,
  Uint8List? png,
}) async {
  final l10n = AppLocalizations.of(context);
  // Everything is read from ref before the first await: the sheet may be
  // dismissed while sharing is pending, and a disposed ref throws.
  final analytics = ref.read(analyticsServiceProvider);
  final launch = ref.read(appShareLauncherProvider);
  final systemShare = ref.read(systemShareProvider);
  final whatsAppImage = ref.read(whatsAppImageShareProvider);
  // The figure is read now, never carried over from when the sheet opened.
  final xirr = includeXirr ? ref.read(shareableXirrProvider) : null;

  Future<bool> log(ShareChannel used) => analytics
      .logShareAppTapped(channel: used.medium, includeXirr: xirr != null)
      .then((_) => true);

  try {
    if (channel == ShareChannel.whatsapp) {
      final text = AppShareMessage.build(
        l10n,
        channel: ShareChannel.whatsapp,
        xirr: xirr,
      );
      // The picture goes first; text-only WhatsApp is the fallback.
      if (png != null && await whatsAppImage(png, text)) {
        await log(ShareChannel.whatsapp);
        return true;
      }
      if (await launch(AppShareLinks.whatsAppShare(text))) {
        await log(ShareChannel.whatsapp);
        return true;
      }
    }
    final text = AppShareMessage.build(
      l10n,
      channel: ShareChannel.shareSheet,
      xirr: xirr,
    );
    await systemShare(text, png: png);
    await log(ShareChannel.shareSheet);
    return true;
  } catch (_) {
    return false;
  }
}

/// Opens InvTrack's rating screen on Google Play (the Play app, else the web
/// listing). Tells the user when neither opens.
Future<bool> rateInvTrack(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  ref.read(analyticsServiceProvider).logRateAppTapped();
  final launch = ref.read(appShareLauncherProvider);
  var opened = false;
  try {
    opened = await launch(AppShareLinks.marketListing());
    if (!opened) {
      opened = await launch(
        AppShareLinks.playListing(
          ShareChannel.shareSheet,
        ).replace(queryParameters: {'id': invTrackPlayPackage}),
      );
    }
  } catch (e) {
    LoggerService.debug(
      'Failed to open Play Store listing',
      metadata: {'errorType': e.runtimeType.toString()},
    );
  }
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.rateOpenFailed)));
  }
  return opened;
}

/// Sends a rendered card picture through WhatsApp or the system share sheet.
/// [caption] carries the link tagged for the card, so it is the same either
/// way. [log] gets the channel that really opened (`whatsapp` or
/// `share_sheet`). Returns whether something opened. Without a drawn picture
/// the text alone goes to the share sheet.
Future<bool> shareCardPicture(
  WidgetRef ref, {
  required RenderRepaintBoundary? boundary,
  required bool whatsApp,
  required String caption,
  required Future<void> Function(String channel) log,
}) async {
  final render = ref.read(shareCardRendererProvider);
  final whatsAppImage = ref.read(whatsAppImageShareProvider);
  final systemShare = ref.read(systemShareProvider);
  try {
    final png = boundary == null ? null : await render(boundary);
    if (whatsApp && png != null && await whatsAppImage(png, caption)) {
      await log(ShareChannel.whatsapp.medium);
      return true;
    }
    await systemShare(caption, png: png);
    await log(ShareChannel.shareSheet.medium);
    return true;
  } catch (_) {
    return false;
  }
}
