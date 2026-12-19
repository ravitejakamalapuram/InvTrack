import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/features/home_widget/presentation/providers/home_widget_sync_provider.dart';
import 'package:inv_tracker/app/user_identity_sync.dart';
import 'package:inv_tracker/app/user_properties_sync.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/notifications/notification_navigator.dart';
import 'package:inv_tracker/core/router/app_router.dart';
import 'package:inv_tracker/core/theme/app_theme.dart';
import 'package:inv_tracker/core/widgets/connectivity_listener.dart';
import 'package:inv_tracker/core/widgets/currency_cache_initializer.dart';
import 'package:inv_tracker/features/auth/presentation/providers/auth_provider.dart';
import 'package:inv_tracker/features/auth/presentation/widgets/pending_guest_backup_notice.dart';
import 'package:inv_tracker/features/user_profile/presentation/widgets/profile_initializer.dart';
import 'package:inv_tracker/features/settings/presentation/providers/settings_provider.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/deletion_request_notice.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/legacy_currency_backfill_initializer.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/usd_tag_repair_prompt.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_notifier.dart';
import 'package:inv_tracker/features/investment/presentation/providers/valuation_providers.dart';
import 'package:inv_tracker/features/investment/presentation/widgets/notification_sync_initializer.dart';
import 'package:inv_tracker/features/security/presentation/widgets/privacy_protection_wrapper.dart';
import 'package:inv_tracker/core/widgets/in_app_update_initializer.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

class InvTrackerApp extends ConsumerWidget {
  const InvTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final settings = ref.watch(settingsProvider);
    // Analytics and Crashlytics user IDs follow the signed-in account.
    ref.watch(userIdentitySyncProvider);
    // Analytics user properties (guest or not, base currency) follow it too.
    ref.watch(userPropertiesSyncProvider);
    // The Android home-screen widget follows the portfolio, privacy mode and
    // the signed-in account.
    ref.watch(homeWidgetSyncProvider);
    // Dated valuations left behind by an investment deleted offline (#964).
    ref.watch(orphanedValuationSweepProvider);
    // Investments deleted over 30 days ago leave Recently Deleted for good.
    ref.watch(recentlyDeletedPurgeProvider);

    return NotificationSyncInitializer(
      child: _NotificationNavigationHandler(
        child: CurrencyCacheInitializer(
          child: LegacyCurrencyBackfillInitializer(
            child: ProfileInitializer(
              child: MaterialApp.router(
                onGenerateTitle: (context) =>
                    AppLocalizations.of(context).appTitle,
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: settings.themeMode,
                routerConfig: router,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) {
                  return InAppUpdateInitializer(
                    child: ConnectivityListener(
                      child: DeletionRequestNotice(
                        child: PrivacyProtectionWrapper(
                          child: PendingGuestBackupNotice(
                            child: UsdTagRepairInitializer(
                              child: child ?? const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Widget that handles navigation from notification taps.
///
/// Listens to the pending navigation stream and navigates to the
/// appropriate screen when a notification is tapped.
class _NotificationNavigationHandler extends ConsumerStatefulWidget {
  final Widget child;

  const _NotificationNavigationHandler({required this.child});

  @override
  ConsumerState<_NotificationNavigationHandler> createState() =>
      _NotificationNavigationHandlerState();
}

class _NotificationNavigationHandlerState
    extends ConsumerState<_NotificationNavigationHandler> {
  StreamSubscription<String>? _subscription;

  @override
  void initState() {
    super.initState();
    // Listen for pending navigation from notifications
    _subscription = pendingNavigationStream.listen(_handleNavigation);
    // The tap that started the app arrived before anyone listened.
    takeBufferedNotificationNavigation().forEach(_handleNavigation);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _handleNavigation(String payload) async {
    // Wait for the router and sign-in: a tap that started the app arrives
    // before either is ready.
    final success = await deliverNotificationTap(
      payload,
      isReady: () =>
          !mounted ||
          (rootNavigatorKey.currentContext != null &&
              !ref.read(authStateProvider).isLoading),
      handle: (p) async {
        if (!mounted) return false;
        return ref.read(notificationNavigatorProvider).handleNotificationTap(p);
      },
    );

    LoggerService.debug(
      'Notification navigation result',
      metadata: {'success': success, 'payload': payload},
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
