import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/settings/data/services/handover_sheet_prefs.dart';

/// Whole months since the last family handover sheet when it is out of date,
/// else null. Invalidate it after a sheet is made. It looks again every hour,
/// so a screen kept open across the 6-month mark still shows the reminder.
final handoverSheetStaleMonthsProvider = Provider.autoDispose<int?>((ref) {
  final timer = Timer(const Duration(hours: 1), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return HandoverSheetPrefs.staleMonths(
    ref.watch(sharedPreferencesProvider),
    DateTime.now(),
  );
});

/// The investments the handover screen lists for details. Invalidate it after
/// details are saved.
final handoverInvestmentsProvider =
    FutureProvider.autoDispose<List<InvestmentEntity>>(
      (ref) => ref.watch(investmentRepositoryProvider).getAllInvestments(),
    );
