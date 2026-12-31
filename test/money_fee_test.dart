import 'package:flutter_test/flutter_test.dart';
import 'package:lbpay_lite/data/repositories/money_repository.dart';

void main() {
  group('integer XAF fee preview', () {
    test('rounds 1.6 percent up exactly like the deposit API', () {
      expect(MoneyRepository.feeFor(1000, 160), 16);
      expect(MoneyRepository.feeFor(1001, 160), 17);
      expect(MoneyRepository.feeFor(500000, 160), 8000);
    });

    test('rounds 2.5 and 3.5 percent up without floating point', () {
      expect(MoneyRepository.feeFor(1000, 250), 25);
      expect(MoneyRepository.feeFor(1001, 250), 26);
      expect(MoneyRepository.feeFor(1001, 350), 36);
    });
  });
}
