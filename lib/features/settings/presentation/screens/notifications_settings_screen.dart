/// Notification settings screen with all notification options.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/core/notifications/notification_settings_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:inv_tracker/core/services/permission_service.dart';
import 'package:inv_tracker/core/theme/app_colors.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/widgets/glass_card.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/settings_section.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/settings_tile.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Screen for managing all notification preferences.
class NotificationsSettingsScreen extends ConsumerStatefulWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  ConsumerState<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends ConsumerState<NotificationsSettingsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The user may have changed the system setting while away, in either
  /// direction, so re-check whatever the current answer was.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(notificationsAllowedProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(notificationSettingsProvider);
    final l10n = AppLocalizations.of(context);
    // Until the first answer arrives, assume allowed so the screen does not
    // flash a warning.
    final allowed = ref.watch(notificationsAllowedProvider).value ?? true;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.notificationsSectionTitle, style: AppTypography.h3),
      ),
      body: ListView(
        children: [
          SizedBox(height: AppSpacing.sm),
          if (!allowed) const _NotificationsOffBanner(),

          SettingsSection(
            children: [
              SettingsNavTile(
                icon: Icons.history,
                title: l10n.pastSummariesTileTitle,
                subtitle: l10n.pastSummariesTileSubtitle,
                onTap: () => context.push('/recaps'),
              ),
            ],
          ),

          Opacity(
            opacity: allowed ? 1 : 0.5,
            child: Column(
              children: [
                SettingsSection(
                  title: l10n.summaries,
                  footer: l10n.periodicUpdatesAboutPortfolio,
                  children: [
                    SettingsToggleTile(
                      icon: Icons.summarize,
                      title: l10n.monthlySummary,
                      subtitle: l10n.endOfMonthIncomeRecap,
                      value: settings.monthlySummaryEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.monthlySummary,
                            value,
                          ),
                    ),
                    SettingsToggleTile(
                      icon: Icons.fact_check,
                      title: l10n.notificationToggleWeeklyCheckIn,
                      subtitle: l10n.notificationToggleWeeklyCheckInSubtitle,
                      value: settings.weeklyCheckInEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.weeklyCheckIn,
                            value,
                          ),
                    ),
                  ],
                ),
                SettingsSection(
                  title: l10n.reminders,
                  footer: l10n.stayOnTopOfUpcomingEvents,
                  children: [
                    SettingsToggleTile(
                      icon: Icons.notification_important,
                      title: l10n.incomeReminders,
                      subtitle: l10n.whenIncomeIsExpected,
                      value: settings.incomeRemindersEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.incomeReminders,
                            value,
                          ),
                    ),
                    SettingsToggleTile(
                      icon: Icons.event_available,
                      title: l10n.maturityReminders,
                      subtitle: l10n.beforeInvestmentsMature,
                      value: settings.maturityRemindersEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.maturityReminders,
                            value,
                          ),
                    ),
                    SettingsToggleTile(
                      icon: Icons.receipt_long,
                      title: l10n.notificationToggleTaxReminders,
                      subtitle: l10n.notificationToggleTaxRemindersSubtitle,
                      value: settings.taxRemindersEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.taxReminders,
                            value,
                          ),
                    ),
                    SettingsToggleTile(
                      icon: Icons.event_note,
                      title: l10n.notificationToggleSeasonalNudges,
                      subtitle: l10n.notificationToggleSeasonalNudgesSubtitle,
                      value: settings.seasonalNudgesEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.seasonalNudges,
                            value,
                          ),
                    ),
                  ],
                ),
                SettingsSection(
                  title: l10n.goals,
                  children: [
                    SettingsToggleTile(
                      icon: Icons.emoji_events,
                      title: l10n.notificationToggleInvestmentMilestones,
                      subtitle:
                          l10n.notificationToggleInvestmentMilestonesSubtitle,
                      value: settings.milestonesEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.milestones,
                            value,
                          ),
                    ),
                    SettingsToggleTile(
                      icon: Icons.flag,
                      title: l10n.goalMilestones,
                      subtitle: l10n.celebrateAtMilestones,
                      value: settings.goalMilestonesEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.goalMilestones,
                            value,
                          ),
                    ),
                    SettingsToggleTile(
                      icon: Icons.trending_down,
                      title: l10n.notificationToggleGoalAtRisk,
                      subtitle: l10n.notificationToggleGoalAtRiskSubtitle,
                      value: settings.goalAtRiskEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(
                            NotificationSettingType.goalAtRisk,
                            value,
                          ),
                    ),
                    SettingsToggleTile(
                      icon: Icons.hourglass_empty,
                      title: l10n.notificationToggleGoalStale,
                      subtitle: l10n.notificationToggleGoalStaleSubtitle,
                      value: settings.goalStaleEnabled,
                      onChanged: (value) => ref
                          .read(notificationSettingsProvider.notifier)
                          .setSetting(NotificationSettingType.goalStale, value),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Debug options
          if (kDebugMode) ...[
            SettingsSection(
              title: l10n.debug,
              children: [
                SettingsNavTile(
                  icon: Icons.notifications_active,
                  iconColor: Colors.blue,
                  title: l10n.testNotification,
                  subtitle: l10n.sendImmediateTest,
                  showChevron: false,
                  onTap: () async {
                    final service = ref.read(notificationServiceProvider);
                    final success = await service.showTestNotification();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            success
                                ? l10n.testNotificationSent
                                : l10n.permissionDenied,
                          ),
                          backgroundColor: success
                              ? Colors.blue
                              : Colors.orange,
                        ),
                      );
                    }
                  },
                ),
                SettingsNavTile(
                  icon: Icons.schedule,
                  iconColor: Colors.purple,
                  title: l10n.scheduledTest,
                  subtitle: l10n.notifyInFiveSeconds,
                  showChevron: false,
                  onTap: () async {
                    final service = ref.read(notificationServiceProvider);
                    final success = await service.scheduleTestNotification(
                      delaySeconds: 5,
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            success
                                ? l10n.scheduledForFiveSeconds
                                : l10n.permissionDenied,
                          ),
                          backgroundColor: success
                              ? Colors.purple
                              : Colors.orange,
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ],

          SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }
}

/// Whether the system lets InvTrack show notifications. Without it every
/// switch below is moot.
///
/// If the check itself fails (a platform call, not a network one), the
/// answer is unknown: it is logged and treated as allowed, so the switches
/// stay usable and no false "off" warning shows.
final notificationsAllowedProvider = FutureProvider.autoDispose<bool>((
  ref,
) async {
  try {
    return await ref.watch(notificationServiceProvider).arePermissionsGranted();
  } on Object catch (error) {
    LoggerService.warn(
      'Could not read the notification permission',
      error: error,
    );
    return true;
  }
});

/// Shown only while system notifications are off.
class _NotificationsOffBanner extends StatelessWidget {
  const _NotificationsOffBanner();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final warning = isDark ? AppColors.warningDark : AppColors.warningTextLight;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: GlassCard(
        child: Row(
          children: [
            Icon(Icons.notifications_off_outlined, color: warning),
            SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.notificationsOffTitle,
                    style: AppTypography.bodyMedium,
                  ),
                  Text(l10n.notificationsOffBody, style: AppTypography.small),
                ],
              ),
            ),
            TextButton(
              onPressed: () => const PermissionService().openSettings(),
              child: Text(l10n.notificationsOpenSettings),
            ),
          ],
        ),
      ),
    );
  }
}
