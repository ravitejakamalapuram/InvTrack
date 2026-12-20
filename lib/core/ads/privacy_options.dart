/// Lets the user reopen Google's ad consent form (UMP) from Settings.
/// Google requires this entry point wherever the form is shown, such as the
/// EU, UK and Switzerland.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

enum PrivacyOptionsResult {
  /// The form was shown and closed.
  shown,

  /// No ad privacy choices apply in the user's region.
  notNeeded,

  /// Google could not be reached, so nothing was shown.
  unavailable,
}

abstract class PrivacyOptionsLauncher {
  Future<PrivacyOptionsResult> open();
}

class UmpPrivacyOptionsLauncher implements PrivacyOptionsLauncher {
  static const _timeout = Duration(seconds: 20);

  @override
  Future<PrivacyOptionsResult> open() async {
    try {
      final updated = Completer<bool>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          if (!updated.isCompleted) updated.complete(true);
        },
        (_) {
          if (!updated.isCompleted) updated.complete(false);
        },
      );
      if (!await updated.future.timeout(_timeout, onTimeout: () => false)) {
        return PrivacyOptionsResult.unavailable;
      }
      // Show the first-time form if this user has not seen it yet (Google's
      // own sample does this before reading the status).
      final firstForm = Completer<void>();
      await ConsentForm.loadAndShowConsentFormIfRequired((_) {
        if (!firstForm.isCompleted) firstForm.complete();
      });
      await firstForm.future;
      final status = await ConsentInformation.instance
          .getPrivacyOptionsRequirementStatus();
      if (status != PrivacyOptionsRequirementStatus.required) {
        return PrivacyOptionsResult.notNeeded;
      }
      final closed = Completer<FormError?>();
      await ConsentForm.showPrivacyOptionsForm((error) {
        if (!closed.isCompleted) closed.complete(error);
      });
      if (await closed.future != null) return PrivacyOptionsResult.unavailable;
      return PrivacyOptionsResult.shown;
    } catch (_) {
      return PrivacyOptionsResult.unavailable;
    }
  }
}

final privacyOptionsLauncherProvider = Provider<PrivacyOptionsLauncher>(
  (ref) => UmpPrivacyOptionsLauncher(),
);
