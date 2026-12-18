import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/features/auth/presentation/providers/auth_provider.dart';
import 'package:inv_tracker/features/settings/data/providers/data_export_provider.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_store.dart';
import 'package:path_provider/path_provider.dart';

final safetySnapshotStoreProvider = Provider<SafetySnapshotStore>(
  (ref) => SafetySnapshotStore(getApplicationSupportDirectory),
);

/// Null when nobody is signed in.
final safetySnapshotServiceProvider = Provider<SafetySnapshotService?>((ref) {
  final user = ref.watch(authStateProvider).value;
  final export = ref.watch(dataExportServiceProvider);
  if (user == null || export == null) return null;
  return SafetySnapshotService(
    store: ref.watch(safetySnapshotStoreProvider),
    ownerId: user.id,
    export: export.exportAsZipBytes,
  );
});

/// The signed-in account's snapshots, newest first.
final safetySnapshotsProvider =
    FutureProvider.autoDispose<List<SafetySnapshot>>((ref) async {
      // Wait for sign-in to resolve: an empty list means "no copies", not
      // "not known yet" (a failed sign-in state surfaces as the error state).
      final user = await ref.watch(authStateProvider.future);
      if (user == null) return const [];
      return ref.watch(safetySnapshotStoreProvider).list(ownerId: user.id);
    });
