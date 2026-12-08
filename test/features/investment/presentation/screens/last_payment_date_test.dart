import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/presentation/screens/add_transaction_screen.dart';

void main() {
  test(
    'the picker allows up to the end of the year ten years ahead, like import',
    () {
      expect(lastPaymentDateFor(DateTime(2026, 12, 8)), DateTime(2036, 12, 31));
      expect(lastPaymentDateFor(DateTime(2027, 1, 1)), DateTime(2037, 12, 31));
    },
  );
}
