import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/widgets/metric_with_tooltip.dart';

void main() {
  Future<Size> iconTargetSize(
    WidgetTester tester, {
    required bool largeTapTarget,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: MetricWithTooltip(
              label: 'XIRR',
              tooltip: 'Yearly return',
              largeTapTarget: largeTapTarget,
            ),
          ),
        ),
      ),
    );
    return tester.getSize(find.byType(Tooltip));
  }

  testWidgets('the info icon target is 48dp when asked for', (tester) async {
    final size = await iconTargetSize(tester, largeTapTarget: true);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  });

  testWidgets('the info icon stays small by default', (tester) async {
    final size = await iconTargetSize(tester, largeTapTarget: false);
    expect(size.height, lessThan(48));
  });
}
