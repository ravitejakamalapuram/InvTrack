import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/features/settings/data/services/data_export_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_store.dart';

/// Saves a copy of the account to this device just before something the app
/// cannot undo: a Replace import or a delete. The user can bring the copy back
/// from Settings, Data Management, Restore a previous version.
///
/// A snapshot is a safety net, not a gate: if it cannot be taken (offline,
/// disk full) the action goes ahead, and [capture] says so by returning false.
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

  /// Whether a snapshot was saved. Never throws.
  ///
  /// [prune] false keeps older copies even past the limit: a restore uses it,
  /// so a restore that fails halfway cannot push out the copy being restored.
  /// The next normal snapshot prunes.
  Future<bool> capture(SafetySnapshotReason reason, {bool prune = true}) async {
    try {
      // A hung export (offline, slow storage) must not hold the delete.
      final export = await _export().timeout(captureTimeout);
      // Nothing to protect: an empty snapshot would only push a useful one out.
      if (export.investments == 0 && export.goals == 0) return false;
      await _store.save(
        export.bytes,
        ownerId: _ownerId,
        reason: reason,
        prune: prune,
      );
      return true;
    } catch (e) {
      // Type only: messages and paths can hold ids (rule 7).
      LoggerService.warn(
        'Safety snapshot not taken',
        metadata: {
          'reason': reason.name,
          'errorType': e.runtimeType.toString(),
        },
      );
      return false;
    }
  }
}
