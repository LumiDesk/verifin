/// 多币种领域模型：静态货币定义、账本设置状态、转换来源与本地汇率。
library;

import '../calendar_days.dart';

const String defaultCurrencyCode = 'CNY';

class CurrencyDefinition {
  const CurrencyDefinition({
    required this.code,
    required this.numericCode,
    required this.nameZh,
    required this.nameEn,
    required this.symbol,
    required this.minorUnit,
  });

  final String code;
  final String numericCode;
  final String nameZh;
  final String nameEn;
  final String symbol;
  final int minorUnit;

  String nameForLocale(String localeName) =>
      localeName.toLowerCase().startsWith('zh') ? nameZh : nameEn;
}

enum CurrencySetupStatus {
  legacyUnconfirmed,
  confirmed;

  static CurrencySetupStatus fromStorage(String? value) {
    return CurrencySetupStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => CurrencySetupStatus.legacyUnconfirmed,
    );
  }
}

enum ConversionSource {
  identity,
  manual,
  rateTable,
  imported,
  legacy;

  static ConversionSource fromStorage(String? value) {
    return ConversionSource.values.firstWhere(
      (source) => source.name == value,
      orElse: () => ConversionSource.legacy,
    );
  }
}

enum RecurringRatePolicy {
  latestAvailable,
  fixedAmounts;

  static RecurringRatePolicy fromStorage(String? value) {
    return RecurringRatePolicy.values.firstWhere(
      (policy) => policy.name == value,
      orElse: () => RecurringRatePolicy.fixedAmounts,
    );
  }
}

enum ExchangeRateSource {
  manual,
  imported;

  static ExchangeRateSource fromStorage(String? value) {
    return ExchangeRateSource.values.firstWhere(
      (source) => source.name == value,
      orElse: () => ExchangeRateSource.manual,
    );
  }
}

enum CurrencyFractionStyle {
  compact,
  standard;

  static CurrencyFractionStyle fromStorage(String? value) {
    return CurrencyFractionStyle.values.firstWhere(
      (style) => style.name == value,
      orElse: () => CurrencyFractionStyle.compact,
    );
  }
}

/// 用户可选的金额货币单位样式。
///
/// [symbol] 使用紧凑的后置符号（如 `100 ¥`），[code] 使用无歧义的前置 ISO
/// 代码（如 `CNY 100`）。是否在单币种账本隐藏单位由独立偏好控制。
enum MoneyUnitStyle {
  symbol,
  code;

  static MoneyUnitStyle fromStorage(String? value) {
    return MoneyUnitStyle.values.firstWhere(
      (style) => style.name == value,
      orElse: () => MoneyUnitStyle.symbol,
    );
  }
}

enum MoneyCodeDisplay { none, code, symbol }

class ExchangeRate {
  const ExchangeRate({
    required this.id,
    required this.bookId,
    required this.baseCurrencyCode,
    required this.currencyCode,
    required this.effectiveDate,
    required this.rateToBase,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String bookId;
  final String baseCurrencyCode;
  final String currencyCode;
  final DateTime effectiveDate;
  final double rateToBase;
  final ExchangeRateSource source;
  final DateTime createdAt;
  final DateTime updatedAt;

  ExchangeRate copyWith({
    double? rateToBase,
    ExchangeRateSource? source,
    DateTime? effectiveDate,
    DateTime? updatedAt,
  }) {
    return ExchangeRate(
      id: id,
      bookId: bookId,
      baseCurrencyCode: baseCurrencyCode,
      currencyCode: currencyCode,
      effectiveDate: effectiveDate ?? this.effectiveDate,
      rateToBase: rateToBase ?? this.rateToBase,
      source: source ?? this.source,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'bookId': bookId,
      'baseCurrencyCode': baseCurrencyCode,
      'currencyCode': currencyCode,
      'effectiveDate': currencyDateKey(effectiveDate),
      'rateToBase': rateToBase,
      'source': source.name,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  static ExchangeRate fromJson(Map<String, Object?> json) {
    final now = DateTime.now();
    final effectiveDate = parseCurrencyDateKey(json['effectiveDate']);
    if (effectiveDate == null) {
      throw const FormatException('汇率生效日期格式不正确');
    }
    return ExchangeRate(
      id: json['id'] as String? ?? '',
      bookId: json['bookId'] as String? ?? 'default',
      baseCurrencyCode:
          (json['baseCurrencyCode'] as String? ?? defaultCurrencyCode)
              .toUpperCase(),
      currencyCode: (json['currencyCode'] as String? ?? defaultCurrencyCode)
          .toUpperCase(),
      effectiveDate: effectiveDate,
      rateToBase: (json['rateToBase'] as num? ?? 0).toDouble(),
      source: ExchangeRateSource.fromStorage(json['source'] as String?),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? now,
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? now,
    );
  }
}

/// 汇率生效日等「日历日」的持久化键（`YYYY-MM-DD`）。
///
/// 与 [calendarDateKey] 是同一实现：汇率、交易、周期规则统一用不含时区的日历日，
/// 避免换时区后同一生效日/记账日落到相邻日期。保留本函数只为汇率/汇率导入等既有
/// 调用点的语义名称。
String currencyDateKey(DateTime date) => calendarDateKey(date);

DateTime? parseCurrencyDateKey(Object? raw) => parseCalendarDateKey(raw);
