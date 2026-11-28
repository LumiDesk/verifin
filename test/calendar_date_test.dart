import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/calendar_days.dart';
import 'package:verifin/app/models.dart';

/// 交易日/到账日/周期规则日期的持久化约定：
/// 落库与备份只存**本地日历日键**（+ 交易的当日秒偏移），不存 epoch 绝对瞬间。
///
/// 这些用例锁住「换时区/过夏令时后年月日不漂移」的行为：新格式按年月日重建墙钟，
/// 旧备份的无偏移 ISO 也按墙钟原样读入，不再做一次本地时区换算。
void main() {
  Map<String, Object?> jsonRoundTrip(Map<String, Object?> json) =>
      jsonDecode(jsonEncode(json)) as Map<String, Object?>;

  group('日历日键', () {
    test('编码与解析互逆，非法日期返回 null', () {
      expect(calendarDateKey(DateTime(2026, 3, 9)), '2026-03-09');
      expect(parseCalendarDateKey('2026-03-09'), DateTime(2026, 3, 9));
      expect(parseCalendarDateKey('2026-02-30'), isNull);
      expect(parseCalendarDateKey('2026-3-9'), isNull);
      expect(parseCalendarDateKey(20260309), isNull);
    });

    test('当日秒偏移与墙钟时间互逆', () {
      final at = DateTime(2026, 3, 9, 23, 58, 41);
      expect(calendarSecondOfDay(at), 23 * 3600 + 58 * 60 + 41);
      expect(
        calendarWallClock(DateTime(2026, 3, 9), calendarSecondOfDay(at)),
        at,
      );
    });
  });

  group('交易日期 JSON', () {
    LedgerEntry entry(DateTime occurredAt, {DateTime? settledAt}) =>
        LedgerEntry(
          id: 'e1',
          bookId: 'default',
          type: EntryType.refund,
          amount: 10,
          categoryId: 'cat',
          accountId: 'acc',
          note: '',
          occurredAt: occurredAt,
          refundOf: 'origin',
          settledAt: settledAt,
        );

    test('新格式写日历日键与当日秒偏移，往返后墙钟不变', () {
      final original = entry(
        DateTime(2026, 3, 10, 23, 30, 15),
        settledAt: DateTime(2026, 3, 12, 8, 15),
      );
      final json = jsonRoundTrip(original.toJson());
      expect(json['occurredDate'], '2026-03-10');
      expect(json['occurredTime'], 23 * 3600 + 30 * 60 + 15);
      expect(json['settledDate'], '2026-03-12');
      expect(json.containsKey('occurredAt'), isFalse);
      expect(json.containsKey('settledAt'), isFalse);

      final restored = LedgerEntry.fromJson(json);
      expect(restored.occurredAt, DateTime(2026, 3, 10, 23, 30, 15));
      expect(restored.settledAt, DateTime(2026, 3, 12));
      expect(restored.toJson(), original.toJson());
    });

    test('旧格式 occurredAt/settledAt 按墙钟原样读入', () {
      // 旧版 toIso8601String 写的是本地墙钟（无偏移）。恢复时必须保持同一墙钟，
      // 若再按 UTC 或另一时区解释，日期就会整体平移。
      final restored = LedgerEntry.fromJson(<String, Object?>{
        'id': 'legacy',
        'type': 'expense',
        'amount': 12.5,
        'categoryId': 'cat',
        'accountId': 'acc',
        'note': '',
        'occurredAt': '2026-03-10T23:30:15.000',
        'settledAt': '2026-03-12T08:15:00.000',
      });
      expect(restored.occurredAt, DateTime(2026, 3, 10, 23, 30, 15));
      expect(restored.settledAt, DateTime(2026, 3, 12));
      // 再次导出时换用新格式，但日期不变。
      expect(restored.toJson()['occurredDate'], '2026-03-10');
      expect(restored.toJson()['settledDate'], '2026-03-12');
    });

    test('新格式缺少 occurredTime 时按当天零点读入', () {
      final restored = LedgerEntry.fromJson(<String, Object?>{
        'id': 'no-time',
        'type': 'expense',
        'amount': 1,
        'categoryId': 'cat',
        'accountId': 'acc',
        'note': '',
        'occurredDate': '2026-03-10',
      });
      expect(restored.occurredAt, DateTime(2026, 3, 10));
    });
  });

  group('周期规则日期 JSON', () {
    RecurringRule rule(DateTime startDate, DateTime nextRunDate) =>
        RecurringRule(
          id: 'r1',
          bookId: 'default',
          type: EntryType.expense,
          amount: 100,
          categoryId: 'cat',
          accountId: 'acc',
          note: '',
          frequency: RecurringFrequency.monthly,
          startDate: startDate,
          nextRunDate: nextRunDate,
        );

    test('只存日历日：往返后丢掉时分、日期不变', () {
      final json = jsonRoundTrip(
        rule(DateTime(2026, 1, 31, 9, 5), DateTime(2026, 2, 28, 9, 5)).toJson(),
      );
      expect(json['startDate'], '2026-01-31');
      expect(json['nextRunDate'], '2026-02-28');
      final restored = RecurringRule.fromJson(json);
      expect(restored.startDate, DateTime(2026, 1, 31));
      expect(restored.nextRunDate, DateTime(2026, 2, 28));
    });

    test('旧格式 ISO 日期取年月日、不随时区平移', () {
      final restored = RecurringRule.fromJson(<String, Object?>{
        'id': 'legacy-rule',
        'type': 'expense',
        'amount': 100,
        'categoryId': 'cat',
        'accountId': 'acc',
        'note': '',
        'frequency': 'monthly',
        'startDate': '2026-01-31T23:30:00.000',
        'nextRunDate': '2026-02-28T00:05:00.000',
      });
      expect(restored.startDate, DateTime(2026, 1, 31));
      expect(restored.nextRunDate, DateTime(2026, 2, 28));
    });
  });
}
