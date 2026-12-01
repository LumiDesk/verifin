import '../amount_format.dart' as amount_format;
import '../currency_math.dart';
import '../ledger_math.dart';
import '../models.dart';
import '../money.dart';
import 'widget_catalog.dart';

/// 单个账本的投影输入。读取其它账本不会切换活动账本，也不改写任何数据。
class WidgetBookSnapshot {
  const WidgetBookSnapshot({
    required this.book,
    required this.entries,
    required this.accounts,
    required this.rates,
    required this.budgetWindow,
    required this.budget,
    required this.usesMultipleCurrencies,
  });

  final LedgerBook book;
  final List<LedgerEntry> entries;
  final List<Account> accounts;
  final List<ExchangeRate> rates;
  final DateWindow budgetWindow;

  /// 预算金额（账本本位币 minor unit 整数）。
  final int budget;

  /// 该账本自身是否涉及多币种，决定金额是否省略重复单位（**不读活动账本的闸门**）。
  final bool usesMultipleCurrencies;
}

/// 某个模板在某个指标上的数字。**不含任何文案**：桌面显示的文字全部来自
/// 原生 `strings.xml`，这里只传数值与格式化后的金额。
class WidgetTemplateProjection {
  const WidgetTemplateProjection({
    required this.amount,
    this.points,
    this.usage,
  });

  /// 已按该账本口径格式化的金额；无法计算时是缺失占位符（`—`）。
  final String amount;

  /// 曲线数据点（本位币主单位），仅趋势/净资产模板；缺汇率等情况为 `null`（不画图）。
  final List<double>? points;

  /// 预算使用率（`0`–`1`），仅预算模板。
  final double? usage;

  Map<String, Object?> toJson() => <String, Object?>{
    'amount': amount,
    if (points != null) 'points': points,
    if (usage != null) 'usage': usage,
  };
}

/// 一个账本全部模板 × 指标的数字，可直接编码进共享存储。
class WidgetBookProjection {
  const WidgetBookProjection({required this.dateKey, required this.variants});

  /// 投影日期（`yyyy-MM-dd`）：原生据此判断「今日」是否跨天、自然周/月是否跨期。
  final String dateKey;

  /// 模板 → 指标 key → 数字。原生按实例配置的指标取对应项。
  final Map<WidgetTemplate, Map<String, WidgetTemplateProjection>> variants;
}

/// 无法计算时的占位符（与界面其它「缺失态」一致）。
const String widgetMissingAmount = '—';

/// 投影快照的结构版本；与原生 `SNAPSHOT_VERSION` 必须成对修改。
const int widgetSnapshotVersion = 5;

String widgetDateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

/// 「日」的廉价整数键（`yyyymmdd`）：只比较日历日时用它，避免每条交易都构造
/// `DateTime` 再走 [calendarDaysBetween]（那是 `=n` 次分配，实测是投影里最大的开销）。
int _dayKey(DateTime value) =>
    value.year * 10000 + value.month * 100 + value.day;

/// 从 [start] 到 [endInclusive] 的连续日历日（含两端）；自然周/月窗口最多 31 天。
List<DateTime> _calendarDaysUntil(DateTime start, DateTime endInclusive) {
  final first = dateOnly(start);
  final last = dateOnly(endInclusive);
  final count = (calendarDaysBetween(first, last) + 1).clamp(0, 400);
  return List<DateTime>.generate(
    count,
    (index) => addCalendarDays(first, index),
  );
}

/// 把一个账本投影成所有模板 × 指标的数字。
///
/// 纯函数：所有口径复用 `ledger_math` / `currency_math` 的既有入口（预算取数走
/// [budgetExpenseTotal]、退款与多币种换算走既有实现），不在这里重写领域语义。
/// 净资产窗口固定 [widgetChartDays] 个日历日；趋势一次生成近 7/30/90 日与自然
/// 本周/本月五份变体，快速记账生成今日/本周/本月三份。
///
/// 复杂度是 `O(交易数 + 账户数 × 天数)`：逐日支出/收入与账户余额增量都在一次遍历里
/// 聚合，净资产曲线按「期初余额 + 逐日前缀和」推进，不再按账户重复扫描全部交易。
WidgetBookProjection buildWidgetBookProjection({
  required WidgetBookSnapshot snapshot,
  required DateTime now,
}) {
  final today = dateOnly(now);
  final display = _amountDisplayFor(snapshot);
  final baseCurrencyCode = snapshot.book.baseCurrencyCode;
  String format(int minorUnits) =>
      formatMoney(minorUnits, baseCurrencyCode, display: display);

  // 趋势支持近 7/30/90 天；一次遍历得到 90 天桶，再切出三个窗口。
  final trendDates = List<DateTime>.generate(
    widgetTrendMaxDays,
    (index) => addCalendarDays(today, index - (widgetTrendMaxDays - 1)),
  );
  final trendIndex = <int, int>{
    for (var i = 0; i < widgetTrendMaxDays; i++) _dayKey(trendDates[i]): i,
  };
  final expenseByDay90 = List<int>.filled(widgetTrendMaxDays, 0);
  for (final entry in snapshot.entries) {
    if (entry.type != EntryType.expense) continue;
    final index = trendIndex[_dayKey(entry.occurredAt)];
    if (index == null) continue;
    expenseByDay90[index] += statAmountForEntry(entry);
  }

  // 自然周（周一起）与自然月（1 号起）只取已经过去的日子：补未来的 0 点会让
  // 曲线末端假摔，看起来像「之后没花钱」。
  final weekDays = _calendarDaysUntil(weekWindowFor(today).start, today);
  final monthDays = _calendarDaysUntil(monthWindowFor(today).start, today);
  List<int> seriesFor(List<DateTime> days) => <int>[
    // 窗口日是 90 天桶的子集；日期异常导致查不到时按 0 处理。
    for (final day in days) expenseByDay90[trendIndex[_dayKey(day)] ?? 0],
  ];
  WidgetTemplateProjection expenseProjection(List<int> points) =>
      WidgetTemplateProjection(
        amount: format(points.fold<int>(0, (sum, value) => sum + value)),
        points: points
            .map((value) => majorUnitsFromMinor(value, baseCurrencyCode))
            .toList(growable: false),
      );

  final weekProjection = expenseProjection(seriesFor(weekDays));
  final monthProjection = expenseProjection(seriesFor(monthDays));
  final todayExpense = expenseByDay90.last;

  final budgetSpent = budgetExpenseTotal(
    entriesInWindow(snapshot.entries, snapshot.budgetWindow),
  );
  final hasBudget = snapshot.budget > 0;
  final budgetUsage = hasBudget ? budgetSpent / snapshot.budget : null;
  final budgetVariants = <String, WidgetTemplateProjection>{
    WidgetBudgetMetric.remaining.key: WidgetTemplateProjection(
      amount: hasBudget
          ? format(snapshot.budget - budgetSpent)
          : widgetMissingAmount,
      usage: budgetUsage,
    ),
    WidgetBudgetMetric.used.key: WidgetTemplateProjection(
      amount: hasBudget ? format(budgetSpent) : widgetMissingAmount,
      usage: budgetUsage,
    ),
  };

  final netWorthSeries = _netWorthSeries(
    snapshot: snapshot,
    dates: _chartDates(today),
  );
  final hasVisibleAccount = snapshot.accounts.any(
    (account) => account.includeInAssets && !account.hidden,
  );
  List<double>? chartPoints(List<int?> series) {
    if (!hasVisibleAccount || series.any((value) => value == null)) return null;
    return <double>[
      for (final value in series) majorUnitsFromMinor(value!, baseCurrencyCode),
    ];
  }

  WidgetTemplateProjection netWorthProjection(List<int?> series) {
    final last = series.last;
    return WidgetTemplateProjection(
      amount: last == null ? widgetMissingAmount : format(last),
      points: chartPoints(series),
    );
  }

  return WidgetBookProjection(
    dateKey: widgetDateKey(now),
    variants: <WidgetTemplate, Map<String, WidgetTemplateProjection>>{
      WidgetTemplate.quickEntry: <String, WidgetTemplateProjection>{
        WidgetQuickEntryMetric.today.key: WidgetTemplateProjection(
          amount: format(todayExpense),
        ),
        WidgetQuickEntryMetric.week.key: WidgetTemplateProjection(
          amount: weekProjection.amount,
        ),
        WidgetQuickEntryMetric.month.key: WidgetTemplateProjection(
          amount: monthProjection.amount,
        ),
      },
      WidgetTemplate.budget: budgetVariants,
      WidgetTemplate.trend: <String, WidgetTemplateProjection>{
        WidgetTrendPeriod.last7.key: expenseProjection(
          expenseByDay90.sublist(widgetTrendMaxDays - 7),
        ),
        WidgetTrendPeriod.last30.key: expenseProjection(
          expenseByDay90.sublist(widgetTrendMaxDays - 30),
        ),
        WidgetTrendPeriod.last90.key: expenseProjection(expenseByDay90),
        WidgetTrendPeriod.week.key: weekProjection,
        WidgetTrendPeriod.month.key: monthProjection,
      },
      WidgetTemplate.netWorth: <String, WidgetTemplateProjection>{
        WidgetNetWorthMetric.net.key: netWorthProjection(netWorthSeries.net),
        WidgetNetWorthMetric.assets.key: netWorthProjection(
          netWorthSeries.assets,
        ),
        WidgetNetWorthMetric.liabilities.key: netWorthProjection(
          netWorthSeries.liabilities,
        ),
      },
    },
  );
}

List<DateTime> _chartDates(DateTime today) => List<DateTime>.generate(
  widgetChartDays,
  (index) => addCalendarDays(today, index - (widgetChartDays - 1)),
);

/// 逐日净资产 / 总资产 / 总负债（本位币），任一必要汇率缺失时该点全为 `null`。
///
/// 每个可见账户先按生效日聚合增量、再逐日前缀求和，最后交给既有的
/// [convertAccountBalancesToBase] 做多币种换算，保证与首页资产口径完全一致。
({List<int?> net, List<int?> assets, List<int?> liabilities}) _netWorthSeries({
  required WidgetBookSnapshot snapshot,
  required List<DateTime> dates,
}) {
  final visible = snapshot.accounts
      .where((account) => account.includeInAssets && !account.hidden)
      .toList(growable: false);
  if (visible.isEmpty) {
    final zeros = List<int?>.filled(dates.length, 0);
    return (net: zeros, assets: zeros, liabilities: zeros);
  }
  final dayIndex = <int, int>{
    for (var i = 0; i < dates.length; i++) _dayKey(dates[i]): i,
  };
  final windowStartKey = _dayKey(dates.first);
  final positionOf = <String, int>{
    for (var i = 0; i < visible.length; i++) visible[i].id: i,
  };
  final baseline = List<int>.generate(
    visible.length,
    (i) => visible[i].initialBalance,
  );
  final dailyDelta = List<List<int>>.generate(
    visible.length,
    (_) => List<int>.filled(dates.length, 0),
  );
  for (final entry in snapshot.entries) {
    // 待到账退款不动余额，直接跳过。
    if (entry.type == EntryType.refund && entry.settledAt == null) continue;
    final key = _dayKey(accountEffectDate(entry));
    final windowIndex = dayIndex[key];
    final beforeWindow = key < windowStartKey;
    // 窗口结束之后（含今天之后）才生效的交易不影响本窗口任何一天。
    if (windowIndex == null && !beforeWindow) continue;
    final primary = positionOf[entry.accountId];
    final toAccountId = entry.toAccountId;
    final secondary = toAccountId == null || toAccountId == entry.accountId
        ? null
        : positionOf[toAccountId];
    final positions = <int>[?primary, ?secondary];
    for (final position in positions) {
      final delta = accountDeltaForEntry(entry, visible[position].id);
      if (delta == 0) continue;
      if (windowIndex == null) {
        baseline[position] += delta;
      } else {
        dailyDelta[position][windowIndex] += delta;
      }
    }
  }

  final running = List<int>.of(baseline);
  // 常见情形（账本只有一个币种）直接求和：既省掉每天一次的换算，结果也完全一致——
  // 本位币账户不需要汇率，[ConvertedAccountBalances] 在缺率时才会返回 null。
  final baseCurrencyCode = snapshot.book.baseCurrencyCode;
  final allBaseCurrency = visible.every(
    (account) => account.currencyCode == baseCurrencyCode,
  );
  final net = <int?>[];
  final assets = <int?>[];
  final liabilities = <int?>[];
  for (var day = 0; day < dates.length; day++) {
    for (var i = 0; i < visible.length; i++) {
      running[i] += dailyDelta[i][day];
    }
    if (allBaseCurrency) {
      var assetSum = 0;
      var liabilitySum = 0;
      for (final value in running) {
        if (value > 0) {
          assetSum += value;
        } else {
          liabilitySum += -value;
        }
      }
      assets.add(assetSum);
      liabilities.add(liabilitySum);
      net.add(assetSum - liabilitySum);
      continue;
    }
    final converted = convertAccountBalancesToBase(
      accounts: visible,
      balanceOf: (account) => running[positionOf[account.id]!],
      bookId: snapshot.book.id,
      baseCurrencyCode: baseCurrencyCode,
      date: dates[day],
      rates: snapshot.rates,
    );
    if (!converted.isComplete) {
      assets.add(null);
      liabilities.add(null);
      net.add(null);
      continue;
    }
    var assetSum = 0;
    var liabilitySum = 0;
    for (final value in converted.amountsByAccountId.values) {
      if (value > 0) {
        assetSum += value;
      } else {
        liabilitySum += -value;
      }
    }
    assets.add(assetSum);
    liabilities.add(liabilitySum);
    net.add(assetSum - liabilitySum);
  }
  return (net: net, assets: assets, liabilities: liabilities);
}

/// 金额单位口径按**实例所属账本**判定：单币种账本 + 「单币种隐藏单位」时省略单位。
MoneyCodeDisplay _amountDisplayFor(WidgetBookSnapshot snapshot) =>
    amount_format.hideUnitInSingleCurrency && !snapshot.usesMultipleCurrencies
    ? MoneyCodeDisplay.none
    : amount_format.preferredMoneyCodeDisplay;
