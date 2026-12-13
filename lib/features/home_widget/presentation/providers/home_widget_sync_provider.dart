import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/home_widget/data/home_widget_sink.dart';
import 'package:inv_tracker/features/home_widget/domain/home_widget_snapshot.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';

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
    final investments = ref.watch(allInvestmentsProvider).asData?.value;
    final flows = ref.watch(allCashFlowsStreamProvider).asData?.value;
    final snapshots = ref.watch(allValuationSnapshotsProvider).asData?.value;
    if (investments != null && flows != null && snapshots != null) {
      snapshot = HomeWidgetSnapshot.build(
        signedIn: true,
        privacyMode: false,
        investments: investments,
        cashFlows: flows,
        snapshots: snapshots,
        baseCurrency: ref.watch(currencyCodeProvider),
        today: DateTime.now(),
      );
    }
  }
  if (snapshot != null) sink.update(snapshot.toMap());
});
