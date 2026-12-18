import 'package:shared_preferences/shared_preferences.dart';

/// When the user last made a family handover sheet, kept on this device to
/// remind them to make a newer one. Cleared with the user's other
/// preferences on sign-out and account deletion.
abstract final class HandoverSheetPrefs {
  static const madeAtKey = 'handover_sheet_made_at';

  /// Six months, after which the sheet counts as out of date.
  static const staleAfter = Duration(days: 182);

  static DateTime? madeAt(SharedPreferences prefs) {
    final raw = prefs.getString(madeAtKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  static Future<void> markMade(SharedPreferences prefs, DateTime now) =>
      prefs.setString(madeAtKey, now.toIso8601String());

  /// Whole months since the last sheet when it is out of date, else null.
  static int? staleMonths(SharedPreferences prefs, DateTime now) {
    final made = madeAt(prefs);
    if (made == null || now.difference(made) < staleAfter) return null;
    final months =
        (now.year - made.year) * 12 +
        now.month -
        made.month -
        (now.day < made.day ? 1 : 0);
    // 182 days can be 5 calendar months and a few days; the copy says
    // "over 6 months", so never show fewer.
    return months < 6 ? 6 : months;
  }
}
