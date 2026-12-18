import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/error/error_handler.dart';
import 'package:inv_tracker/core/utils/app_feedback.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/features/auth/presentation/providers/auth_provider.dart';
import 'package:inv_tracker/features/settings/data/providers/data_import_provider.dart';
import 'package:inv_tracker/features/settings/data/providers/safety_snapshot_provider.dart';
import 'package:inv_tracker/features/settings/data/services/data_import_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_store.dart';
import 'package:inv_tracker/features/settings/presentation/utils/import_error_text.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:intl/intl.dart';

/// Lists the copies InvTrack saved on this device before a Replace import,
/// and brings one back. Restoring is a Replace import, which first
/// saves a copy of the current data, so a restore can be undone too.
///
/// Shows dates and reasons only, never amounts or names (rules 7 and 8).
class RestorePreviousVersionScreen extends ConsumerStatefulWidget {
  const RestorePreviousVersionScreen({super.key});

  @override
  ConsumerState<RestorePreviousVersionScreen> createState() =>
      _RestorePreviousVersionScreenState();
}

class _RestorePreviousVersionScreenState
    extends ConsumerState<RestorePreviousVersionScreen> {
  bool _restoring = false;

  String _reasonText(AppLocalizations l10n, SafetySnapshotReason reason) =>
      switch (reason) {
        SafetySnapshotReason.replaceImport => l10n.snapshotReasonReplaceImport,
      };

  Future<void> _restore(SafetySnapshot snapshot) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await AppFeedback.showConfirmDialog(
      context: context,
      title: l10n.restoreSnapshotConfirmTitle,
      message: l10n.restoreSnapshotConfirmMessage,
      confirmText: l10n.restoreSnapshotAction,
      isDestructive: false,
    );
    if (!confirmed || !mounted) return;

    final user = ref.read(authStateProvider).value;
    if (user == null) return;
    setState(() => _restoring = true);
    try {
      final bytes = await ref
          .read(safetySnapshotStoreProvider)
          .read(snapshot.path, ownerId: user.id);
      // Save the current data first, without pruning, so a restore that fails
      // halfway cannot push out the copy being restored. If that copy cannot
      // be saved the restore does not start: it would be the only way back.
      // An empty account has nothing to protect, so it restores freely.
      final saved = await ref
          .read(safetySnapshotServiceProvider)
          ?.capture(SafetySnapshotReason.replaceImport, prune: false);
      if (saved == null || saved == SnapshotOutcome.failed) {
        if (mounted) {
          AppFeedback.showError(context, l10n.restoreSnapshotNoSafetyCopy);
        }
        return;
      }
      final result = await ref
          .read(zipImportStateProvider.notifier)
          .importFromZip(bytes, ImportStrategy.replace, takeSnapshot: false);
      if (!mounted) return;
      if (result.hasErrors) {
        AppFeedback.showError(
          context,
          l10n.importCompletedWithErrors(
            importErrorText(l10n, result.errors.first),
          ),
        );
      } else if (result.warnings.isNotEmpty) {
        // Part of the copy could not be brought back (for example an
        // attachment file missing on this device): never plain success.
        AppFeedback.showError(
          context,
          l10n.importedWithWarnings(result.warnings.length),
        );
      } else {
        AppFeedback.showSuccess(context, l10n.restoreSnapshotDone);
      }
    } catch (e, st) {
      // Logged (type only, no data); the person sees the localized message.
      ErrorHandler.handle(e, st, showFeedback: false);
      if (mounted) AppFeedback.showError(context, l10n.restoreSnapshotFailed);
    } finally {
      // The screen may have been closed while the restore ran.
      if (mounted) {
        ref.invalidate(safetySnapshotsProvider);
        setState(() => _restoring = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final snapshots = ref.watch(safetySnapshotsProvider);
    final format = DateFormat.yMMMd(
      Localizations.localeOf(context).toString(),
    ).add_jm();

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.restorePreviousVersionTitle, style: AppTypography.h3),
      ),
      body: snapshots.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.restoreSnapshotFailed),
              TextButton(
                onPressed: () => ref.invalidate(safetySnapshotsProvider),
                child: Text(l10n.retry),
              ),
            ],
          ),
        ),
        data: (items) => ListView(
          padding: EdgeInsets.all(AppSpacing.md),
          children: [
            Text(l10n.restorePreviousVersionIntro),
            SizedBox(height: AppSpacing.md),
            if (items.isEmpty)
              Text(l10n.restorePreviousVersionEmpty)
            else
              for (final snapshot in items)
                ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(_reasonText(l10n, snapshot.reason)),
                  subtitle: Text(format.format(snapshot.createdAt.toLocal())),
                  trailing: _restoring
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.restore),
                  onTap: _restoring ? null : () => _restore(snapshot),
                ),
          ],
        ),
      ),
    );
  }
}
