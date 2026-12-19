import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/exposure/domain/held_with_exposure.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';

/// The sum of [values]' flows in [currency], or null when none is in it.
double? _sumIn(TerminalValues values, String currency) {
  final flows = [
    for (final cf in values.flows)
      if (cf.currency == currency) cf,
  ];
  if (flows.isEmpty) return null;
  return flows.fold<double>(0, (s, cf) => s + cf.amount);
}

/// The open investments grouped by bank or platform, with their current
/// values in the base currency.
///
/// Values come from [convertedTerminalValuesProvider], the same converted
/// current values the Overview and the investment cards use (money rule 3).
/// The deposit-insurance check reads the same values before conversion, in
/// INR, so it needs no exchange rate and rates cannot move it. While values
/// are converting to a new base currency it stays loading, so no amount is
/// ever shown under a symbol it was not converted to.
final heldWithExposureProvider = Provider<AsyncValue<HeldWithExposure>>((ref) {
  final investmentsAsync = ref.watch(activeInvestmentsProvider);
  final convertedAsync = ref.watch(convertedTerminalValuesProvider);
  final base = ref.watch(currencyCodeProvider);

  for (final a in [investmentsAsync, convertedAsync]) {
    if (a.hasError) {
      return AsyncValue.error(a.error!, a.stackTrace ?? StackTrace.current);
    }
  }
  if (!investmentsAsync.hasValue || !convertedAsync.hasValue) {
    return const AsyncValue.loading();
  }
  final converted = convertedAsync.requireValue;
  if (converted.snapshot.baseCurrency != base) {
    return const AsyncValue.loading();
  }

  // A value with no rate is dropped from the converted flows, so an
  // investment left with none has no value (money rule 4).
  final inBase = <String, double>{
    for (final MapEntry(:key, :value) in converted.byInvestment.entries)
      key: ?_sumIn(value, base),
  };
  // Only investments the screen shows a value for, so the warning never
  // counts one that is listed as awaiting a value.
  final inInr = <String, double>{
    for (final MapEntry(:key, :value) in converted.unconverted.entries)
      if (inBase.containsKey(key)) key: ?_sumIn(value, 'INR'),
  };

  return AsyncValue.data(
    HeldWithExposureBuilder.build(
      investments: investmentsAsync.requireValue,
      valuesInBase: inBase,
      valuesInInr: inInr,
    ),
  );
});

/// How many archived investments the screen leaves out (money rule 9).
final heldWithArchivedCountProvider = Provider<AsyncValue<int>>(
  (ref) => ref.watch(archivedInvestmentsProvider).whenData((a) => a.length),
);
