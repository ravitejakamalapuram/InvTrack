import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/crashlytics_service.dart';
import 'package:inv_tracker/core/error/app_exception.dart';
import 'package:mocktail/mocktail.dart';

class MockFirebaseCrashlytics extends Mock implements FirebaseCrashlytics {}

void main() {
  group('CrashlyticsService', () {
    test('should be a valid class', () {
      expect(CrashlyticsService, isNotNull);
    });

    test('crashlyticsServiceProvider should be defined', () {
      expect(crashlyticsServiceProvider, isNotNull);
    });

    group('isTransientError', () {
      late CrashlyticsService service;

      setUp(() {
        service = CrashlyticsService(
          debugModeEnabled: false,
          crashlytics: MockFirebaseCrashlytics(),
        );
      });

      test('identifies network and timeout errors as transient', () {
        expect(service.isTransientError(TimeoutException('timeout')), isTrue);
        expect(
          service.isTransientError(const SocketException('connection reset')),
          isTrue,
        );
        expect(
          service.isTransientError(const HttpException('bad response')),
          isTrue,
        );
      });

      test('identifies non-reportable AppException as transient', () {
        final nonReportable = AuthException.signInCancelled();
        expect(nonReportable.shouldReport, isFalse);
        expect(service.isTransientError(nonReportable), isTrue);
      });

      test(
        'identifies unwrapped transient cause in AppException as transient',
        () {
          final wrappedTimeout = NetworkException.timeout(
            cause: TimeoutException('timed out'),
          );
          expect(service.isTransientError(wrappedTimeout), isTrue);
        },
      );

      test('identifies fatal programming/state errors as non-transient', () {
        expect(
          service.isTransientError(FormatException('invalid syntax')),
          isFalse,
        );
        expect(
          service.isTransientError(StateError('unexpected state')),
          isFalse,
        );
        expect(service.isTransientError(RangeError.index(5, [])), isFalse);
      });
    });
    // #1173: a Firestore query listener still open when the user signs out or
    // deletes the account gets `permission-denied` from the server. That is
    // the listener racing sign-out, not a crash.
    group('permission-denied from Firestore', () {
      FirebaseException denied() => FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'The caller does not have permission',
      );

      test('is skipped when no user is signed in', () {
        final service = CrashlyticsService(
          debugModeEnabled: false,
          crashlytics: MockFirebaseCrashlytics(),
          isSignedIn: () => false,
        );
        expect(service.isTransientError(denied()), isTrue);
      });

      test('is still reported while a user is signed in (a rules bug)', () {
        final service = CrashlyticsService(
          debugModeEnabled: false,
          crashlytics: MockFirebaseCrashlytics(),
          isSignedIn: () => true,
        );
        expect(service.isTransientError(denied()), isFalse);
      });

      test('from another plugin is still reported when signed out', () {
        final service = CrashlyticsService(
          debugModeEnabled: false,
          crashlytics: MockFirebaseCrashlytics(),
          isSignedIn: () => false,
        );
        expect(
          service.isTransientError(
            FirebaseException(
              plugin: 'firebase_functions',
              code: 'permission-denied',
            ),
          ),
          isFalse,
        );
      });

      test('is reported when the sign-in state cannot be read', () {
        final service = CrashlyticsService(
          debugModeEnabled: false,
          crashlytics: MockFirebaseCrashlytics(),
          isSignedIn: () => throw StateError('Firebase not initialised'),
        );
        expect(service.isTransientError(denied()), isFalse);
      });
    });
  });
}
