/// 金额的最小货币单位（ISO 4217 minor unit）整数表示。
///
/// **权威金额一律用 `int` minor unit**：模型字段、SQLite、备份 JSON、统计与余额
/// 计算都存整数分（CNY/USD 分、JPY 元、KWD 厘……），不再用 `double` 表示金额。
/// 浮点只允许出现在这些边界：
/// - 汇率、百分比、比例等**非金额数量**；
/// - 用户输入/展示的十进制文本与图表坐标（经本文件或 `currency_math.dart` 换算）。
///
/// 为什么不用 `double`：`0.1 + 0.2 != 0.3`，多笔加减/退款冲抵/预算累计会出现
/// `48.889999999999986` 一类残差，必须靠“每次运算后按币种归一化”打补丁；而整数
/// 分在加、减、比较上是精确的，换算与比例只在明确边界四舍五入一次。
library;

import 'dart:math' as math;

import 'currency_catalog.dart';

/// [currencyCode] 的 minor unit 位数（CNY/USD=2、JPY=0、KWD=3）。
int currencyMinorUnit(String currencyCode) =>
    CurrencyCatalog.require(currencyCode.toUpperCase()).minorUnit;

/// 1 主单位等于多少 minor unit（10 的 minorUnit 次方）。
int currencyMinorFactor(String currencyCode) =>
    _pow10(currencyMinorUnit(currencyCode));

const List<int> _pow10Cache = <int>[1, 10, 100, 1000, 10000, 100000, 1000000];

int _pow10(int exponent) {
  if (exponent >= 0 && exponent < _pow10Cache.length) {
    return _pow10Cache[exponent];
  }
  var value = 1;
  for (var i = 0; i < exponent; i++) {
    value *= 10;
  }
  return value;
}

/// 把**主单位数值**（如导入 parser 解析出的 `12.34`）四舍五入成 minor unit 整数。
///
/// 只用于解析/导入等外部数值入口；内部金额运算不要回到主单位再换算。
int minorUnitsFromMajor(num major, String currencyCode) {
  if (!major.isFinite) {
    throw ArgumentError.value(major, 'major', '金额必须是有限数值');
  }
  final factor = currencyMinorFactor(currencyCode);
  return (major * factor).round();
}

/// 把 minor unit 整数还原成主单位 `double`：**只允许用于图表坐标等纯展示**，
/// 不得用于任何账务计算或持久化。
double majorUnitsFromMinor(int minor, String currencyCode) =>
    minor / currencyMinorFactor(currencyCode);

/// 按最小单位整数解析用户输入的十进制金额文本；格式非法返回 null。
///
/// 支持：前后空白、全角数字/符号、千分位逗号、常见货币符号、正负号、`.5`、`12.`
/// 与超过 minor unit 位数的小数（多出的位数四舍五入，half away from zero）。
/// 不吞掉非法字符：`12abc`、`1.2.3`、单独 `-` 一律返回 null。
int? tryParseMinorUnits(
  String? raw,
  String currencyCode, {
  bool allowNegative = true,
}) {
  if (raw == null) {
    return null;
  }
  var text = _normalizeNumericText(raw);
  if (text.isEmpty) {
    return null;
  }
  var negative = false;
  if (text.startsWith('-')) {
    if (!allowNegative) {
      return null;
    }
    negative = true;
    text = text.substring(1);
  } else if (text.startsWith('+')) {
    text = text.substring(1);
  } else if (text.startsWith('−')) {
    // U+2212 MINUS SIGN
    if (!allowNegative) {
      return null;
    }
    negative = true;
    text = text.substring(1);
  }
  if (text.isEmpty || text == '.' || !RegExp(r'^\d*\.?\d*$').hasMatch(text)) {
    return null;
  }
  final dot = text.indexOf('.');
  if (dot >= 0 && text.indexOf('.', dot + 1) >= 0) {
    return null;
  }
  final integerPart = dot < 0 ? text : text.substring(0, dot);
  final fractionPart = dot < 0 ? '' : text.substring(dot + 1);
  if (integerPart.isEmpty && fractionPart.isEmpty) {
    return null;
  }
  final minorUnit = currencyMinorUnit(currencyCode);
  final digits = integerPart.isEmpty ? '0' : integerPart;
  // 只保留 minorUnit 位小数，多出的第 1 位决定四舍五入（half away from zero）。
  final kept = fractionPart.length <= minorUnit
      ? fractionPart.padRight(minorUnit, '0')
      : fractionPart.substring(0, minorUnit);
  var value = int.tryParse('$digits$kept');
  if (value == null) {
    return null;
  }
  if (fractionPart.length > minorUnit) {
    final nextDigit = fractionPart.codeUnitAt(minorUnit) - 0x30;
    if (nextDigit >= 5) {
      value += 1;
    }
  }
  return negative ? -value : value;
}

/// 归一化数字文本：全角转半角、去掉千分位与货币符号/空白。
///
/// 这些字符在用户输入法、旧备份和第三方账单里都可能出现；集中在这里处理，
/// 避免每个入口各写一套 replaceAll 互相漂移。
String _normalizeNumericText(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    if (rune >= 0xFF10 && rune <= 0xFF19) {
      buffer.writeCharCode(rune - 0xFF10 + 0x30); // ０-９ → 0-9
    } else if (rune == 0xFF0E) {
      buffer.write('.'); // ．
    } else if (rune == 0xFF0C) {
      // fullwidth comma：千分位，直接丢弃
    } else if (rune == 0xFF0D) {
      buffer.write('-'); // －
    } else if (rune == 0xFF0B) {
      buffer.write('+'); // ＋
    } else {
      buffer.writeCharCode(rune);
    }
  }
  var text = buffer.toString().trim();
  // 常见货币符号与千分位/空白：只出现在金额两端或数字之间，全部剥掉。
  text = text.replaceAll(RegExp(r'[,\s\u00A0\u2009\u202F]'), '');
  text = text.replaceAll(RegExp(r'[¥￥$€£₩₹₽₺₴₫฿₱]'), '');
  return text.trim();
}

/// 币种切换但用户没有改数字时，保持**主单位数值**不变。
///
/// 例：CNY `12.34`（1234 minor）切到 JPY 仍然是 `12.34` 日元（保留两位输入），
/// 而不是把 1234 当成 1234 日元。先还原主单位再按新币种最小单位换算一次。
int reinterpretMinorUnits(int amount, String fromCurrency, String toCurrency) {
  if (fromCurrency.toUpperCase() == toCurrency.toUpperCase()) {
    return amount;
  }
  final major = majorUnitsFromMinor(amount, fromCurrency);
  return minorUnitsFromMajor(major, toCurrency);
}

/// 整数比例换算：`value * numerator / denominator`，四舍五入（half away from zero）。
///
/// 用于按比例分摊/冲抵（退款净额、预算周期折算等）。先乘后除，中间用 BigInt 防溢出，
/// 不退回 `double`。
int proratedMinorUnits(int value, int numerator, int denominator) {
  if (denominator == 0) {
    throw ArgumentError.value(denominator, 'denominator', '分母不能为 0');
  }
  if (numerator == 0 || value == 0) {
    return 0;
  }
  final bigValue = BigInt.from(value);
  final bigNumerator = BigInt.from(numerator);
  final bigDenominator = BigInt.from(denominator);
  final product = bigValue * bigNumerator;
  // ~/ 向零取整；remainder 与 product 同号（不能用 %，BigInt 的 % 是欧几里得
  // 取模，负被除数会得到正余数，导致负数四舍五入方向反掉）。
  var result = product ~/ bigDenominator;
  final remainder = product.remainder(bigDenominator);
  if (remainder != BigInt.zero) {
    // 四舍五入：余数绝对值 >= |分母|/2 时向远离 0 的方向进位。
    final doubledRemainder = remainder.abs() * BigInt.two;
    if (doubledRemainder >= bigDenominator.abs()) {
      result += remainder.isNegative ? -BigInt.one : BigInt.one;
    }
  }
  final converted = result.toInt();
  // BigInt.toInt() 在极端越界时会截断；金额场景远达不到该量级，仍做防御性校验。
  if (BigInt.from(converted) != result) {
    throw StateError('金额比例换算溢出');
  }
  return converted;
}

/// minor unit 整数取绝对值（避免 `-0` 之类概念；int 本就没有 -0）。
int absMinorUnits(int value) => value.abs();

/// 把 minor unit 整数限制在 `[lower, upper]`。
int clampMinorUnits(int value, int lower, int upper) =>
    value < lower ? lower : (value > upper ? upper : value);

/// `[0, 1]` 的比例 getter：金额类 ratio 只用于展示进度条/百分比。
double minorRatio(int value, int total) =>
    total == 0 ? 0 : (value / total).clamp(0.0, 1.0);

/// 已用额度：账户负余额的绝对值。
int usedCreditMinor(int balanceMinor) => balanceMinor < 0 ? -balanceMinor : 0;

/// 可用额度；未设额度返回 null。
int? availableCreditMinor(int? creditLimitMinor, int balanceMinor) =>
    creditLimitMinor == null
    ? null
    : creditLimitMinor - usedCreditMinor(balanceMinor);

/// 求最大公约数（仅供测试/工具使用，不参与金额换算）。
int gcdInt(int a, int b) {
  var x = a.abs();
  var y = b.abs();
  while (y != 0) {
    final t = x % y;
    x = y;
    y = t;
  }
  return x;
}

/// 金额整除（向零取整）；给需要把金额拆成整份的场景用。
int divideMinorUnits(int value, int divisor) {
  if (divisor == 0) {
    throw ArgumentError.value(divisor, 'divisor', '除数不能为 0');
  }
  return value ~/ divisor;
}

/// 安全整数除法（四舍五入）给比率/均值展示用。
int roundMinorUnitsDivision(int value, int divisor) =>
    proratedMinorUnits(value, 1, divisor);

/// 10 的幂；公开给迁移/工具脚本复用。
int pow10(int exponent) => _pow10(math.max(0, exponent));
