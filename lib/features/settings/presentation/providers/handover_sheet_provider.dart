import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/features/settings/data/services/handover_sheet_prefs.dart';

/// Whole months since the last family handover sheet when it is out of date,
/// else null. Invalidate it after a sheet is made.
final handoverSheetStaleMonthsProvider = Provider.autoDispose<int?>(
  (ref) => HandoverSheetPrefs.staleMonths(
    ref.watch(sharedPreferencesProvider),
    DateTime.now(),
  ),
);
