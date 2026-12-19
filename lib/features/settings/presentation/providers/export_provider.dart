import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/calculations/calculation_engine_provider.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/settings/data/services/tax_year_export_service.dart';
import 'package:inv_tracker/features/settings/data/services/export_service.dart';

final exportServiceProvider = Provider<ExportService>((ref) {
  return ExportService(ref.watch(investmentRepositoryProvider));
});

/// State for CSV export operation
/// Uses .autoDispose to prevent memory leaks when screen is disposed
final exportStateProvider =
    NotifierProvider.autoDispose<ExportNotifier, AsyncValue<void>>(
      ExportNotifier.new,
    );

class ExportNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() {
    // Initial state is null (no operation in progress)
    return const AsyncValue.data(null);
  }

  Future<void> exportCsv() async {
    state = const AsyncValue.loading();
    try {
      await ref.read(exportServiceProvider).exportToCsv();
      if (ref.mounted) state = const AsyncValue.data(null);
    } catch (e, st) {
      if (ref.mounted) state = AsyncValue.error(e, st);
    }
  }
}

/// The tax-year statement export, in the user's base currency. Conversion
/// fails rather than guess a rate (money rules 1 and 2).
final taxYearExportServiceProvider = Provider<TaxYearExportService>((ref) {
  return TaxYearExportService(
    ref.watch(investmentRepositoryProvider),
    strictConverter(
      ref.watch(calculationEngineProvider).currency,
      ref.watch(currencyCodeProvider),
    ),
  );
});

/// State of the tax-year statement export.
final taxYearExportStateProvider =
    NotifierProvider.autoDispose<TaxYearExportNotifier, AsyncValue<void>>(
      TaxYearExportNotifier.new,
    );

class TaxYearExportNotifier extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  /// The financial years with transactions, newest first, or null on error.
  Future<List<DateTime>?> availableYears() async {
    state = const AsyncValue.loading();
    try {
      final years = await ref
          .read(taxYearExportServiceProvider)
          .availableYears();
      if (ref.mounted) state = const AsyncValue.data(null);
      return years;
    } catch (e, st) {
      if (ref.mounted) state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<void> export({
    required DateTime fyStart,
    required String shareText,
  }) async {
    state = const AsyncValue.loading();
    try {
      await ref
          .read(taxYearExportServiceProvider)
          .exportAndShare(
            fyStart: fyStart,
            currency: ref.read(currencyCodeProvider),
            shareText: shareText,
          );
      if (ref.mounted) state = const AsyncValue.data(null);
    } catch (e, st) {
      if (ref.mounted) state = AsyncValue.error(e, st);
    }
  }
}
