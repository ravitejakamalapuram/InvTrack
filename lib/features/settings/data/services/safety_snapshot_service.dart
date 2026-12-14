import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/features/settings/data/services/data_export_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_store.dart';

/// Saves a copy of the account to this device just before something the app
/// cannot undo: a Replace import. The user can bring the copy back
/// from Settings, Data Management, Restore a previous version.
///
/// What [SafetySnapshotService.capture] did.
enum SnapshotOutcome {
  /// A copy was saved.
  saved,

  /// The account has nothing to protect, so no copy was needed.
  nothingToSave,

  /// A copy could not be saved.
  failed,
}

/// A snapshot is a safety net, not a gate: if it cannot be taken (offline,
/// disk full) the action goes ahead, and [capture] says so with [SnapshotOutcome.failed].
class SafetySnapshotService {
  SafetySnapshotService({
    required SafetySnapshotStore store,
    required String ownerId,
    required Future<ZipExport> Function() export,
    this.captureTimeout = const Duration(seconds: 30),
  }) : _store = store,
       _ownerId = ownerId,
       _export = export;

  final SafetySnapshotStore _store;
  final String _ownerId;
  final Future<ZipExport> Function() _export;

  final Duration captureTimeout;

  /// What happened to the snapshot. Never throws.
  ///
  /// [prune] false keeps older copies even past the limit: a restore uses it,
  /// so a restore that fails halfway cannot push out the copy being restored.
  /// The next normal snapshot prunes.
  Future<SnapshotOutcome> capture(
    SafetySnapshotReason reason, {
    bool prune = true,
  }) async {
    try {
      // A hung export (offline, slow storage) must not hold the import.
      final export = await _export().timeout(captureTimeout);
      // Nothing to protect: an empty snapshot would only push a useful one out.
      if (export.investments == 0 && export.goals == 0) {
        return SnapshotOutcome.nothingToSave;
      }
      await _store.save(
        export.bytes,
        ownerId: _ownerId,
        reason: reason,
        prune: prune,
      );
      return SnapshotOutcome.saved;
    } catch (e) {
      // Type only: messages and paths can hold ids (rule 7).
      LoggerService.warn(
        'Safety snapshot not taken',
        metadata: {
          'reason': reason.name,
          'errorType': e.runtimeType.toString(),
        },
      );
      return SnapshotOutcome.failed;
    }
  }
}
