import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/calculations/calculation_engine_provider.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/exposure/domain/held_with_exposure.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';

/// [dicgcCoverInr] in the base currency, or null when there is no INR rate
/// (today's or a cached one): the deposit-insurance check is then skipped
/// rather than compare amounts in different currencies (money rule 2).
final dicgcCoverInBaseProvider = FutureProvider<double?>((ref) async {
  final base = ref.watch(currencyCodeProvider);
  if (base == 'INR') return dicgcCoverInr;
  final engine = ref.watch(calculationEngineProvider);
  try {
    final rate = await engine.currency.rateToday(from: 'INR', to: base);
    return dicgcCoverInr * rate;
  } on CurrencyConversionException {
    return null;
  }
});

/// The open investments grouped by bank or platform, with their current
/// values in the base currency.
///
/// Values come from [convertedTerminalValuesProvider], the same converted
/// current values the Overview and the investment cards use (money rule 3).
/// While they are converting to a new base currency it stays loading, so no
/// amount is ever shown under a symbol it was not converted to.
final heldWithExposureProvider = Provider<AsyncValue<HeldWithExposure>>((ref) {
  final investmentsAsync = ref.watch(activeInvestmentsProvider);
  final convertedAsync = ref.watch(convertedTerminalValuesProvider);
  final coverAsync = ref.watch(dicgcCoverInBaseProvider);
  final base = ref.watch(currencyCodeProvider);

  for (final a in [investmentsAsync, convertedAsync]) {
    if (a.hasError) {
      return AsyncValue.error(a.error!, a.stackTrace ?? StackTrace.current);
    }
  }
  if (!investmentsAsync.hasValue ||
      !convertedAsync.hasValue ||
      coverAsync.isLoading && !coverAsync.hasValue) {
    return const AsyncValue.loading();
  }
  final converted = convertedAsync.requireValue;
  if (converted.snapshot.baseCurrency != base) {
    return const AsyncValue.loading();
  }

  final values = <String, double>{};
  for (final MapEntry(:key, :value) in converted.byInvestment.entries) {
    // A value with no rate is dropped from the converted flows, so an
    // investment left with none has no value (money rule 4).
    final flows = [
      for (final cf in value.flows)
        if (cf.currency == base) cf,
    ];
    if (flows.isEmpty) continue;
    values[key] = flows.fold(0.0, (s, cf) => s + cf.amount);
  }

  return AsyncValue.data(
    HeldWithExposureBuilder.build(
      investments: investmentsAsync.requireValue,
      valuesInBase: values,
      // No rate (or a failed lookup) skips the check; it never guesses.
      coverInBase: coverAsync.asData?.value,
    ),
  );
});

/// How many archived investments the screen leaves out (money rule 9).
final heldWithArchivedCountProvider = Provider<int>(
  (ref) => ref.watch(archivedInvestmentsProvider).value?.length ?? 0,
);
