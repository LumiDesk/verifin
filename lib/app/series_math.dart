import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'amount_format.dart';
import 'ledger_math.dart';
import 'currency_math.dart';
import 'models.dart';
import 'money.dart';
import '../l10n/app_localizations.dart';

List<String> monthAxisLabels(DateTime month) {
  final days = DateUtils.getDaysInMonth(month.year, month.month);
  return <String>[
    '${month.month}.1',
    '${month.month}.${(days / 2).round()}',
    '${month.month}.$days',
  ];
}

/// 金额趋势图纵轴刻度（入参为 minor unit 整数）。
List<String> reportAxisLabels(int maxMinorUnits) {
  final top = maxMinorUnits <= 0 ? 10000 : maxMinorUnits;
  final half = top ~/ 2;
  return <String>['0', _formatAxisAmount(half), _formatAxisAmount(top)];
}

String _formatAxisAmount(int minorUnits, {String? currencyCode}) {
  final code = currencyCode ?? activeBaseCurrencyCode;
  final factor = currencyMinorFactor(code);
  final abs = minorUnits.abs();
  if (abs >= 10000 * factor) {
    final compact = minorUnits / (10000 * factor);
    final decimals = compact.abs() >= 10 || compact % 1 == 0 ? 0 : 1;
    return '${compact.toStringAsFixed(decimals)}w';
  }
  return currencyCode == null
      ? formatAmount(minorUnits)
      : formatCurrencyNumber(minorUnits, currencyCode);
}

String twoDigitYear(int year) => (year % 100).toString().padLeft(2, '0');

int isoWeekYear(DateTime date) {
  return addCalendarDays(date, 4 - date.weekday).year;
}

int isoWeekNumber(DateTime date) {
  final thursday = addCalendarDays(date, 4 - date.weekday);
  final firstThursday = DateTime(thursday.year, 1, 4);
  final weekOne = addCalendarDays(firstThursday, 4 - firstThursday.weekday);
  return calendarDaysBetween(weekOne, thursday) ~/ 7 + 1;
}

/// 当月每日余额:基线包含本月之前的全部历史流水,余额保留正负号。

List<int> accountBalanceSeries(Account account, List<LedgerEntry> entries) {
  final now = DateTime.now();
  final days = DateUtils.getDaysInMonth(now.year, now.month);
  final monthStart = DateTime(now.year, now.month);
  var runningBalance = account.initialBalance;
  final dailyDeltas = List<int>.filled(days, 0);
  for (final entry in entries) {
    final delta = accountDeltaForEntry(entry, account.id);
    if (delta == 0) {
      continue;
    }
    final effectDate = accountEffectDate(entry);
    if (effectDate.isBefore(monthStart)) {
      runningBalance += delta;
    } else if (effectDate.year == now.year && effectDate.month == now.month) {
      dailyDeltas[effectDate.day - 1] += delta;
    }
  }
  final values = List<int>.filled(days, 0);
  for (var i = 0; i < days; i += 1) {
    runningBalance += dailyDeltas[i];
    values[i] = runningBalance;
  }
  return values;
}

/// 今年逐月月末余额:基线包含往年全部流水,余额保留正负号。

List<int> accountMonthlyBalanceSeries(
  Account account,
  List<LedgerEntry> entries,
) {
  return accountMonthlyBalanceSeriesBatch(<Account>[
    account,
  ], entries)[account.id]!;
}

/// 今年逐月月末余额(全部账户一次遍历):每个账户的 12 期结果必须与逐个账户调用
/// [accountMonthlyBalanceSeries] 完全一致——同样的往年基线、月份增量与输出口径。

Map<String, List<int>> accountMonthlyBalanceSeriesBatch(
  List<Account> accounts,
  List<LedgerEntry> entries,
) {
  final now = DateTime.now();
  final yearStart = DateTime(now.year);
  final baselines = <String, int>{
    for (final account in accounts) account.id: account.initialBalance,
  };
  final monthlyDeltas = <String, List<int>>{
    for (final account in accounts) account.id: List<int>.filled(12, 0),
  };
  for (final entry in entries) {
    final effectDate = accountEffectDate(entry);
    final beforeYear = effectDate.isBefore(yearStart);
    if (!beforeYear && effectDate.year != now.year) {
      continue;
    }
    final fromId = entry.accountId;
    final toId = entry.toAccountId;
    // 转出=转入只算一次:accountDeltaForEntry 已把两端净额合并,拆开会计重。
    for (final accountId in <String>[
      fromId,
      if (toId != null && toId != fromId) toId,
    ]) {
      final deltas = monthlyDeltas[accountId];
      if (deltas == null) {
        continue;
      }
      final delta = accountDeltaForEntry(entry, accountId);
      if (delta == 0) {
        continue;
      }
      if (beforeYear) {
        baselines[accountId] = baselines[accountId]! + delta;
      } else {
        deltas[effectDate.month - 1] += delta;
      }
    }
  }
  final result = <String, List<int>>{};
  for (final account in accounts) {
    final deltas = monthlyDeltas[account.id]!;
    var runningBalance = baselines[account.id]!;
    final values = List<int>.filled(12, 0);
    for (var month = 0; month < 12; month += 1) {
      runningBalance += deltas[month];
      values[month] = runningBalance;
    }
    result[account.id] = values;
  }
  return result;
}

/// 余额类序列的纵轴刻度:范围取序列实际的 [min, max](含 0)。

List<String> balanceAxisLabels(
  List<int> values,
  AppLocalizations l10n, {
  required String currencyCode,
}) {
  var maxValue = 0;
  var minValue = 0;
  for (final value in values) {
    if (value > maxValue) {
      maxValue = value;
    }
    if (value < minValue) {
      minValue = value;
    }
  }
  final factor = currencyMinorFactor(currencyCode);
  // 同一根轴的三个刻度必须同档：跨度上到千位时统一取整（如 3363 / 1682 / 0），
  // 否则统一保留金额小数（如 585.00 / 292.50 / 0），不能混排。
  final integerScale =
      math.max(maxValue.abs(), minValue.abs()) >= 1000 * factor;
  String labelOf(int minorUnits) {
    if (isZeroCurrencyAmount(minorUnits, currencyCode)) {
      return '0';
    }
    if (!integerScale) {
      return formatCurrencyNumber(minorUnits, currencyCode);
    }
    // 千位以上统一取整；万以上沿用带本地化单位的紧凑写法。
    return minorUnits.abs() >= 10000 * factor
        ? formatCompactAmount(l10n, minorUnits, currencyCode: currencyCode)
        : majorUnitsFromMinor(minorUnits, currencyCode).toStringAsFixed(0);
  }

  if (maxValue - minValue <= 0) {
    return <String>[labelOf(0), labelOf(50 * factor), labelOf(100 * factor)];
  }
  final labels = <String>[
    labelOf(minValue),
    labelOf(minValue + (maxValue - minValue) ~/ 2),
    labelOf(maxValue),
  ];
  // 极端值经过紧凑格式化后可能碰撞；保证三个刻度严格递增且不重复。
  for (var i = 1; i < labels.length; i++) {
    if (labels[i] == labels[i - 1]) {
      labels[i] = formatCurrencyNumber(
        minValue + (maxValue - minValue) * i ~/ 2,
        currencyCode,
      );
    }
  }
  return labels;
}

/// 年视图的 12 个月份标签；图表适配层按 x 值等距分布。
List<String> yearMonthAxisLabels() {
  return List<String>.generate(12, (index) => '${index + 1}');
}

/// 账本里最早的记账日（无交易返回 `null`）。期间选择器用它作为可选范围的下界：
/// 不给出早于「开始记账」的月份与年份。
DateTime? earliestEntryDate(List<LedgerEntry> entries) {
  if (entries.isEmpty) {
    return null;
  }
  return entries
      .map((entry) => entry.occurredAt)
      .reduce((a, b) => a.isBefore(b) ? a : b);
}

int bookkeepingDays(List<LedgerEntry> entries) {
  final first = earliestEntryDate(entries);
  if (first == null) {
    return 0;
  }
  return calendarDaysBetween(first, DateTime.now()) + 1;
}

/// 记账时长的展示文案:一年以内显示天数,超过一年显示 1.2、2 这样的年数。
(String, String) bookkeepingDurationStat(AppLocalizations l10n, int days) {
  if (days <= 365) {
    return ('$days', l10n.bookkeepingDays);
  }
  final years = days / 365;
  final text = years.toStringAsFixed(1);
  return (
    text.endsWith('.0') ? text.substring(0, text.length - 2) : text,
    l10n.bookkeepingYears,
  );
}

/// 每笔交易**生效后**其所属账户的余额（含账户初始余额）。
///
/// 供交易列表可选的「逐笔结余」使用。按 [accountEffectDate] 升序累加，同日按 id
/// 稳定排序；转账同时更新两端账户，退款按到账日计入到账账户；无账户的交易
/// （`accountId` 为空）不产生条目。返回 map 的键是交易 id。
Map<String, int> accountBalanceAfterEntry({
  required Iterable<Account> accounts,
  required Iterable<LedgerEntry> entries,
}) {
  final balances = <String, int>{
    for (final account in accounts) account.id: account.initialBalance,
  };
  final ordered = entries.toList()
    ..sort((a, b) {
      final byDate = accountEffectDate(a).compareTo(accountEffectDate(b));
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
  final result = <String, int>{};
  for (final entry in ordered) {
    final accountId = entry.accountId;
    final toAccountId = entry.toAccountId;
    if (accountId.isNotEmpty) {
      balances[accountId] =
          (balances[accountId] ?? 0) + accountDeltaForEntry(entry, accountId);
    }
    // 转出=转入时 accountDeltaForEntry 已把两端净额合并，再按转入账户加一次
    // 会把同账户转账算两遍（净额应为 −手续费）。
    if (toAccountId != null &&
        toAccountId.isNotEmpty &&
        toAccountId != accountId) {
      balances[toAccountId] =
          (balances[toAccountId] ?? 0) +
          accountDeltaForEntry(entry, toAccountId);
    }
    if (accountId.isNotEmpty) {
      result[entry.id] = balances[accountId] ?? 0;
    }
  }
  return result;
}
