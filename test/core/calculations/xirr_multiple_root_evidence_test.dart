import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/xirr_solver.dart';

void main() {
  test('non-conventional flows can have two exact XIRR roots', () {
    final dates = [
      DateTime.utc(2025, 1, 1),
      DateTime.utc(2026, 1, 1),
      DateTime.utc(2027, 1, 1),
    ];
    const amounts = [-100000.0, 230000.0, -132000.0];

    double npv(double rate) {
      var value = 0.0;
      for (var i = 0; i < dates.length; i++) {
        final years = dates[i].difference(dates.first).inDays / 365.0;
        value += amounts[i] / pow(1 + rate, years);
      }
      return value;
    }

    expect(npv(0.10), closeTo(0.0, 1e-6));
    expect(npv(0.20), closeTo(0.0, 1e-6));

    // Characterize today's solver without prescribing which root it selects.
    // #1273 must define ambiguity semantics before changing this API.
    final result = XirrSolver.solve(dates, amounts);
    expect(result.method, XirrMethod.exact);
    expect(result.value, isNotNull);
    expect(npv(result.value!), closeTo(0.0, 0.1));
  });
}
