import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/performance/performance_provider.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/auth/presentation/providers/auth_provider.dart';
import 'package:inv_tracker/features/fire_number/presentation/providers/fire_providers.dart';
import 'package:inv_tracker/features/goals/presentation/providers/goals_provider.dart';
import 'package:inv_tracker/features/settings/data/providers/safety_snapshot_provider.dart';
import 'package:inv_tracker/features/settings/data/services/data_import_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_store.dart';
import 'package:inv_tracker/features/settings/presentation/providers/usd_tag_repair_check_provider.dart';

/// Provider for DataImportService
final dataImportServiceProvider = Provider<DataImportService?>((ref) {
  final authState = ref.watch(authStateProvider);
  final user = authState.value;

  if (user == null) {
    return null;
  }

  final investmentRepository = ref.watch(investmentRepositoryProvider);
  final goalRepository = ref.watch(goalRepositoryProvider);
  final documentRepository = ref.watch(documentRepositoryProvider);
  final documentStorageService = ref.watch(documentStorageServiceProvider);
  final fireSettingsRepository = ref.watch(fireSettingsRepositoryProvider);
  final valuationRepository = ref.watch(valuationRepositoryProvider);
  final customInvestmentTypeRepository = ref.watch(
    customInvestmentTypeRepositoryProvider,
  );
  final performanceService = ref.watch(performanceServiceProvider);

  return DataImportService(
    investmentRepository: investmentRepository,
    goalRepository: goalRepository,
    documentRepository: documentRepository,
    documentStorageService: documentStorageService,
    fireSettingsRepository: fireSettingsRepository,
    valuationRepository: valuationRepository,
    customInvestmentTypeRepository: customInvestmentTypeRepository,
    performanceService: performanceService,
  );
});

/// State for ZIP import operation
/// Uses .autoDispose to prevent memory leaks when screen is disposed
final zipImportStateProvider =
    NotifierProvider.autoDispose<
      ZipImportNotifier,
      AsyncValue<ZipImportResult?>
    >(ZipImportNotifier.new);

class ZipImportNotifier extends Notifier<AsyncValue<ZipImportResult?>> {
  @override
  AsyncValue<ZipImportResult?> build() {
    // Initial state is null (no import in progress)
    return const AsyncValue.data(null);
  }

  /// Import data from a ZIP file
  Future<ZipImportResult> importFromZip(
    Uint8List zipBytes,
    ImportStrategy strategy, {
    bool takeSnapshot = true,
  }) async {
    state = const AsyncValue.loading();
    try {
      final service = ref.read(dataImportServiceProvider);
      if (service == null) {
        throw Exception('User not authenticated');
      }
      // Replace deletes everything first: keep a copy to come back to.
      // A file the import rejects at once changes nothing, so it takes no
      // snapshot (each one would push an older copy out).
      if (takeSnapshot &&
          strategy == ImportStrategy.replace &&
          _looksImportable(zipBytes)) {
        await ref
            .read(safetySnapshotServiceProvider)
            ?.capture(SafetySnapshotReason.replaceImport);
      }
      final result = await service.importFromZip(
        zipBytes,
        strategy,
        baseCurrency: ref.read(currencyCodeProvider),
      );
      state = AsyncValue.data(result);
      ref.read(usdTagRepairPendingCheckProvider.notifier).reportImport(result);
      return result;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Reset the import state
  void reset() {
    state = const AsyncValue.data(null);
  }

  /// The checks the import makes first (a readable ZIP with metadata.json and
  /// cashflows.csv).
  static bool _looksImportable(Uint8List zipBytes) {
    try {
      final archive = ZipDecoder().decodeBytes(zipBytes, verify: true);
      // The exporter always writes both; the import rejects a ZIP without
      // either before it changes anything.
      return archive.findFile('metadata.json') != null &&
          archive.findFile('cashflows.csv') != null;
    } catch (_) {
      return false;
    }
  }
}
