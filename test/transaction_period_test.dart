import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:verifin/app/ledger_math.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/transaction_period.dart';
import 'package:verifin/l10n/app_localizations.dart';

AppLocalizations get _l10n => lookupAppLocalizations(const Locale('zh'));

LedgerEntry _entry({
  required DateTime occurredAt,
  DateTime? settledAt,
  EntryType type = EntryType.expense,
}) {
  return LedgerEntry(
    id: 'entry-${occurredAt.microsecondsSinceEpoch}',
    bookId: 'book',
    type: type,
    amount: 100,
    categoryId: 'category',
    accountId: 'account',
    note: '',
    occurredAt: occurredAt,
    settledAt: settledAt,
  );
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('zh');
  });

  group('transactionPeriodWindow', () {
    test('本月按自然月，闰年 2 月取 29 日', () {
      final normal = transactionPeriodWindow(
        TransactionTimeFilter.month,
        DateTime(2026, 2, 10, 18, 30),
      )!;
      expect(normal.start, DateTime(2026, 2, 1));
      expect(normal.end, DateTime(2026, 2, 28));

      final leap = transactionPeriodWindow(
        TransactionTimeFilter.month,
        DateTime(2028, 2, 15),
      )!;
      expect(leap.end, DateTime(2028, 2, 29));
    });

    test('本季按季度首月 1 日到季末最后一天', () {
      final window = transactionPeriodWindow(
        TransactionTimeFilter.quarter,
        DateTime(2026, 5, 20),
      )!;
      expect(window.start, DateTime(2026, 4, 1));
      expect(window.end, DateTime(2026, 6, 30));
    });

    test('本年覆盖整年', () {
      final window = transactionPeriodWindow(
        TransactionTimeFilter.year,
        DateTime(2026, 7, 1),
      )!;
      expect(window.start, DateTime(2026, 1, 1));
      expect(window.end, DateTime(2026, 12, 31));
    });

    test('本周从周一到周日，跨年周也按 ISO 周', () {
      // 2026-01-01 是周四，所在周从 2025-12-29 周一开始。
      final window = transactionPeriodWindow(
        TransactionTimeFilter.week,
        DateTime(2026, 1, 1),
      )!;
      expect(window.start, DateTime(2025, 12, 29));
      expect(window.end, DateTime(2026, 1, 4));
    });

    test('近 30 天包含今天，向前推 29 天', () {
      final window = transactionPeriodWindow(
        TransactionTimeFilter.last30Days,
        DateTime(2026, 3, 31),
      )!;
      expect(window.start, DateTime(2026, 3, 2));
      expect(window.end, DateTime(2026, 3, 31));
    });

    test('近 12 个月从 11 个月前的 1 号到本月末', () {
      final window = transactionPeriodWindow(
        TransactionTimeFilter.last12Months,
        DateTime(2026, 3, 15),
      )!;
      expect(window.start, DateTime(2025, 4, 1));
      expect(window.end, DateTime(2026, 3, 31));
    });

    test('近 6 周到本周日，向前推 42 天', () {
      // 2026-03-15 是周日，窗口从 2026-02-02（周一）到 2026-03-15。
      final window = transactionPeriodWindow(
        TransactionTimeFilter.last6Weeks,
        DateTime(2026, 3, 15),
      )!;
      expect(window.start, DateTime(2026, 2, 2));
      expect(window.end, DateTime(2026, 3, 15));
    });

    test('全部时间没有有限窗口', () {
      expect(
        transactionPeriodWindow(
          TransactionTimeFilter.all,
          DateTime(2026, 12, 1),
        ),
        isNull,
      );
    });
  });

  group('transactionPeriodLabel', () {
    final now = DateTime(2026, 12, 1);

    test('本年内的月/季/周只给序号，跨年补两位年份', () {
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.month,
          DateTime(2026, 12, 15),
          _l10n,
          now: now,
        ),
        '12月',
      );
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.month,
          DateTime(2025, 3, 15),
          _l10n,
          now: now,
        ),
        '25.03',
      );
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.quarter,
          DateTime(2026, 11, 15),
          _l10n,
          now: now,
        ),
        '季度4',
      );
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.quarter,
          DateTime(2025, 8, 15),
          _l10n,
          now: now,
        ),
        '25.Q3',
      );
    });

    test('本年是「本年」，往年是具体年份', () {
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.year,
          DateTime(2026, 5, 1),
          _l10n,
          now: now,
        ),
        '本年',
      );
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.year,
          DateTime(2025, 5, 1),
          _l10n,
          now: now,
        ),
        '2025年',
      );
    });

    test('本周按 ISO 周，跨年周补年份', () {
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.week,
          DateTime(2026, 12, 1),
          _l10n,
          now: now,
        ),
        '49周',
      );
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.week,
          DateTime(2024, 12, 30),
          _l10n,
          now: now,
        ),
        '2025年1周',
      );
    });

    test('滚动窗口写起止日期', () {
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.last30Days,
          DateTime(2026, 12, 1),
          _l10n,
          now: now,
        ),
        '11月2日-12月1日',
      );
    });

    test('全部时间直接写档位名', () {
      expect(
        transactionPeriodLabel(
          TransactionTimeFilter.all,
          DateTime(2026, 12, 1),
          _l10n,
          now: now,
        ),
        '全部时间',
      );
    });
  });

  group('shiftTransactionPeriodAnchor', () {
    test('月/季/年把日规整到 1 号', () {
      expect(
        shiftTransactionPeriodAnchor(
          TransactionTimeFilter.month,
          DateTime(2026, 1, 31),
          1,
        ),
        DateTime(2026, 2, 1),
      );
      expect(
        shiftTransactionPeriodAnchor(
          TransactionTimeFilter.quarter,
          DateTime(2026, 11, 15),
          1,
        ),
        DateTime(2027, 2, 1),
      );
      expect(
        shiftTransactionPeriodAnchor(
          TransactionTimeFilter.year,
          DateTime(2026, 12, 31),
          1,
        ),
        DateTime(2027, 12, 1),
      );
    });

    test('周与滚动窗口按日历日推进', () {
      expect(
        shiftTransactionPeriodAnchor(
          TransactionTimeFilter.week,
          DateTime(2026, 3, 1),
          1,
        ),
        DateTime(2026, 3, 8),
      );
      expect(
        shiftTransactionPeriodAnchor(
          TransactionTimeFilter.last30Days,
          DateTime(2026, 3, 31),
          1,
        ),
        DateTime(2026, 4, 30),
      );
      expect(
        shiftTransactionPeriodAnchor(
          TransactionTimeFilter.last6Weeks,
          DateTime(2026, 3, 31),
          -1,
        ),
        DateTime(2026, 2, 17),
      );
    });

    test('全部时间不移动', () {
      expect(
        shiftTransactionPeriodAnchor(
          TransactionTimeFilter.all,
          DateTime(2026, 12, 1),
          1,
        ),
        DateTime(2026, 12, 1),
      );
    });
  });

  group('transactionPeriodCanStepForward', () {
    final now = DateTime(2026, 12, 1);

    test('当前窗口含今天时不能再往后', () {
      expect(
        transactionPeriodCanStepForward(
          TransactionTimeFilter.month,
          DateTime(2026, 12, 15),
          now: now,
        ),
        isFalse,
      );
      expect(
        transactionPeriodCanStepForward(
          TransactionTimeFilter.year,
          DateTime(2026, 5, 1),
          now: now,
        ),
        isFalse,
      );
      expect(
        transactionPeriodCanStepForward(
          TransactionTimeFilter.last30Days,
          DateTime(2026, 12, 1),
          now: now,
        ),
        isFalse,
      );
    });

    test('历史期间可以往后，全部时间永远不行', () {
      expect(
        transactionPeriodCanStepForward(
          TransactionTimeFilter.month,
          DateTime(2026, 11, 15),
          now: now,
        ),
        isTrue,
      );
      expect(
        transactionPeriodCanStepForward(
          TransactionTimeFilter.all,
          DateTime(2026, 12, 1),
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('elapsedDaysInWindow', () {
    final now = DateTime(2026, 12, 15);

    test('跨今天只算到今天', () {
      expect(
        elapsedDaysInWindow(
          DateWindow(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 31)),
          now: now,
        ),
        15,
      );
      expect(
        elapsedDaysInWindow(
          DateWindow(
            start: DateTime(2026, 11, 20),
            end: DateTime(2026, 12, 20),
          ),
          now: now,
        ),
        26,
      );
    });

    test('完整过去算整段，未来是 0', () {
      expect(
        elapsedDaysInWindow(
          DateWindow(start: DateTime(2026, 11, 1), end: DateTime(2026, 11, 30)),
          now: now,
        ),
        30,
      );
      expect(
        elapsedDaysInWindow(
          DateWindow(start: DateTime(2027, 1, 1), end: DateTime(2027, 1, 31)),
          now: now,
        ),
        0,
      );
    });
  });

  group('allTimeWindowFor', () {
    final now = DateTime(2026, 12, 1);

    test('覆盖最早发生日与最晚到账日，并至少包含今天', () {
      final window = allTimeWindowFor(<LedgerEntry>[
        _entry(occurredAt: DateTime(2025, 1, 10)),
        _entry(
          occurredAt: DateTime(2025, 6, 1),
          settledAt: DateTime(2026, 2, 20),
          type: EntryType.refund,
        ),
      ], now: now);
      expect(window.start, DateTime(2025, 1, 10));
      expect(window.end, DateTime(2026, 12, 1));
    });

    test('未来交易把窗口末端推到未来', () {
      final window = allTimeWindowFor(<LedgerEntry>[
        _entry(occurredAt: DateTime(2027, 1, 5)),
      ], now: now);
      expect(window.start, DateTime(2026, 12, 1));
      expect(window.end, DateTime(2027, 1, 5));
    });

    test('空流水返回今天这一天', () {
      final window = allTimeWindowFor(const <LedgerEntry>[], now: now);
      expect(window.start, DateTime(2026, 12, 1));
      expect(window.end, DateTime(2026, 12, 1));
    });
  });
}
