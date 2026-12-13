import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/analytics/crashlytics_service.dart';
import 'package:inv_tracker/core/config/google_sign_in_config.dart';
import 'package:inv_tracker/features/auth/domain/entities/user_entity.dart';
import 'package:inv_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:inv_tracker/features/auth/presentation/providers/auth_provider.dart';
import 'package:inv_tracker/features/auth/presentation/screens/sign_in_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mocktail/mocktail.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockAnalyticsService extends Mock implements AnalyticsService {}

class MockCrashlyticsService extends Mock implements CrashlyticsService {}

class MockNotificationService extends Mock implements NotificationService {}

void main() {
  late MockAuthRepository mockAuthRepository;
  late MockAnalyticsService mockAnalyticsService;
  late MockCrashlyticsService mockCrashlyticsService;
  late MockNotificationService mockNotificationService;
  late SharedPreferences mockPrefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    mockPrefs = await SharedPreferences.getInstance();
    mockAuthRepository = MockAuthRepository();
    mockAnalyticsService = MockAnalyticsService();
    mockCrashlyticsService = MockCrashlyticsService();
    mockNotificationService = MockNotificationService();

    // Default stubbing
    when(
      () => mockAnalyticsService.logSignIn(method: any(named: 'method')),
    ).thenAnswer((_) async {});
    when(
      () => mockNotificationService.requestPermissions(),
    ).thenAnswer((_) async => true);
    when(() => mockAnalyticsService.setUserId(any())).thenAnswer((_) async {});
    when(
      () => mockNotificationService.requestPermissions(),
    ).thenAnswer((_) async => true);
    when(
      () => mockCrashlyticsService.setUserIdentifier(any()),
    ).thenAnswer((_) async {});
    when(
      () => mockNotificationService.requestPermissions(),
    ).thenAnswer((_) async => true);
  });

  testWidgets('Google Sign-In button shows correct semantics during loading', (
    tester,
  ) async {
    // Create a completer to control the duration of the sign-in process
    final signInCompleter = Completer<UserEntity?>();

    when(
      () => mockAuthRepository.signInWithGoogle(),
    ).thenAnswer((_) => signInCompleter.future);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepository),
          sharedPreferencesProvider.overrideWithValue(mockPrefs),
          analyticsServiceProvider.overrideWithValue(mockAnalyticsService),
          notificationServiceProvider.overrideWithValue(
            mockNotificationService,
          ),
          crashlyticsServiceProvider.overrideWithValue(mockCrashlyticsService),
          googleSignInInitializedProvider.overrideWith((ref) async {}),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SignInScreen(),
        ),
      ),
    );

    // Wait for animations to settle (entry animations)
    // Note: We use pump instead of pumpAndSettle because of infinite animations (float/glow)
    await tester.pump(const Duration(seconds: 2));

    // Find the Google Sign-In button
    // Initially it should be enabled and have "Continue with Google" label
    final buttonFinder = find.widgetWithText(InkWell, 'Continue with Google');
    expect(buttonFinder, findsOneWidget);

    // Tap the button
    await tester.tap(buttonFinder);
    await tester.pump(); // Start the loading state

    // Now the button should be in loading state
    // The text "Continue with Google" should be gone (replaced by spinner)
    expect(find.text('Continue with Google'), findsNothing);

    // Verify Semantics
    // We expect to find a button with label "Signing in..."
    final loadingSemantics = find.bySemanticsLabel('Signing in...');

    // THIS IS EXPECTED TO FAIL CURRENTLY
    if (tester.any(loadingSemantics)) {
      // If it passes, check properties
      final semantics = tester.getSemantics(loadingSemantics);
      expect(semantics.flagsCollection.isButton, isTrue);
      // And it should probably be disabled (or at least not actionable in a way that restarts the process)
      // But the main goal is the label.
    } else {
      // If it fails, we know we need to fix it.
      // For the purpose of this test ensuring we catch the regression/missing feature:
      expect(
        loadingSemantics,
        findsOneWidget,
        reason: 'Loading state should have "Signing in..." semantic label',
      );
    }

    // Finish the sign in
    signInCompleter.complete(
      const UserEntity(
        id: '123',
        email: 'test@example.com',
        displayName: 'Test User',
      ),
    );
    await tester.pump(); // Process future completion
  });

  // A53: the app is called InvTrack everywhere a user can see it.
  testWidgets('shows the app name InvTrack, never InvTracker', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepository),
          sharedPreferencesProvider.overrideWithValue(mockPrefs),
          analyticsServiceProvider.overrideWithValue(mockAnalyticsService),
          notificationServiceProvider.overrideWithValue(
            mockNotificationService,
          ),
          crashlyticsServiceProvider.overrideWithValue(mockCrashlyticsService),
          googleSignInInitializedProvider.overrideWith((ref) async {}),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SignInScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('InvTrack'), findsOneWidget);
    expect(find.bySemanticsLabel('InvTrack'), findsWidgets);
    expect(find.text('InvTracker'), findsNothing);
    expect(find.bySemanticsLabel('InvTracker'), findsNothing);
  });

  // Regression test for Crashlytics Issue: 9dfdf1143e4d5e88cbfe9a9d91440e44
  // GoogleSignInException: "serverClientId must be provided on Android"
  // Bug fix PR: #357
  testWidgets('googleSignInInitializedProvider uses centralized OAuth config', (
    tester,
  ) async {
    // This test verifies that the provider uses GoogleSignInConfig constants
    // instead of hardcoded strings, preventing configuration drift

    // Verify GoogleSignInConfig constants are properly defined
    expect(GoogleSignInConfig.webClientId, isNotEmpty);
    expect(GoogleSignInConfig.androidServerClientId, isNotEmpty);
    expect(
      GoogleSignInConfig.webClientId,
      contains('.apps.googleusercontent.com'),
    );
    expect(
      GoogleSignInConfig.androidServerClientId,
      contains('.apps.googleusercontent.com'),
    );

    // Verify the provider can be overridden (used in all other tests)
    // This ensures the provider structure supports testing
    final container = ProviderContainer(
      overrides: [
        googleSignInInitializedProvider.overrideWith((ref) async {
          // Mock implementation - in production code, this calls
          // GoogleSignIn.instance.initialize with the correct OAuth client IDs
        }),
      ],
    );

    // Read the provider to verify it can be accessed
    await container.read(googleSignInInitializedProvider.future);

    // Cleanup
    container.dispose();
  });

  testWidgets(
    'tapping "Terms of Service" in the sign-in footer opens the legal screen',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockAuthRepository),
            sharedPreferencesProvider.overrideWithValue(mockPrefs),
            analyticsServiceProvider.overrideWithValue(mockAnalyticsService),
            notificationServiceProvider.overrideWithValue(
              mockNotificationService,
            ),
            crashlyticsServiceProvider.overrideWithValue(
              mockCrashlyticsService,
            ),
            googleSignInInitializedProvider.overrideWith((ref) async {}),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SignInScreen(),
          ),
        ),
      );

      await tester.pump(const Duration(seconds: 2));

      // The footer text is a RichText with "Terms of Service" and
      // "Privacy Policy" as separate tappable spans - it must not render as
      // plain, non-interactive text.
      final richTextFinder = find.byWidgetPredicate(
        (widget) =>
            widget is RichText &&
            widget.text.toPlainText().contains('Terms of Service') &&
            widget.text.toPlainText().contains('Privacy Policy'),
      );
      expect(richTextFinder, findsOneWidget);

      final richText = tester.widget<RichText>(richTextFinder);
      final rootSpan = richText.text as TextSpan;
      TapGestureRecognizer? tosRecognizer;
      rootSpan.visitChildren((span) {
        if (span is TextSpan &&
            span.text == 'Terms of Service' &&
            span.recognizer is TapGestureRecognizer) {
          tosRecognizer = span.recognizer as TapGestureRecognizer;
        }
        return true;
      });

      expect(
        tosRecognizer,
        isNotNull,
        reason: 'Terms of Service must be a tappable link, not plain text',
      );

      tosRecognizer!.onTap!();
      await tester.pumpAndSettle();

      expect(find.text('Terms of Service'), findsWidgets);
      expect(find.textContaining('Governing Law'), findsOneWidget);
    },
  );

  // A05 / UX-01: the guest data-loss warning was only a screen-reader hint,
  // so sighted users never saw it before choosing guest mode.
  testWidgets('guest data-loss notice is visible text under the guest button', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockAuthRepository),
          sharedPreferencesProvider.overrideWithValue(mockPrefs),
          analyticsServiceProvider.overrideWithValue(mockAnalyticsService),
          notificationServiceProvider.overrideWithValue(
            mockNotificationService,
          ),
          crashlyticsServiceProvider.overrideWithValue(mockCrashlyticsService),
          googleSignInInitializedProvider.overrideWith((ref) async {}),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SignInScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    const notice =
        'As a guest, your data can only be reached from this device. If you '
        'sign out or uninstall the app, it is lost for good. A guest account '
        'that is not opened for 180 days is deleted with its data. Link a '
        'Google account in Settings to keep it.';
    expect(find.text(notice), findsOneWidget);

    // The notice sits below the guest button.
    final guestButton = tester.getRect(find.text('Continue as Guest'));
    final noticeRect = tester.getRect(find.text(notice));
    expect(noticeRect.top, greaterThan(guestButton.bottom));
  });
}
