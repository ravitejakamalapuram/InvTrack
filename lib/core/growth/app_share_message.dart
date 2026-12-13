/// The text people send when they share InvTrack.
library;

import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/features/investment/presentation/utils/return_display.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

class AppShareMessage {
  const AppShareMessage._();

  /// True when [display] is a real annualised XIRR that may be shared. An
  /// awaiting, undefined or short-holding figure is never offered.
  static bool canShareXirr(ReturnDisplay? display) =>
      display != null &&
      display.kind == ReturnDisplayKind.annualised &&
      display.xirr != null &&
      display.xirr!.isFinite;

  /// Intro, then (when [xirr] is shareable) one percentage line, then the
  /// tagged link. Percentages only: it never takes an amount, a name or an
  /// investment title, so none can leak.
  static String build(
    AppLocalizations l10n, {
    required ShareChannel channel,
    ReturnDisplay? xirr,
  }) {
    final lines = <String>[l10n.shareMessageIntro];
    if (canShareXirr(xirr)) {
      lines.add(
        l10n.shareMessageXirrLine(
          xirr!.metricLabel(l10n),
          xirr.primaryText(l10n, showSign: true),
        ),
      );
    }
    lines.add(AppShareLinks.playListing(channel).toString());
    return lines.join('\n');
  }
}
