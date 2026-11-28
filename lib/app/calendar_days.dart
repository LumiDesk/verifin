/// 「日历日」算术：跨夏令时（DST）也稳定的天数差与按天推进。
///
/// **为什么不能直接用 `Duration`**：`DateTime.difference` / `DateTime.add` 算的是
/// **绝对时间**，而夏令时地区的某一天可能只有 23 小时或长达 25 小时：
/// - `end.difference(start).inDays` 跨过「春季拨快」会**少算一天**
///   （America/Los_Angeles 的 2026-03-01 → 03-10 实际只隔 8 小时 23 分不足 9 天，得 8）；
/// - `date.add(const Duration(days: 1))` 跨过切换日会偏移一小时，落到相邻日的
///   23:00 或 01:00——用作「次日零点」这类边界时，会连带多算/漏掉一小时内的交易。
///
/// 这些偏差在无夏令时的地区（含中国）与 UTC 下都不显现，因此 CI 恒绿、只在
/// 欧美时区的开发机或用户手机上暴露。本模块的两个函数在**任何本地时区下结果一致**，
/// 新增日期算术一律走它们，不要再裸用 `Duration(days:)`。
library;

/// [from] 到 [to] 相隔的**日历天数**（[to] 更晚为正），忽略两者的时分秒。
///
/// 经 UTC 构造再相减：UTC 没有夏令时，每天恒为 24 小时，故结果只取决于两个
/// 日历日期本身。
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// 在 [date] 上推进 [days] 个**日历日**（可为负），保留其一天内的时刻。
///
/// 走 `DateTime` 构造函数的日期溢出规则（`day` 超出当月天数会自动进位到下月），
/// 按本地日历推进，因此跨夏令时切换也恒好落在目标日的同一时刻。
DateTime addCalendarDays(DateTime date, int days) {
  return DateTime(
    date.year,
    date.month,
    date.day + days,
    date.hour,
    date.minute,
    date.second,
    date.millisecond,
    date.microsecond,
  );
}

/// 月份序号（`年 × 12 + 月`），用于比较两个月份、判断期间先后。
///
/// 直接比较 `DateTime` 会带上「日」：拿「7 月 1 日」与「6 月 30 日」比大小没问题，
/// 但把月初与月末当作同一个「月」来比较就会算错。序号只取年月，天数不参与。
int monthIndexOf(DateTime date) => date.year * 12 + date.month;

/// 本地日历日的持久化键（`YYYY-MM-DD`）。
///
/// 交易、缓冲、周期规则等「用户选定的一天」只以这个键落库/进备份，**不落绝对
/// 瞬间**：同一笔账在 UTC+14 与 UTC−10 打开都应落在同一天，换时区或过夏令时
/// 不能把历史账目挪到相邻日期。时分秒单独保存为当日偏移。
String calendarDateKey(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

/// 解析 [calendarDateKey] 产出的日历日键；非法或越界日期返回 null。
DateTime? parseCalendarDateKey(Object? raw) {
  if (raw is! String) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final value = DateTime(year, month, day);
  if (value.year != year || value.month != month || value.day != day) {
    return null;
  }
  return value;
}

/// [date] 在当天的秒偏移（0–86399），与 [calendarDateKey] 一起构成与时区无关的
/// 本地墙钟时间。只用于展示与同日排序，不表示绝对瞬间。
int calendarSecondOfDay(DateTime date) =>
    date.hour * 3600 + date.minute * 60 + date.second;

/// 由日历日键与当日秒偏移还原**本地墙钟** `DateTime`。
///
/// 只按年月日时分秒构造，不经过 epoch 换算，因此换时区/夏令时后仍指向同一天同一
/// 墙钟时刻。夏令时缺口里的时间会被 Dart 规范化到合法时刻（当地本来就不存在该
/// 墙钟时间），这是可接受的极小损失。
DateTime calendarWallClock(DateTime date, int secondOfDay) {
  final normalized = secondOfDay.clamp(0, 86399);
  return DateTime(
    date.year,
    date.month,
    date.day,
    normalized ~/ 3600,
    (normalized % 3600) ~/ 60,
    normalized % 60,
  );
}
