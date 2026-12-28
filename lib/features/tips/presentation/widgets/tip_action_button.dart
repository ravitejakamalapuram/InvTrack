/// The button under a tip that has an action. Draws nothing for a text-only
/// tip or an action this version does not know.
/// See design/system/components/DailyTipCard.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/features/settings/presentation/screens/handover_sheet_screen.dart';
import 'package:inv_tracker/features/tips/domain/tip.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

class TipActionButton extends ConsumerWidget {
  const TipActionButton(this.tip, {super.key, this.closeFirst = false});

  final Tip tip;

  /// Close the route holding the button (the bell's sheet) before opening.
  final bool closeFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tip.action != Tip.handoverAction) return const SizedBox.shrink();
    return TextButton(
      style: TextButton.styleFrom(padding: EdgeInsets.zero),
      onPressed: () {
        ref.read(analyticsServiceProvider).logDailyTipAction(tipId: tip.id);
        final navigator = Navigator.of(context);
        if (closeFirst) navigator.pop();
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const HandoverSheetScreen()),
        );
      },
      child: Text(AppLocalizations.of(context).dailyTipOpenHandover),
    );
  }
}
