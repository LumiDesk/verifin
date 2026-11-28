import 'amount_format.dart' as amount_format;
import 'calendar_days.dart';
import 'currency_catalog.dart';
import 'models.dart';
import 'money.dart';

/// 账本是否实际涉及多个币种：账户、交易、周期规则或已维护汇率中出现非本位币即为多币种。
///
/// 「单币种隐藏单位」的判定在活动账本（`amount_format` 全局闸门）和桌面小组件
/// （按实例所属账本）两处共用这一份口径，避免各写一套导致显示不一致。
bool bookUsesMultipleCurrencies({
  required String bookId,
  required String baseCurrencyCode,
  required Iterable<Account> accounts,
  required Iterable<LedgerEntry> entries,
  required Iterable<RecurringRule> rules,
  required Iterable<ExchangeRate> rates,
}) =>
    accounts.any(
      (account) =>
          account.bookId == bookId && account.currencyCode != baseCurrencyCode,
    ) ||
    entries.any(
      (entry) =>
          entry.bookId == bookId && entry.currencyCode != baseCurrencyCode,
    ) ||
    rules.any(
      (rule) => rule.bookId == bookId && rule.currencyCode != baseCurrencyCode,
    ) ||
    rates.any(
      (rate) => rate.bookId == bookId && rate.currencyCode != baseCurrencyCode,
    );

/// [currencyCode] 下金额是否为零（minor unit 整数没有容差概念）。
bool isZeroCurrencyAmount(int minorUnits, String currencyCode) {
  CurrencyCatalog.require(currencyCode);
  return minorUnits == 0;
}

/// 仅格式化数值，不附加货币代码或符号。入参是 **minor unit 整数**。
String formatCurrencyNumber(
  int minorUnits,
  String currencyCode, {
  CurrencyFractionStyle? style,
}) {
  final currency = CurrencyCatalog.require(currencyCode);
  final minorUnit = currency.minorUnit;
  final factor = pow10(minorUnit);
  final negative = minorUnits < 0;
  final absolute = minorUnits.abs();
  final whole = absolute ~/ factor;
  final fraction = absolute % factor;
  final compact =
      (style ?? amount_format.currencyFractionStyle) ==
      CurrencyFractionStyle.compact;
  if (minorUnit == 0 || (compact && fraction == 0)) {
    return '${negative ? '-' : ''}$whole';
  }
  final digits = fraction.toString().padLeft(minorUnit, '0');
  if (!compact) {
    return '${negative ? '-' : ''}$whole.$digits';
  }
  final trimmed = digits.replaceFirst(RegExp(r'0+$'), '');
  return '${negative ? '-' : ''}$whole.$trimmed';
}

/// 金额文本（minor unit → 主单位十进制字符串，不带货币标识）。
///
/// 用于输入框回填、CSV 导出等**需要十进制文本**的边界；展示请用
/// [formatCurrencyNumber] / [formatUserMoney]，不要手拼。
String majorTextFromMinorUnits(
  int minorUnits,
  String currencyCode, {
  bool trimTrailingZeros = true,
}) {
  final minorUnit = currencyMinorUnit(currencyCode);
  final negative = minorUnits < 0;
  final absolute = minorUnits.abs();
  final factor = pow10(minorUnit);
  final whole = absolute ~/ factor;
  if (minorUnit == 0) {
    return '${negative ? '-' : ''}$whole';
  }
  final digits = (absolute % factor).toString().padLeft(minorUnit, '0');
  if (!trimTrailingZeros) {
    return '${negative ? '-' : ''}$whole.$digits';
  }
  final trimmed = digits.replaceFirst(RegExp(r'0+$'), '');
  if (trimmed.isEmpty) {
    return '${negative ? '-' : ''}$whole';
  }
  return '${negative ? '-' : ''}$whole.$trimmed';
}

/// 格式化带货币标识的金额。入参是 **minor unit 整数**。
///
/// 代码使用不可歧义的 `CNY 12.34` 形式；符号使用紧凑的 `12.34 ¥` 形式。
String formatMoney(
  int minorUnits,
  String currencyCode, {
  MoneyCodeDisplay display = MoneyCodeDisplay.code,
  CurrencyFractionStyle? style,
}) {
  final currency = CurrencyCatalog.require(currencyCode);
  final number = formatCurrencyNumber(minorUnits, currency.code, style: style);
  return switch (display) {
    MoneyCodeDisplay.none => number,
    MoneyCodeDisplay.code => '${currency.code} $number',
    MoneyCodeDisplay.symbol => '$number ${_compactCurrencySymbol(currency)}',
  };
}

/// 用户界面的金额格式：遵循设置中的单位样式，并可在单币种账本隐藏重复单位。
///
/// [forceUnit] 用于同一控件同时展示两个币种的换算字段；单币种账本草稿中的两端金额
/// 也必须保留单位，不能产生歧义。
String formatUserMoney(
  int minorUnits,
  String currencyCode, {
  bool forceUnit = false,
  CurrencyFractionStyle? style,
}) {
  return formatMoney(
    minorUnits,
    currencyCode,
    display: forceUnit
        ? amount_format.preferredMoneyCodeDisplay
        : amount_format.activeMoneyCodeDisplay,
    style: style,
  );
}

String formatSignedUserMoney(
  int minorUnits,
  String currencyCode, {
  bool forceUnit = false,
  CurrencyFractionStyle? style,
}) {
  return formatSignedMoney(
    minorUnits,
    currencyCode,
    display: forceUnit
        ? amount_format.preferredMoneyCodeDisplay
        : amount_format.activeMoneyCodeDisplay,
    style: style,
  );
}

/// 设置页预览和卡片“单位”提示使用的紧凑单位文本。
String displayCurrencyUnit(String currencyCode, {MoneyUnitStyle? unitStyle}) {
  final currency = CurrencyCatalog.require(currencyCode);
  return switch (unitStyle ?? amount_format.moneyUnitStyle) {
    MoneyUnitStyle.code => currency.code,
    MoneyUnitStyle.symbol => _compactCurrencySymbol(currency),
  };
}

/// 界面文字里的货币单位是否应隐藏：单币种账本 + 用户开启「单币种隐藏单位」。
///
/// 与 [formatUserMoney] 共用同一个闸门（`amount_format.activeMoneyCodeDisplay`）。
/// 金额旁的重复单位由格式化函数负责；这个 getter 供**单独占一个位置的单位文字**使用
/// ——页头副标题、卡片角标、AI 摘要句等。它们不走格式化函数，历史上各自拼接字符串，
/// 因而整体绕过了偏好。
bool get textCurrencyUnitHidden =>
    amount_format.activeMoneyCodeDisplay == MoneyCodeDisplay.none;

/// 界面文字用的单位文本；应隐藏时返回 null。
///
/// 拿到 null 就整段省略，不要渲染空串、也不要把分隔符留下。
String? optionalCurrencyUnit(String currencyCode) =>
    textCurrencyUnitHidden ? null : displayCurrencyUnit(currencyCode);

String _compactCurrencySymbol(CurrencyDefinition currency) {
  // CLDR 的 CNY 常规符号是 `CN¥`，用于跨地区文本消歧很合适，但用户选择“符号”
  // 样式时期待的是紧凑的 `¥`；需要无歧义时可切回 ISO 代码样式。
  return currency.code == 'CNY' ? '¥' : currency.symbol;
}

String formatSignedMoney(
  int minorUnits,
  String currencyCode, {
  MoneyCodeDisplay display = MoneyCodeDisplay.code,
  CurrencyFractionStyle? style,
}) {
  if (minorUnits == 0) {
    return formatMoney(0, currencyCode, display: display, style: style);
  }
  final prefix = minorUnits > 0 ? '+' : '-';
  return '$prefix${formatMoney(minorUnits.abs(), currencyCode, display: display, style: style)}';
}

/// 面向界面的可读汇率：常见数值最多 4 位小数，极小汇率逐步放宽到 8 位，
/// 避免 `0.138888889` 一类长串，同时不会把合法的小汇率轻易显示成 0。
///
/// 汇率是比率而非金额，仍用 `double`。
String formatRateValue(num value) {
  if (!value.isFinite) return '—';
  final absolute = value.abs();
  if (absolute == 0) return '0';
  final fractionDigits = absolute >= 0.01
      ? 4
      : absolute >= 0.0001
      ? 6
      : 8;
  final fixed = value.toDouble().toStringAsFixed(fractionDigits);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// 数据导出使用的高精度汇率文本；与界面可读格式分开，避免 CSV 往返损失精度。
///
/// 汇率是比率而非金额，仍用 `double`。
String formatRateValueExact(num value) {
  if (!value.isFinite) return '—';
  final fixed = value.toDouble().toStringAsFixed(10);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// 查找某一日可使用的最新汇率；绝不使用未来汇率。
ExchangeRate? exchangeRateAt({
  required String bookId,
  required String baseCurrencyCode,
  required String currencyCode,
  required DateTime date,
  required Iterable<ExchangeRate> rates,
}) {
  final normalizedBase = baseCurrencyCode.toUpperCase();
  final normalizedCurrency = currencyCode.toUpperCase();
  ExchangeRate? latest;
  for (final rate in rates) {
    if (rate.bookId != bookId ||
        rate.baseCurrencyCode.toUpperCase() != normalizedBase ||
        rate.currencyCode.toUpperCase() != normalizedCurrency ||
        !isValidExchangeRate(rate.rateToBase) ||
        calendarDaysBetween(rate.effectiveDate, date) < 0) {
      continue;
    }
    if (latest == null ||
        calendarDaysBetween(latest.effectiveDate, rate.effectiveDate) > 0) {
      latest = rate;
    }
  }
  return latest;
}

double? rateToBaseAt({
  required String bookId,
  required String baseCurrencyCode,
  required String currencyCode,
  required DateTime date,
  required Iterable<ExchangeRate> rates,
}) {
  if (baseCurrencyCode.toUpperCase() == currencyCode.toUpperCase()) return 1;
  return exchangeRateAt(
    bookId: bookId,
    baseCurrencyCode: baseCurrencyCode,
    currencyCode: currencyCode,
    date: date,
    rates: rates,
  )?.rateToBase;
}

bool isValidExchangeRate(num value) => value.isFinite && value > 0;

sealed class CurrencyConversionResult {
  const CurrencyConversionResult();
}

final class ConvertedCurrencyAmount extends CurrencyConversionResult {
  const ConvertedCurrencyAmount({
    required this.amount,
    required this.sourceRateToBase,
    required this.targetRateToBase,
    this.sourceRateDate,
    this.targetRateDate,
  });

  /// 换算后的目标币种金额（minor unit 整数）。
  final int amount;
  final double sourceRateToBase;
  final double targetRateToBase;
  final DateTime? sourceRateDate;
  final DateTime? targetRateDate;
}

final class MissingCurrencyRate extends CurrencyConversionResult {
  const MissingCurrencyRate(this.currencyCodes);

  final Set<String> currencyCodes;
}

/// 经账本本位币进行交叉换算：`原币金额 × 原币汇率 ÷ 目标币汇率`。
///
/// 入参与结果都是 minor unit 整数；只有汇率乘法使用 `double`，最后按目标币种
/// minor unit 四舍五入一次。
CurrencyConversionResult convertCurrencyAmount({
  required int amount,
  required String sourceCurrencyCode,
  required String targetCurrencyCode,
  required String baseCurrencyCode,
  required String bookId,
  required DateTime date,
  required Iterable<ExchangeRate> rates,
}) {
  final source = sourceCurrencyCode.toUpperCase();
  final target = targetCurrencyCode.toUpperCase();
  final base = baseCurrencyCode.toUpperCase();
  CurrencyCatalog.require(source);
  CurrencyCatalog.require(target);
  CurrencyCatalog.require(base);
  if (source == target) {
    return ConvertedCurrencyAmount(
      amount: amount,
      sourceRateToBase: 1,
      targetRateToBase: 1,
    );
  }

  final sourceRate = source == base
      ? null
      : exchangeRateAt(
          bookId: bookId,
          baseCurrencyCode: base,
          currencyCode: source,
          date: date,
          rates: rates,
        );
  final targetRate = target == base
      ? null
      : exchangeRateAt(
          bookId: bookId,
          baseCurrencyCode: base,
          currencyCode: target,
          date: date,
          rates: rates,
        );
  final missing = <String>{
    if (source != base && sourceRate == null) source,
    if (target != base && targetRate == null) target,
  };
  if (missing.isNotEmpty) return MissingCurrencyRate(missing);

  final sourceRateValue = sourceRate?.rateToBase ?? 1;
  final targetRateValue = targetRate?.rateToBase ?? 1;
  final sourceFactor = currencyMinorFactor(source);
  final targetFactor = currencyMinorFactor(target);
  final converted = amount * sourceRateValue / targetRateValue;
  return ConvertedCurrencyAmount(
    amount: (converted * targetFactor / sourceFactor).round(),
    sourceRateToBase: sourceRateValue,
    targetRateToBase: targetRateValue,
    sourceRateDate: sourceRate?.effectiveDate,
    targetRateDate: targetRate?.effectiveDate,
  );
}

/// 把「源币种 minor unit 金额」按 [rate]（1 源币 = rate 目标币）换算成目标币种
/// minor unit 整数；用于保存时冻结本位币金额。
int convertMinorUnitsByRate({
  required int amount,
  required String sourceCurrencyCode,
  required String targetCurrencyCode,
  required double rate,
}) {
  if (!isValidExchangeRate(rate)) {
    throw ArgumentError.value(rate, 'rate', '汇率必须是有限正数');
  }
  final source = sourceCurrencyCode.toUpperCase();
  final target = targetCurrencyCode.toUpperCase();
  if (source == target) {
    return amount;
  }
  final targetFactor = currencyMinorFactor(target);
  final sourceFactor = currencyMinorFactor(source);
  return (amount * rate * targetFactor / sourceFactor).round();
}

/// 交易列表/只读查询用于跨币种比较的本位币金额；不写回模型、不进入收支统计。
/// 收支使用保存时冻结的本位币金额，转账才按交易日汇率临时折算转出端实际金额。
int? comparableEntryAmountInBase({
  required LedgerEntry entry,
  required Iterable<Account> accounts,
  required String baseCurrencyCode,
  required Iterable<ExchangeRate> rates,
}) {
  switch (entry.type) {
    case EntryType.expense:
      return entry.netBaseAmount;
    case EntryType.income:
      return entry.baseAmount;
    case EntryType.refund:
      return entry.baseAmount;
    case EntryType.transfer:
      final sourceAccount = accounts
          .where((account) => account.id == entry.accountId)
          .firstOrNull;
      final sourceCode = sourceAccount?.currencyCode ?? entry.currencyCode;
      final sourceAmount = entry.accountAmount ?? entry.amount;
      final result = convertCurrencyAmount(
        amount: sourceAmount,
        sourceCurrencyCode: sourceCode,
        targetCurrencyCode: baseCurrencyCode,
        baseCurrencyCode: baseCurrencyCode,
        bookId: entry.bookId,
        date: entry.occurredAt,
        rates: rates,
      );
      return result is ConvertedCurrencyAmount ? result.amount : null;
  }
}

bool isExchangeRateStale(
  ExchangeRate rate,
  DateTime asOf, {
  int thresholdDays = 30,
}) {
  if (thresholdDays < 0) {
    throw ArgumentError.value(thresholdDays, 'thresholdDays', '不能小于零');
  }
  return calendarDaysBetween(rate.effectiveDate, asOf) > thresholdDays;
}

class ConvertedAccountBalances {
  const ConvertedAccountBalances({
    required this.amountsByAccountId,
    required this.missingCurrencyCodes,
    required this.affectedAccountIds,
    required this.rateDatesByAccountId,
    required this.staleAccountIds,
  });

  /// 各账户余额折算到账本本位币后的 minor unit 整数。
  final Map<String, int> amountsByAccountId;
  final Set<String> missingCurrencyCodes;
  final Set<String> affectedAccountIds;
  final Map<String, DateTime> rateDatesByAccountId;
  final Set<String> staleAccountIds;

  bool get isComplete => missingCurrencyCodes.isEmpty;

  int? get completeTotal => isComplete
      ? amountsByAccountId.values.fold<int>(0, (sum, value) => sum + value)
      : null;
}

/// Converts account-native balances to one ledger base currency. If any rate
/// is missing, [completeTotal] is null; callers must not display a partial sum.
ConvertedAccountBalances convertAccountBalancesToBase({
  required Iterable<Account> accounts,
  required int Function(Account account) balanceOf,
  required String bookId,
  required String baseCurrencyCode,
  required DateTime date,
  required Iterable<ExchangeRate> rates,
}) {
  final amounts = <String, int>{};
  final missingCodes = <String>{};
  final affectedIds = <String>{};
  final rateDates = <String, DateTime>{};
  final staleAccountIds = <String>{};
  for (final account in accounts) {
    final balance = balanceOf(account);
    if (isZeroCurrencyAmount(balance, account.currencyCode)) {
      amounts[account.id] = 0;
      continue;
    }
    final result = convertCurrencyAmount(
      amount: balance,
      sourceCurrencyCode: account.currencyCode,
      targetCurrencyCode: baseCurrencyCode,
      baseCurrencyCode: baseCurrencyCode,
      bookId: bookId,
      date: date,
      rates: rates,
    );
    if (result is ConvertedCurrencyAmount) {
      amounts[account.id] = result.amount;
      final rateDate = result.sourceRateDate;
      if (rateDate != null) {
        rateDates[account.id] = rateDate;
        if (calendarDaysBetween(rateDate, date) > 30) {
          staleAccountIds.add(account.id);
        }
      }
    } else if (result is MissingCurrencyRate) {
      missingCodes.addAll(result.currencyCodes);
      affectedIds.add(account.id);
    }
  }
  return ConvertedAccountBalances(
    amountsByAccountId: Map<String, int>.unmodifiable(amounts),
    missingCurrencyCodes: Set<String>.unmodifiable(missingCodes),
    affectedAccountIds: Set<String>.unmodifiable(affectedIds),
    rateDatesByAccountId: Map<String, DateTime>.unmodifiable(rateDates),
    staleAccountIds: Set<String>.unmodifiable(staleAccountIds),
  );
}
