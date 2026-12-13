/// Crashlytics service for error and crash reporting.
///
/// This abstraction layer wraps Firebase Crashlytics and provides
/// a clean interface for the rest of the app.
///
/// **BUG FIX (2026-04-22)**: Comprehensive crash reporting
/// - Added PlatformDispatcher.instance.onError for async errors
/// - Enhanced error logging with metadata
/// - Improved debug mode handling
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
// ignore: unnecessary_import, FirebaseException belongs to firebase_core.
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/analytics/crash_report_sanitizer.dart';
import 'package:inv_tracker/core/error/app_exception.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';

/// Provider for Crashlytics debug mode state (reactive toggle)
///
/// This provider manages whether Crashlytics is enabled in debug builds.
/// In release builds, Crashlytics is always enabled regardless of this setting.
final crashlyticsDebugModeProvider =
    NotifierProvider<CrashlyticsDebugModeNotifier, bool>(
      CrashlyticsDebugModeNotifier.new,
    );

/// Notifier for managing Crashlytics debug mode state.
///
/// When enabled in debug mode, Crashlytics will collect and report crashes.
/// When disabled in debug mode, errors are only logged locally.
class CrashlyticsDebugModeNotifier extends Notifier<bool> {
  /// SharedPreferences key for storing Crashlytics debug mode state.
  /// Public to allow consistent access from main.dart initialization.
  static const String prefKey = 'crashlytics_debug_mode_enabled';

  @override
  bool build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return prefs.getBool(prefKey) ?? false;
  }

  /// Set Crashlytics debug mode to a specific value.
  ///
  /// This also updates the Firebase Crashlytics collection state immediately.
  /// Updates are atomic - only persists to SharedPreferences if Firebase call succeeds.
  Future<void> setEnabled(bool enabled) async {
    if (state == enabled) return; // No change needed
    final prefs = ref.read(sharedPreferencesProvider);

    // Update Crashlytics collection state FIRST (atomic - only persist if this succeeds)
    final shouldEnable =
        CrashlyticsService.userAllowsReports && (!kDebugMode || enabled);
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
      shouldEnable,
    );

    // Only update state and prefs if Firebase call succeeded
    await prefs.setBool(prefKey, enabled);
    CrashlyticsService.enableInDebugMode =
        enabled; // Keep static mirror in sync
    state = enabled;
  }
}

/// Provider for the crashlytics service
final crashlyticsServiceProvider = Provider<CrashlyticsService>((ref) {
  final debugModeEnabled = ref.watch(crashlyticsDebugModeProvider);
  return CrashlyticsService(debugModeEnabled: debugModeEnabled);
});

/// Crashlytics service that wraps Firebase Crashlytics
class CrashlyticsService {
  final FirebaseCrashlytics? _injectedCrashlytics;
  FirebaseCrashlytics get _crashlytics =>
      _injectedCrashlytics ?? FirebaseCrashlytics.instance;
  final bool debugModeEnabled;

  /// Whether a user is signed in right now. Injected in tests.
  final bool Function() _isSignedIn;

  CrashlyticsService({
    required this.debugModeEnabled,
    FirebaseCrashlytics? crashlytics,
    bool Function()? isSignedIn,
  }) : _injectedCrashlytics = crashlytics,
       _isSignedIn = isSignedIn ?? _firebaseUserSignedIn;

  static bool _firebaseUserSignedIn() =>
      FirebaseAuth.instance.currentUser != null;

  // Track whether handlers have been installed to make installation idempotent
  static bool _handlersInstalled = false;

  /// Static flag for debug mode state synchronization.
  ///
  /// This field is kept in sync with [crashlyticsDebugModeProvider] and is used
  /// by static/non-provider contexts (ErrorHandler, LoggerService) that cannot
  /// access Riverpod providers.
  ///
  /// **Architecture Note**: This is intentionally static to support error handling
  /// in contexts without provider access. The provider ([crashlyticsDebugModeProvider])
  /// is the source of truth and updates this static field via [setEnabled].
  ///
  /// **Do NOT modify this directly** - use [crashlyticsDebugModeProvider] instead.
  static bool enableInDebugMode = false;

  /// The user's "Send crash reports" switch (default on). Mirrors the saved
  /// choice for static contexts; set at app start and by the switch itself.
  static bool userAllowsReports = true;

  /// Single source of truth for debug mode checks
  bool get _debugMode => enableInDebugMode;

  // Store previous handlers so we can chain them
  static FlutterExceptionHandler? _previousFlutterOnError;
  static ErrorCallback? _previousPlatformOnError;

  /// Initialize Crashlytics with comprehensive error handlers
  ///
  /// BUG FIX: Added PlatformDispatcher.instance.onError to catch ALL async errors
  /// that escape runZonedGuarded and FlutterError.onError.
  ///
  /// Handler installation is idempotent - handlers are installed only once
  /// and existing handlers are chained to prevent clobbering other code.
  Future<void> initialize() async {
    // Set static flag from instance field (single source of truth)
    enableInDebugMode = debugModeEnabled;

    // Update Crashlytics collection state
    final shouldEnable = userAllowsReports && (!kDebugMode || debugModeEnabled);
    await _crashlytics.setCrashlyticsCollectionEnabled(shouldEnable);

    // Normally already installed by runGuarded in main; never twice.
    installGlobalHandlers(this);

    LoggerService.info(
      'Crashlytics initialized',
      metadata: {
        'enabled': shouldEnable,
        'debugMode': kDebugMode,
        'debugOverride': debugModeEnabled,
        'handlers': 'FlutterError.onError + PlatformDispatcher.onError',
        'handlersInstalled': _handlersInstalled,
      },
    );
  }

  /// Sends framework and platform errors to [service]'s handlers.
  ///
  /// Installs once per process: a second call does nothing, so one error is
  /// never reported twice. Existing handlers are kept and called after ours.
  static void installGlobalHandlers(CrashlyticsService service) {
    if (_handlersInstalled) return;
    _handlersInstalled = true;

    // 1. Capture and chain Flutter framework error handler
    _previousFlutterOnError = FlutterError.onError;

    FlutterError.onError = (errorDetails) {
      service.handleFlutterError(errorDetails);

      // Chain to previous handler if it exists
      _previousFlutterOnError?.call(errorDetails);
    };

    // 2. Capture and chain platform dispatcher error handler
    _previousPlatformOnError = PlatformDispatcher.instance.onError;

    PlatformDispatcher.instance.onError = (error, stack) {
      service.handlePlatformError(error, stack);

      // Chain to previous handler if it exists, otherwise return true (handled)
      return _previousPlatformOnError?.call(error, stack) ?? true;
    };
  }

  /// Puts back the handlers that were there before [installGlobalHandlers].
  @visibleForTesting
  static void resetGlobalHandlersForTesting() {
    if (!_handlersInstalled) return;
    FlutterError.onError = _previousFlutterOnError;
    PlatformDispatcher.instance.onError = _previousPlatformOnError;
    _previousFlutterOnError = null;
    _previousPlatformOnError = null;
    _handlersInstalled = false;
  }

  /// What a report carries in place of [error]: its type and code, never its
  /// message. A log line's own text is developer-written, so it is kept.
  static Object _redact(Object? error) =>
      error is LoggedMessage ? error : RedactedError(error);

  /// Body of the global [FlutterError.onError] handler.
  ///
  /// Records a framework error exactly once, as non-fatal: the framework
  /// recovers by drawing an error widget, so the session goes on and must not
  /// count against the crash-free rate. Transient errors (network, timeouts)
  /// are not recorded.
  @visibleForTesting
  void handleFlutterError(FlutterErrorDetails errorDetails) {
    // Read via private getter so the handler respects runtime toggle changes
    if (kDebugMode && !_debugMode) {
      // In debug mode (without override), print to console
      FlutterError.presentError(errorDetails);
      return;
    }

    const source = 'FlutterError';
    if (_isTransientError(errorDetails.exception, errorDetails.stack)) {
      _logSkippedTransient(errorDetails.exception, source);
      return;
    }

    _recordSafely(
      () => _crashlytics.recordFlutterError(
        redactFlutterErrorDetails(errorDetails),
        fatal: false,
      ),
    );
    LoggerService.debug(
      'Framework error reported to Crashlytics',
      metadata: {'source': source, 'library': errorDetails.library},
    );
  }

  /// Body of the global [PlatformDispatcher.onError] handler.
  @visibleForTesting
  void handlePlatformError(Object error, StackTrace stack) =>
      _recordUncaughtError(error, stack, source: 'PlatformDispatcher');

  /// Handler for errors that escape the root `runZonedGuarded` zone in main.
  void handleZoneError(Object error, StackTrace stack) =>
      _recordUncaughtError(error, stack, source: 'Zone');

  /// Records an uncaught error exactly once: fatal when it is a real crash,
  /// not at all when it is transient (network, timeouts, Firestore
  /// unavailable).
  void _recordUncaughtError(
    Object error,
    StackTrace stack, {
    required String source,
  }) {
    // Read via private getter so the handler respects runtime toggle changes
    if (kDebugMode && !_debugMode) {
      // In debug mode (without override), log to console only
      LoggerService.error(
        'Uncaught error',
        error: error,
        stackTrace: stack,
        metadata: {'source': source},
      );
      return;
    }

    if (_isTransientError(error, stack)) {
      _logSkippedTransient(error, source);
      return;
    }

    _recordSafely(
      () => _crashlytics.recordError(
        _redact(error),
        stack,
        reason: 'Uncaught error from $source',
        fatal: true,
      ),
    );
    LoggerService.debug(
      'Uncaught error reported to Crashlytics',
      metadata: {'source': source},
    );
  }

  void _logSkippedTransient(Object error, String source) {
    LoggerService.info(
      'Transient error caught by $source (skipped Crashlytics)',
      metadata: {'source': source, 'errorType': error.runtimeType.toString()},
    );
  }

  /// Runs a Crashlytics call from a global error handler. A failure, for
  /// example before Firebase is initialised, must neither throw from the
  /// handler nor come back as a new uncaught error.
  static void _recordSafely(Future<void> Function() record) {
    try {
      unawaited(record().catchError((Object _) {}));
    } catch (_) {
      // Losing one report is better than an error loop in the handler.
    }
  }

  /// Determine if an error is transient/recoverable (non-fatal)
  ///
  /// BUG FIX: Use type-based checks instead of fragile string matching
  /// Returns true for network errors, timeouts, stream cancellations, etc.
  /// Returns false for logic errors, state errors, etc. (fatal)
  @visibleForTesting
  bool isTransientError(dynamic error, [StackTrace? stack]) =>
      _isTransientError(error, stack);

  bool _signedInOrUnknown() {
    try {
      return _isSignedIn();
    } catch (_) {
      return true;
    }
  }

  bool _isTransientError(dynamic error, StackTrace? stack) {
    // Check if error is an AppException (or subclass)
    if (error is AppException) {
      // If AppException says don't report, treat as transient
      if (!error.shouldReport) return true;

      // Unwrap and check the cause
      final cause = error.cause;
      final causeStack = error.stackTrace ?? stack;

      // If there's a cause, recursively check it
      if (cause != null) {
        return _isTransientError(cause, causeStack);
      }

      // No cause - fall through to check the AppException itself
      // (in case it's a NetworkException.timeout or similar)
    }

    // Type-based checks (most reliable) - check these first
    if (error is TimeoutException) return true;
    if (error is SocketException) return true;
    if (error is HttpException) return true;

    // Firebase-specific errors (check code property)
    if (error is FirebaseException) {
      final code = error.code.toLowerCase();
      if (code == 'unavailable' ||
          code == 'deadline-exceeded' ||
          code == 'cancelled' ||
          code == 'aborted') {
        return true;
      }
      // A query listener still open after sign-out or account deletion gets
      // permission-denied from the server (#1173). Signed in, it is a real
      // rules bug and is still reported; if the auth state can't be read,
      // report it too.
      if (code == 'permission-denied' &&
          error.plugin == 'cloud_firestore' &&
          !_signedInOrUnknown()) {
        return true;
      }
    }

    // Stream/Future cancellation errors (check runtime type)
    final typeName = error.runtimeType.toString();
    if (typeName.contains('StateError')) {
      final errorString = error.toString().toLowerCase();
      if (errorString.contains('stream') && errorString.contains('closed')) {
        return true;
      }
    }

    // Fallback: narrow string-based heuristics (only for specific known patterns)
    // Avoid generic terms like "connection" or "bad state"
    final errorString = error.toString().toLowerCase();
    if (errorString.contains('connection refused') ||
        errorString.contains('network unreachable') ||
        errorString.contains('host unreachable')) {
      return true;
    }

    // Default: treat as fatal (better to over-report than under-report)
    return false;
  }

  /// Record a non-fatal error
  ///
  /// BUG FIX: Now respects debug override and provides better logging
  Future<void> recordError(
    dynamic exception,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
    Iterable<Object> information = const [],
  }) async {
    // BUG FIX: Read via private getter for single source of truth
    if (kDebugMode && !_debugMode) {
      LoggerService.error(
        'Crashlytics recording error (debug mode - not sent)',
        error: exception,
        stackTrace: stack,
        metadata: {'reason': reason, 'fatal': fatal},
      );
      return;
    }

    // In release mode OR debug mode with override, send to Crashlytics
    await _crashlytics.recordError(
      _redact(exception),
      stack,
      reason: reason,
      fatal: fatal,
      information: information,
    );

    // Only log success in debug mode to avoid noisy logs and potential cycles
    if (kDebugMode) {
      LoggerService.info(
        'Error recorded to Crashlytics',
        metadata: {
          'reason': reason,
          'fatal': fatal,
          'exceptionType': exception.runtimeType.toString(),
        },
      );
    }
  }

  /// Record a Flutter error
  ///
  /// BUG FIX: Now respects debug override
  Future<void> recordFlutterError(FlutterErrorDetails details) async {
    // BUG FIX: Read via private getter for single source of truth
    if (kDebugMode && !_debugMode) {
      FlutterError.presentError(details);
      return;
    }
    await _crashlytics.recordFlutterError(redactFlutterErrorDetails(details));

    // Only log success in debug mode to avoid noisy logs
    if (kDebugMode) {
      LoggerService.info(
        'Flutter error recorded to Crashlytics',
        metadata: {
          'exception': details.exception.runtimeType.toString(),
          'library': details.library,
        },
      );
    }
  }

  /// Set user identifier for crash reports
  Future<void> setUserIdentifier(String identifier) async {
    await _crashlytics.setUserIdentifier(identifier);
  }

  /// Clear user identifier (on sign out)
  Future<void> clearUserIdentifier() async {
    await _crashlytics.setUserIdentifier('');
  }

  /// Set a custom key-value pair for crash reports
  Future<void> setCustomKey(String key, Object value) async {
    await _crashlytics.setCustomKey(key, value);
  }

  /// Log a message to Crashlytics (appears in crash reports)
  Future<void> log(String message) async {
    await _crashlytics.log(message);
    LoggerService.debug('Crashlytics log', metadata: {'message': message});
  }

  /// Force a crash for testing (works in debug mode if debugModeEnabled is true)
  ///
  /// BUG FIX: Now works in debug mode when Crashlytics is enabled via debug settings
  /// This allows testing crash reporting before releasing to production
  void testCrash() {
    // BUG FIX: Read via private getter for single source of truth
    if (kDebugMode && !_debugMode) {
      LoggerService.warn(
        'Test crash requested but Crashlytics is disabled in debug mode. '
        'Enable "Crashlytics in Debug Mode" in Debug Settings to test crashes.',
      );
      return;
    }

    LoggerService.warn('Test crash initiated - app will crash now!');
    _crashlytics.crash();
  }

  /// Record a test non-fatal error for testing Crashlytics
  ///
  /// BUG FIX: Added to allow testing non-fatal error reporting
  Future<void> testNonFatalError() async {
    await recordError(
      Exception('Test non-fatal error from Debug Settings'),
      StackTrace.current,
      reason: 'Testing Crashlytics error reporting',
      fatal: false,
    );
  }

  /// Check if Crashlytics collection is enabled
  bool get isCrashlyticsCollectionEnabled =>
      _crashlytics.isCrashlyticsCollectionEnabled;
}
