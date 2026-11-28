import 'money.dart';

/// 原币金额变化时按当前草稿的实际结算比例缩放依赖金额。用于手工、导入、旧数据与
/// 固定金额周期规则；汇率表驱动的草稿仍应重新查询对应日期汇率。
///
/// 三个金额都是 minor unit 整数；比例换算用整数四舍五入，不经过 `double` 金额。
int? scaleDependentCurrencyAmount({
  required int? dependentAmount,
  required int previousOriginalAmount,
  required int nextOriginalAmount,
}) {
  if (dependentAmount == null ||
      previousOriginalAmount <= 0 ||
      nextOriginalAmount <= 0) {
    return dependentAmount;
  }
  return proratedMinorUnits(
    dependentAmount,
    nextOriginalAmount,
    previousOriginalAmount,
  );
}
