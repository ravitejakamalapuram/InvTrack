import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/home_widget/data/home_widget_sink.dart';
import 'package:inv_tracker/features/home_widget/domain/home_widget_snapshot.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';

/// Keeps the Android home-screen widget in step with the portfolio, privacy
/// mode and the signed-in account. Watch it once, near the app root.
///
/// Signing out, or deleting the account (which signs out), pushes the
/// signed-out state, which replaces every stored string. While the portfolio
/// is still loading nothing is sent, so a stale widget is never blanked by a
/// half-loaded one; privacy mode and sign-out never wait for it.
final homeWidgetSyncProvider = Provider<void>((ref) {
  final signedIn = ref.watch(isAuthenticatedProvider);
  final privacy = ref.watch(privacyModeProvider);
  final sink = ref.read(homeWidgetSinkProvider);

  HomeWidgetSnapshot? snapshot;
  if (!signedIn) {
    snapshot = HomeWidgetSnapshot.signedOut;
  } else if (privacy) {
    snapshot = HomeWidgetSnapshot.hidden;
  } else {
    final investments = ref.watch(allInvestmentsProvider);
    final flows = ref.watch(allCashFlowsStreamProvider);
    final snapshots = ref.watch(allValuationSnapshotsProvider);
    // The date moves to the new day soon after midnight, and this rebuilds.
    final today = ref.watch(valuationDateProvider);
    if (investments.hasError || flows.hasError || snapshots.hasError) {
      // Do not leave old figures on the home screen unmarked.
      snapshot = HomeWidgetSnapshot.unavailable;
    } else if (investments.asData != null &&
        flows.asData != null &&
        snapshots.asData != null) {
      snapshot = HomeWidgetSnapshot.build(
        signedIn: true,
        privacyMode: false,
        investments: investments.requireValue,
        cashFlows: flows.requireValue,
        snapshots: snapshots.requireValue,
        baseCurrency: ref.watch(currencyCodeProvider),
        locale: ref.watch(currencyLocaleProvider),
        today: today,
      );
    }
    // Otherwise still loading: keep what the widget shows.
  }
  if (snapshot != null) sink.update(snapshot.toMap());
});
