import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/settings/data/services/account_data_deletion_service.dart';
import 'package:inv_tracker/features/settings/data/services/handover_sheet_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('stale only after six months, in whole months', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime(2026, 12, 13);
    expect(HandoverSheetPrefs.staleMonths(prefs, now), isNull);

    await HandoverSheetPrefs.markMade(prefs, DateTime(2026, 7, 1));
    expect(HandoverSheetPrefs.staleMonths(prefs, now), isNull);

    await HandoverSheetPrefs.markMade(prefs, DateTime(2026, 6, 1));
    expect(HandoverSheetPrefs.staleMonths(prefs, now), 6);

    // 182 days but only 5 calendar months: never says fewer than 6.
    await HandoverSheetPrefs.markMade(prefs, DateTime(2026, 6, 14));
    expect(HandoverSheetPrefs.staleMonths(prefs, now), 6);

    await HandoverSheetPrefs.markMade(prefs, DateTime(2025, 12, 20));
    expect(HandoverSheetPrefs.staleMonths(prefs, now), 11);
  });

  test('account deletion clears the made-at preference', () {
    expect(
      AccountDataDeletionService.userPreferenceKeys,
      contains(HandoverSheetPrefs.madeAtKey),
    );
  });
}
