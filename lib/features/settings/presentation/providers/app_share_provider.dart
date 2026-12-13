/// Rate and Share InvTrack: the launchers, the shareable XIRR, and the one
/// place each action opens something (Settings rows and the Share sheet).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/growth/app_share_message.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/multi_currency_providers.dart';
import 'package:inv_tracker/features/investment/presentation/utils/return_display.dart';
import 'package:inv_tracker/features/settings/presentation/providers/sample_data_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a URL outside the app; tests replace it. False when nothing handled it.
final appShareLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

/// Opens the system share sheet with a text; tests replace it.
final systemShareProvider = Provider<Future<void> Function(String)>(
  (ref) =>
      (text) => SharePlus.instance.share(ShareParams(text: text)),
);

/// The portfolio XIRR the user may add to a share, or null when none may be
/// shared: privacy mode (the hero card hides it too), sample data, stats not
/// ready, or no annualised figure. Uses the hero card's own rule.
final shareableXirrProvider = Provider<ReturnDisplay?>((ref) {
  if (ref.watch(privacyModeProvider)) return null;
  if (ref.watch(sampleDataModeProvider).isActive) return null;
  final global = ref.watch(multiCurrencyGlobalStatsProvider).value;
  if (global == null || !global.hasData) return null;
  final open = ref.watch(multiCurrencyOpenStatsProvider).value;
  final display = ReturnDisplay.resolve(stats: global, openStats: open);
  return AppShareMessage.canShareXirr(display) ? display : null;
});

/// Shares InvTrack through [channel]. Returns whether something opened.
/// WhatsApp not installed falls back to the system share sheet.
Future<bool> shareInvTrack(
  BuildContext context,
  WidgetRef ref, {
  required ShareChannel channel,
  required bool includeXirr,
}) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  // The figure is read now, never carried over from when the sheet opened.
  final xirr = includeXirr ? ref.read(shareableXirrProvider) : null;
  ref
      .read(analyticsServiceProvider)
      .logShareAppTapped(channel: channel.medium, includeXirr: xirr != null);

  var opened = false;
  try {
    if (channel == ShareChannel.whatsapp) {
      final text = AppShareMessage.build(
        l10n,
        channel: ShareChannel.whatsapp,
        xirr: xirr,
      );
      opened = await ref.read(appShareLauncherProvider)(
        AppShareLinks.whatsAppShare(text),
      );
      if (opened) return true;
    }
    // System share sheet; also the fallback when WhatsApp is missing, with
    // its own channel tag so installs are attributed to what was used.
    final text = AppShareMessage.build(
      l10n,
      channel: ShareChannel.shareSheet,
      xirr: xirr,
    );
    await ref.read(systemShareProvider)(text);
    opened = true;
  } catch (_) {}
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.shareOpenFailed)));
  }
  return opened;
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
  } catch (_) {}
  if (!opened) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.rateOpenFailed)));
  }
  return opened;
}
