import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/entry_currency_draft.dart';

void main() {
  test('原币金额变化按既有结算比例缩放并遵循目标币种精度', () {
    expect(
      scaleDependentCurrencyAmount(
        dependentAmount: 7235,
        previousOriginalAmount: 1000,
        nextOriginalAmount: 2000,
      ),
      14470,
    );
    expect(
      scaleDependentCurrencyAmount(
        dependentAmount: 1234,
        previousOriginalAmount: 2000,
        nextOriginalAmount: 1000,
      ),
      617,
    );
  });

  test('缺少依赖金额时保持 null，不猜 1:1', () {
    expect(
      scaleDependentCurrencyAmount(
        dependentAmount: null,
        previousOriginalAmount: 1000,
        nextOriginalAmount: 2000,
      ),
      isNull,
    );
  });
}
