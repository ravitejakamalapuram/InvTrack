import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/features/settings/data/services/handover_sheet_prefs.dart';
import 'package:inv_tracker/features/settings/presentation/providers/handover_sheet_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the stale reminder is checked again when the app resumes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await HandoverSheetPrefs.markMade(prefs, DateTime.now());
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    final sub = container.listen(handoverSheetStaleMonthsProvider, (_, _) {});
    expect(sub.read(), isNull);

    // Time passes in the background: the last sheet is now 7 months old.
    await HandoverSheetPrefs.markMade(
      prefs,
      DateTime.now().subtract(const Duration(days: 213)),
    );
    expect(sub.read(), isNull, reason: 'cached until something refreshes it');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(sub.read(), isNotNull);

    // Disposing cancels the hourly re-check timer.
    sub.close();
    container.dispose();
  });
}
