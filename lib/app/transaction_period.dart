import '../l10n/app_localizations.dart';
import 'ledger_math.dart';
import 'models.dart';
import 'series_math.dart';

/// 交易/报告共用的时间范围档位。
///
/// 交易明细页与账户报告页必须使用同一套窗口、标签和步进语义；否则同一个
/// 「近 30 天」在两个页面会落到不同日期，或者「查看更多」带过去的范围对不上。
enum TransactionTimeFilter {
  all,
  year,
  quarter,
  month,
  week,
  last12Months,
  last30Days,
  last6Weeks;

  String label(AppLocalizations l10n) {
    switch (this) {
      case TransactionTimeFilter.all:
        return l10n.timeAll;
      case TransactionTimeFilter.year:
        return l10n.timeYear;
      case TransactionTimeFilter.quarter:
        return l10n.timeQuarter;
      case TransactionTimeFilter.month:
        return l10n.thisMonth;
      case TransactionTimeFilter.week:
        return l10n.timeWeek;
      case TransactionTimeFilter.last12Months:
        return l10n.timeLast12Months;
      case TransactionTimeFilter.last30Days:
        return l10n.timeLast30Days;
      case TransactionTimeFilter.last6Weeks:
        return l10n.timeLast6Weeks;
    }
  }
}

/// 档位对应的闭区间窗口；[TransactionTimeFilter.all] 没有有限窗口，返回 null。
///
/// 窗口边界以本地日历日计算，跨夏令时稳定（内部用 `addCalendarDays` /
/// `calendarDaysBetween`，不用 `Duration(days:)`）。
DateWindow? transactionPeriodWindow(
  TransactionTimeFilter filter,
  DateTime anchor,
) {
  final day = dateOnly(anchor);
  switch (filter) {
    case TransactionTimeFilter.all:
      return null;
    case TransactionTimeFilter.year:
      return DateWindow(
        start: DateTime(day.year),
        end: DateTime(day.year, 12, 31),
      );
    case TransactionTimeFilter.quarter:
      final quarter = ((day.month - 1) ~/ 3) + 1;
      final startMonth = (quarter - 1) * 3 + 1;
      return DateWindow(
        start: DateTime(day.year, startMonth),
        end: DateTime(day.year, startMonth + 3, 0),
      );
    case TransactionTimeFilter.month:
      return DateWindow(
        start: DateTime(day.year, day.month),
        end: DateTime(day.year, day.month + 1, 0),
      );
    case TransactionTimeFilter.week:
      final start = addCalendarDays(day, -(day.weekday - 1));
      return DateWindow(start: start, end: addCalendarDays(start, 6));
    case TransactionTimeFilter.last12Months:
      return DateWindow(
        start: DateTime(day.year, day.month - 11),
        end: DateTime(day.year, day.month + 1, 0),
      );
    case TransactionTimeFilter.last30Days:
      return DateWindow(start: addCalendarDays(day, -29), end: day);
    case TransactionTimeFilter.last6Weeks:
      final weekEnd = addCalendarDays(day, 7 - day.weekday);
      return DateWindow(start: addCalendarDays(weekEnd, -41), end: weekEnd);
  }
}

/// 期间胶囊/卡片角标的短标签。
///
/// 本年内的月/周/季只写序号（`12月`、`第48周`、`第4季`），跨年补两位年份；
/// 滚动窗口写起止日期。`all` 直接写「全部时间」。
String transactionPeriodLabel(
  TransactionTimeFilter filter,
  DateTime anchor,
  AppLocalizations l10n, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final day = dateOnly(anchor);
  final period = transactionPeriodWindow(filter, day);
  if (period == null) {
    return filter.label(l10n);
  }
  switch (filter) {
    case TransactionTimeFilter.all:
      return filter.label(l10n);
    case TransactionTimeFilter.year:
      return day.year == current.year
          ? l10n.timeYear
          : l10n.yearLabel(day.year);
    case TransactionTimeFilter.quarter:
      final quarter = ((day.month - 1) ~/ 3) + 1;
      return day.year == current.year
          ? l10n.quarterLabel(quarter)
          : '${twoDigitYear(day.year)}.Q$quarter';
    case TransactionTimeFilter.month:
      return day.year == current.year
          ? l10n.monthNumber(day.month)
          : '${twoDigitYear(day.year)}.${day.month.toString().padLeft(2, '0')}';
    case TransactionTimeFilter.week:
      final week = isoWeekNumber(day);
      final year = isoWeekYear(day);
      return year == current.year
          ? l10n.weekNumber(week)
          : l10n.yearWeek(year, week);
    case TransactionTimeFilter.last12Months:
    case TransactionTimeFilter.last30Days:
      return '${l10n.dateMonthDay(period.start)}-${l10n.dateMonthDay(period.end)}';
    case TransactionTimeFilter.last6Weeks:
      return '${twoDigitYear(isoWeekYear(period.start))}.${isoWeekNumber(period.start).toString().padLeft(2, '0')}-${twoDigitYear(isoWeekYear(period.end))}.${isoWeekNumber(period.end).toString().padLeft(2, '0')}';
  }
}

/// 把锚点按档位推进（[direction] 为 +1 下一期 / -1 上一期）。
///
/// 年/季/月/近12个月只需年月，日被规整到 1 号；周与滚动窗口按日历日推进。
DateTime shiftTransactionPeriodAnchor(
  TransactionTimeFilter filter,
  DateTime anchor,
  int direction,
) {
  final day = dateOnly(anchor);
  switch (filter) {
    case TransactionTimeFilter.all:
      return day;
    case TransactionTimeFilter.year:
      return DateTime(day.year + direction, day.month);
    case TransactionTimeFilter.quarter:
      return DateTime(day.year, day.month + direction * 3);
    case TransactionTimeFilter.month:
      return DateTime(day.year, day.month + direction);
    case TransactionTimeFilter.week:
      return addCalendarDays(day, direction * 7);
    case TransactionTimeFilter.last12Months:
      return DateTime(day.year, day.month + direction * 12);
    case TransactionTimeFilter.last30Days:
      return addCalendarDays(day, direction * 30);
    case TransactionTimeFilter.last6Weeks:
      return addCalendarDays(day, direction * 42);
  }
}

/// 是否还能往后翻一期。
///
/// 报告页用：当前窗口已经包含今天（或已经在未来）时，再往后只会得到未来期间，
/// 没有查看价值，`›` 应该禁用。`all` 永远不能步进。
bool transactionPeriodCanStepForward(
  TransactionTimeFilter filter,
  DateTime anchor, {
  DateTime? now,
}) {
  final window = transactionPeriodWindow(filter, anchor);
  if (window == null) {
    return false;
  }
  final today = dateOnly(now ?? DateTime.now());
  return dateOnly(window.end).isBefore(today);
}

/// 窗口内已经过去的天数（含今天）。供需要按已过天数取日均等派生值的调用方使用。
///
/// 窗口完整在过去时返回整段天数；窗口完全在未来时返回 0；跨今天时只算到今天。
int elapsedDaysInWindow(DateWindow window, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final start = dateOnly(window.start);
  final end = dateOnly(window.end);
  if (today.isBefore(start)) {
    return 0;
  }
  final effectiveEnd = today.isAfter(end) ? end : today;
  return calendarDaysBetween(start, effectiveEnd) + 1;
}

/// 「全部时间」的有限窗口：覆盖这批流水的最早/最晚日期，并至少包含今天。
///
/// 余额侧同时看发生日与退款到账日，避免已到账退款落在窗口外。没有任何流水时
/// 返回 [today, today]，由调用方决定是否展示空态。
DateWindow allTimeWindowFor(Iterable<LedgerEntry> entries, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  var earliest = today;
  var latest = today;
  for (final entry in entries) {
    final dates = <DateTime>[
      entry.occurredAt,
      if (entry.settledAt != null) entry.settledAt!,
    ];
    for (final date in dates) {
      final day = dateOnly(date);
      if (day.isBefore(earliest)) {
        earliest = day;
      }
      if (day.isAfter(latest)) {
        latest = day;
      }
    }
  }
  return DateWindow(start: earliest, end: latest);
}
