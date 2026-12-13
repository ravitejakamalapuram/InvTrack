// A29 part 4 (#780): Settings > Notifications has a switch for every type,
// including the ones that used to be on with no way to turn them off.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/features/settings/presentation/screens/notifications_settings_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../mocks/mock_notification_service.dart';

void main() {
  const titles = [
    'Monthly Summary',
    'Income Reminders',
    'Maturity Reminders',
    'Investment Milestones',
    'Tax Reminders',
    'Seasonal Nudges',
    'Weekly Check-In',
    'Goal Milestones',
    'Goals At Risk',
    'Stale Goals',
  ];

  testWidgets('every notification type has a switch, and one persists', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final service = NotificationService(
      FakeFlutterLocalNotificationsPlugin(),
      await SharedPreferences.getInstance(),
    )..preferencesUid = 'a';
    await tester.binding.setSurfaceSize(const Size(800, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [notificationServiceProvider.overrideWithValue(service)],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NotificationsSettingsScreen(),
        ),
      ),
    );

    for (final title in titles) {
      expect(find.text(title), findsOneWidget, reason: title);
    }

    await tester.tap(find.text('Goals At Risk'));
    await tester.pump();

    expect(service.goalAtRiskEnabled, isFalse);
    service.preferencesUid = 'b';
    expect(service.goalAtRiskEnabled, isTrue);
  });

  testWidgets('seasonal nudges switch shows its subtitle and persists', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final service = NotificationService(
      FakeFlutterLocalNotificationsPlugin(),
      await SharedPreferences.getInstance(),
    )..preferencesUid = 'a';
    await tester.binding.setSurfaceSize(const Size(800, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [notificationServiceProvider.overrideWithValue(service)],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NotificationsSettingsScreen(),
        ),
      ),
    );

    expect(
      find.text(
        'Occasional notes for India (INR): the financial year end and RBI '
        'rate-decision days. At most one a month.',
      ),
      findsOneWidget,
    );
    expect(service.seasonalNudgesEnabled, isTrue);
    await tester.tap(find.text('Seasonal Nudges'));
    await tester.pump();
    expect(service.seasonalNudgesEnabled, isFalse);
  });

  Future<void> pumpScreen(WidgetTester tester, {required bool allowed}) async {
    SharedPreferences.setMockInitialValues({});
    final service = NotificationService(
      FakeFlutterLocalNotificationsPlugin(),
      await SharedPreferences.getInstance(),
    )..preferencesUid = 'a';
    await tester.binding.setSurfaceSize(const Size(800, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationServiceProvider.overrideWithValue(service),
          notificationsAllowedProvider.overrideWith((ref) async => allowed),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NotificationsSettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('warns when system notifications are off', (tester) async {
    await pumpScreen(tester, allowed: false);
    expect(find.text('Notifications are off for InvTrack'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
  });

  testWidgets('no warning when system notifications are on', (tester) async {
    await pumpScreen(tester, allowed: true);
    expect(find.text('Notifications are off for InvTrack'), findsNothing);
  });

  testWidgets('offers the past summaries list', (tester) async {
    await pumpScreen(tester, allowed: true);
    expect(find.text('Past summaries'), findsOneWidget);
  });
}
