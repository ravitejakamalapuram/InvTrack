/// Settings section with the two privacy switches.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/ads/privacy_options.dart';
import 'package:inv_tracker/core/error/error_handler.dart';
import 'package:inv_tracker/core/privacy/privacy_choices.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/settings_section.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/settings_tile.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

class PrivacySettingsSection extends ConsumerWidget {
  const PrivacySettingsSection({super.key});

  // One request at a time: a second tap while Google is loading is ignored.
  static bool _opening = false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return SettingsSection(
      title: l10n.privacySectionTitle,
      children: [
        SettingsToggleTile(
          icon: Icons.insights,
          title: l10n.shareUsageData,
          subtitle: l10n.shareUsageDataSubtitle,
          value: ref.watch(analyticsSharingProvider),
          onChanged: (value) => _change(
            context,
            () => ref.read(analyticsSharingProvider.notifier).setEnabled(value),
          ),
        ),
        SettingsToggleTile(
          icon: Icons.bug_report_outlined,
          title: l10n.sendCrashReports,
          subtitle: l10n.sendCrashReportsSubtitle,
          value: ref.watch(crashReportsProvider),
          onChanged: (value) => _change(
            context,
            () => ref.read(crashReportsProvider.notifier).setEnabled(value),
          ),
        ),
        SettingsNavTile(
          icon: Icons.ads_click,
          title: l10n.adPrivacyChoices,
          subtitle: l10n.adPrivacyChoicesSubtitle,
          onTap: () => _openAdChoices(context, ref),
        ),
      ],
    );
  }

  Future<void> _openAdChoices(BuildContext context, WidgetRef ref) async {
    if (_opening) return;
    _opening = true;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final PrivacyOptionsResult result;
    try {
      result = await ref.read(privacyOptionsLauncherProvider).open();
    } finally {
      _opening = false;
    }
    final message = switch (result) {
      PrivacyOptionsResult.shown => null,
      PrivacyOptionsResult.notNeeded => l10n.adPrivacyChoicesNotNeeded,
      PrivacyOptionsResult.unavailable => l10n.adPrivacyChoicesUnavailable,
    };
    if (message != null) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// A failed change leaves the switch where it was and tells the user.
  Future<void> _change(
    BuildContext context,
    Future<void> Function() change,
  ) async {
    try {
      await change();
    } catch (e, st) {
      if (context.mounted) ErrorHandler.handle(e, st, context: context);
    }
  }
}
