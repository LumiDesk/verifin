import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/l10n/app_localizations_zh.dart';
import 'package:verifin/app/amount_format.dart' as amount_format;
import 'package:verifin/app/credit_card.dart';
import 'package:verifin/app/image_cropper.dart';
import 'package:verifin/app/ledger_math.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/series_math.dart';

import 'support/test_harness.dart';

void main() {
  test('退款在到账日而不是发起日改变账户余额趋势', () {
    final now = DateTime.now();
    final account = Account(
      id: 'cash',
      bookId: 'default',
      name: '现金',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 0,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final refund = LedgerEntry(
      id: 'refund',
      bookId: 'default',
      type: EntryType.refund,
      amount: 1000,
      accountAmount: 1000,
      baseAmount: 1000,
      categoryId: 'dining',
      accountId: account.id,
      note: '',
      occurredAt: DateTime(now.year, now.month, 1),
      refundOf: 'expense',
      settledAt: DateTime(now.year, now.month, 4),
    );

    final values = accountBalanceSeries(account, <LedgerEntry>[refund]);
    expect(values[0], 0);
    expect(values[2], 0);
    expect(values[3], 1000);
  });

  useTestDatabases();

  test('DateWindow.days 正常区间含首尾，逆序区间返回空不崩溃', () {
    final normal = DateWindow(
      start: DateTime(2026, 7, 1),
      end: DateTime(2026, 7, 3),
    ).days;
    expect(normal.length, 3);
    expect(normal.first, DateTime(2026, 7, 1));
    expect(normal.last, DateTime(2026, 7, 3));

    // end 早于 start：不再抛异常，返回空列表。
    final reversed = DateWindow(
      start: DateTime(2026, 7, 3),
      end: DateTime(2026, 7, 1),
    ).days;
    expect(reversed, isEmpty);
  });

  test('formatEntryStamp 今天只给时间、今年带月日、往年带年份', () {
    final now = DateTime(2026, 7, 12, 15, 30);
    // 今天：只有时间，不带日期。
    expect(formatEntryStamp(DateTime(2026, 7, 12, 9, 5), now: now), '09:05');
    expect(formatEntryStamp(DateTime(2026, 7, 12, 23, 59), now: now), '23:59');
    // 今年非今天：MM/dd HH:mm（月日补零）。
    expect(
      formatEntryStamp(DateTime(2026, 7, 8, 14, 30), now: now),
      '07/08 14:30',
    );
    expect(
      formatEntryStamp(DateTime(2026, 1, 3, 0, 0), now: now),
      '01/03 00:00',
    );
    // 往年：yyyy/MM/dd HH:mm。
    expect(
      formatEntryStamp(DateTime(2024, 7, 8, 14, 30), now: now),
      '2024/07/08 14:30',
    );
    // 同月同日但不同年，仍算往年（按年份判定，非「近一年」）。
    expect(
      formatEntryStamp(DateTime(2025, 7, 12, 15, 30), now: now),
      '2025/07/12 15:30',
    );
  });

  test('weekWindowFor 覆盖周一至周日（含跨月的周）', () {
    // 2026-07-10 是周五，本周为 07-06(周一)~07-12(周日)。
    final w = weekWindowFor(DateTime(2026, 7, 10, 15));
    expect(w.start, DateTime(2026, 7, 6));
    expect(w.end, DateTime(2026, 7, 12));
    expect(w.days.length, 7);

    // 跨月：2026-08-01 是周六，本周应从 07-27 起。
    final cross = weekWindowFor(DateTime(2026, 8, 1));
    expect(cross.start, DateTime(2026, 7, 27));
    expect(cross.end, DateTime(2026, 8, 2));
  });

  test('quarterWindowFor / quarterOfMonth 覆盖整季', () {
    expect(quarterOfMonth(7), 3);
    final q3 = quarterWindowFor(DateTime(2026, 8, 15));
    expect(q3.start, DateTime(2026, 7, 1));
    expect(q3.end, DateTime(2026, 9, 30));

    final q1 = quarterWindowFor(DateTime(2026, 2, 3));
    expect(q1.start, DateTime(2026, 1, 1));
    expect(q1.end, DateTime(2026, 3, 31));
  });

  test('monthlyNetValuesForType 按月聚合指定类型、只算当年、用净额', () {
    LedgerEntry expense(
      String id,
      DateTime at,
      int amount, {
      int refunded = 0,
    }) => LedgerEntry(
      id: id,
      bookId: 'b',
      type: EntryType.expense,
      amount: amount,
      categoryId: 'c',
      accountId: 'a',
      note: '',
      occurredAt: at,
      refundedAmount: refunded,
    );
    final entries = <LedgerEntry>[
      expense('a', DateTime(2026, 1, 5), 10000),
      expense('b', DateTime(2026, 1, 20), 5000, refunded: 2000), // 净 30
      expense('c', DateTime(2026, 3, 8), 20000),
      expense('d', DateTime(2025, 3, 8), 99900), // 去年，不计
      LedgerEntry(
        id: 'inc',
        bookId: 'b',
        type: EntryType.income,
        amount: 30000,
        categoryId: 'c',
        accountId: 'a',
        note: '',
        occurredAt: DateTime(2026, 1, 9),
      ),
    ];
    final values = monthlyNetValuesForType(entries, 2026, EntryType.expense);
    expect(values.length, 12);
    expect(values[0], 13000); // 1 月：100 + 30
    expect(values[2], 20000); // 3 月
    expect(values[5], 0); // 6 月无数据
  });

  test('android package name is not the Flutter template package', () async {
    final buildGradle = File('android/app/build.gradle.kts').readAsStringSync();
    final mainActivity = File(
      'android/app/src/main/kotlin/top/talyra42/verifin/MainActivity.kt',
    ).readAsStringSync();

    expect(buildGradle, contains('applicationId = "top.talyra42.verifin"'));
    expect(buildGradle, isNot(contains('com.example.verifin')));
    expect(mainActivity, contains('package top.talyra42.verifin'));
  });

  test('account balance series keeps history baseline and sign', () async {
    final now = DateTime.now();
    final account = Account(
      id: 'acc-series',
      bookId: 'default',
      name: '测试卡',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 10000,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final lastMonth = DateTime(
      now.year,
      now.month,
    ).subtract(const Duration(days: 1));
    final entries = <LedgerEntry>[
      LedgerEntry(
        id: 'prior',
        bookId: 'default',
        type: EntryType.expense,
        amount: 30000,
        categoryId: 'dining',
        accountId: account.id,
        note: '',
        occurredAt: lastMonth,
      ),
      LedgerEntry(
        id: 'current',
        bookId: 'default',
        type: EntryType.expense,
        amount: 5000,
        categoryId: 'dining',
        accountId: account.id,
        note: '',
        occurredAt: DateTime(now.year, now.month, 1, 10),
      ),
    ];

    final values = accountBalanceSeries(account, entries);

    expect(values.first, -25000);
    expect(values.last, -25000);
  });

  test('批量月度余额序列与逐账户计算逐元素一致', () async {
    final now = DateTime.now();
    Account account(String id, int initial) => Account(
      id: id,
      bookId: 'default',
      name: id,
      type: AccountType.cash,
      groupId: null,
      initialBalance: initial,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final a = account('acc-batch-a', 10000);
    final b = account('acc-batch-b', -5000);
    final entries = <LedgerEntry>[
      // 往年流水进基线。
      LedgerEntry(
        id: 'prior-year',
        bookId: 'default',
        type: EntryType.expense,
        amount: 30000,
        categoryId: 'dining',
        accountId: a.id,
        note: '',
        occurredAt: DateTime(now.year - 1, 6, 1),
      ),
      // 今年某月的增量。
      LedgerEntry(
        id: 'this-year',
        bookId: 'default',
        type: EntryType.expense,
        amount: 4000,
        categoryId: 'dining',
        accountId: a.id,
        note: '',
        occurredAt: DateTime(now.year, 1, 15),
      ),
      // 两端都受影响的转账。
      LedgerEntry(
        id: 'transfer',
        bookId: 'default',
        type: EntryType.transfer,
        amount: 2500,
        categoryId: 'transfer',
        accountId: a.id,
        toAccountId: b.id,
        accountAmount: 2500,
        toAccountAmount: 2500,
        note: '',
        occurredAt: DateTime(now.year, 2, 3),
      ),
      // 待到账退款不影响余额。
      LedgerEntry(
        id: 'pending-refund',
        bookId: 'default',
        type: EntryType.refund,
        amount: 1000,
        categoryId: 'dining',
        accountId: a.id,
        accountAmount: 1000,
        note: '',
        occurredAt: DateTime(now.year, 3, 1),
      ),
    ];

    final batch = accountMonthlyBalanceSeriesBatch(<Account>[a, b], entries);

    expect(batch.keys, <String>[a.id, b.id]);
    // 字面期望：a 基线 100-300=-200，1 月 -40 → -240，2 月转出 -25 → -265，
    // 3 月待到账退款不计入；b 基线 -50，2 月转入 +25 → -25。
    expect(batch[a.id], <int>[
      -24000,
      -26500,
      -26500,
      -26500,
      -26500,
      -26500,
      -26500,
      -26500,
      -26500,
      -26500,
      -26500,
      -26500,
    ]);
    expect(batch[b.id], <int>[
      -5000,
      -2500,
      -2500,
      -2500,
      -2500,
      -2500,
      -2500,
      -2500,
      -2500,
      -2500,
      -2500,
      -2500,
    ]);
    for (final account in <Account>[a, b]) {
      expect(
        batch[account.id],
        accountMonthlyBalanceSeries(account, entries),
        reason: '${account.id} 的批量结果必须与逐账户结果一致',
      );
    }
  });

  test('转出=转入的同账户转账按净额计入（手续费由该账户承担）', () async {
    final now = DateTime.now();
    final account = Account(
      id: 'acc-self-transfer',
      bookId: 'default',
      name: '同账户',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 0,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final entries = <LedgerEntry>[
      LedgerEntry(
        id: 'self-transfer',
        bookId: 'default',
        type: EntryType.transfer,
        amount: 10000,
        categoryId: 'transfer',
        accountId: account.id,
        toAccountId: account.id,
        accountAmount: 10000,
        toAccountAmount: 10000,
        fee: 200,
        note: '',
        occurredAt: DateTime(now.year, 1, 5),
      ),
    ];

    final batch = accountMonthlyBalanceSeriesBatch(<Account>[account], entries);

    // -100（转出）- 2（手续费）+ 100（转入）= -2，两端不能被重复计入两次。
    expect(batch[account.id]!.first, -200);
    expect(
      batch[account.id],
      accountMonthlyBalanceSeries(account, entries),
      reason: '同一账户的转账去重后必须与逐账户结果一致',
    );
  });

  test('bookkeeping duration switches to years after one year', () async {
    final l10n = AppLocalizationsZh();
    expect(bookkeepingDurationStat(l10n, 20), ('20', '记账天数'));
    expect(bookkeepingDurationStat(l10n, 365), ('365', '记账天数'));
    expect(bookkeepingDurationStat(l10n, 438), ('1.2', '记账年数'));
    expect(bookkeepingDurationStat(l10n, 730), ('2', '记账年数'));
  });

  test('cropper pan shift maps offset=±1 exactly to the image edge', () async {
    // 200x100 横图放进 100x100 取景框：cover 缩放为 1，
    // zoom=1 时可视区为源图中央 100x100，
    // 水平最大平移 = (200-100)/2 = 50 显示像素，垂直无可平移空间。
    const source = Size(200, 100);
    const box = Size(100, 100);

    final atZoom1 = cropperPanShift(sourceSize: source, boxSize: box, zoom: 1);
    expect(atZoom1.dx, closeTo(50, 0.001));
    expect(atZoom1.dy, closeTo(0, 0.001));

    // zoom=2 时可视区 50x50（源像素），显示比例变为 2：
    // 水平 (200-50)/2=75 源像素 × 2 = 150；垂直 (100-50)/2=25 × 2 = 50。
    // 该映射与实际裁剪(cropImageDataUrl)一致：offset=±1 恰好把裁剪窗口
    // 推到图片边缘，预览不会露出图片外的区域。
    final atZoom2 = cropperPanShift(sourceSize: source, boxSize: box, zoom: 2);
    expect(atZoom2.dx, closeTo(150, 0.001));
    expect(atZoom2.dy, closeTo(50, 0.001));

    // 竖图：只有垂直方向可平移。
    final tall = cropperPanShift(
      sourceSize: const Size(100, 300),
      boxSize: box,
      zoom: 1,
    );
    expect(tall.dx, closeTo(0, 0.001));
    expect(tall.dy, closeTo(100, 0.001));

    // 尺寸未知/非法时不平移。
    expect(
      cropperPanShift(sourceSize: Size.zero, boxSize: box, zoom: 1),
      Offset.zero,
    );
  });

  test('formatAmount respects the global fraction-style preference', () {
    addTearDown(
      () => amount_format.currencyFractionStyle = CurrencyFractionStyle.compact,
    );

    // 默认：去掉多余尾随零。
    amount_format.currencyFractionStyle = CurrencyFractionStyle.compact;
    expect(formatAmount(1200), '12');
    expect(formatAmount(1250), '12.5');
    expect(formatAmount(1234), '12.34');
    expect(formatAmount(0), '0');

    // 标准精度。
    amount_format.currencyFractionStyle = CurrencyFractionStyle.standard;
    expect(formatAmount(1200), '12.00');
    expect(formatAmount(1250), '12.50');
    expect(formatAmount(1234), '12.34');
    expect(formatAmount(0), '0.00');
    // 派生格式化同步生效。
    // 支出与收入同为「只给绝对值」，方向由标签 / 类型色 / 图表序列表达；
    // 需要符号的地方用 formatSignedAmount 或 formatAmount（负数自带 `-`）。
    expect(formatExpenseAmount(1200), '12.00');
    expect(formatExpenseAmount(-1200), '12.00');
    expect(formatExpenseAmount(0), '0');
    expect(formatIncomeAmount(1250), '12.50');
    expect(formatSignedAmount(1200), '+12.00');
    expect(formatSignedAmount(-1200), '-12.00');
  });

  test('cardLast4Of 取完整卡号末四位数字', () {
    expect(cardLast4Of('6222 0000 0000 1234'), '1234');
    expect(cardLast4Of('621226123456'), '3456');
    expect(cardLast4Of('12'), '12');
    expect(cardLast4Of(''), '');
    expect(cardLast4Of('卡号1234'), '1234');
  });

  test('Account 序列化保留完整卡号/信用额度/跟随开关', () {
    Account build(bool follows) => Account(
      id: 'a',
      bookId: 'default',
      name: '信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: -10000,
      iconCode: 'credit',
      note: '',
      includeInAssets: true,
      hidden: false,
      cardLast4: '9999',
      cardNumber: '6222000000001234',
      cardLast4Follows: follows,
      creditLimit: 500000,
    );
    // 关掉跟随（手填后四位 9999≠末四位）——往返后开关态保留、不被反推成打开。
    final off = Account.fromJson(build(false).toJson());
    expect(off.cardLast4Follows, isFalse);
    expect(off.cardLast4, '9999');
    expect(off.cardNumber, '6222000000001234');
    expect(off.creditLimit, 500000);
    // 打开跟随同样保留。
    expect(Account.fromJson(build(true).toJson()).cardLast4Follows, isTrue);
    // 旧备份缺该字段 → 默认 false（保留其手填后四位、不冲空）。
    final legacy = Map<String, Object?>.from(build(true).toJson())
      ..remove('cardLast4Follows');
    expect(Account.fromJson(legacy).cardLast4Follows, isFalse);
  });

  test('信用额度：已用与可用', () {
    // 欠款 = 负余额绝对值。
    expect(usedCredit(-3200), 3200);
    // 余额为正（存入/超额还款）时已用为 0。
    expect(usedCredit(500), 0);
    // 可用 = 额度 − 已用。
    expect(availableCredit(5000, -3200), 1800);
    expect(availableCredit(5000, 0), 5000);
    // 未设额度返回 null。
    expect(availableCredit(null, -3200), isNull);
  });

  test('账单周期：下一账单日与当前周期窗口', () {
    // 今天在账单日之前 → 下一账单日为本月账单日。
    final before = nextStatementDate(20, DateTime(2026, 7, 10));
    expect(before, DateTime(2026, 7, 20));
    // 今天已过本月账单日 → 顺延到下月。
    final after = nextStatementDate(5, DateTime(2026, 7, 10));
    expect(after, DateTime(2026, 8, 5));
    // 当前周期：上一账单日次日 至 下一账单日当天。
    final cycle = currentBillingCycle(5, DateTime(2026, 7, 10));
    expect(cycle.start, DateTime(2026, 7, 6));
    expect(cycle.end, DateTime(2026, 8, 5));
  });

  test('本期账单：只统计周期内本账户支出净额，退款冲抵、还款不计', () {
    LedgerEntry expense(String id, int amount, DateTime at, {int refund = 0}) {
      return LedgerEntry(
        id: id,
        bookId: 'default',
        type: EntryType.expense,
        amount: amount,
        categoryId: 'c',
        accountId: 'card',
        note: '',
        occurredAt: at,
        refundedAmount: refund,
      );
    }

    final cycle = currentBillingCycle(5, DateTime(2026, 7, 10));
    final entries = <LedgerEntry>[
      expense('a', 10000, DateTime(2026, 7, 8)), // 周期内
      expense('b', 20000, DateTime(2026, 7, 8), refund: 5000), // 周期内，净额 150
      expense('c', 99900, DateTime(2026, 6, 30)), // 周期外（上个周期）
      // 还款：转账进本卡，不计入支出。
      LedgerEntry(
        id: 'r',
        bookId: 'default',
        type: EntryType.transfer,
        amount: 50000,
        categoryId: '',
        accountId: 'bank',
        toAccountId: 'card',
        note: '',
        occurredAt: DateTime(2026, 7, 9),
      ),
    ];
    expect(billingCycleExpense(entries, 'card', cycle), 25000);
  });

  test('本期账单按账户币种汇总，不把本位币金额标成美元', () {
    final cycle = currentBillingCycle(5, DateTime(2026, 7, 10));
    final entries = <LedgerEntry>[
      LedgerEntry(
        id: 'usd-expense',
        bookId: 'default',
        type: EntryType.expense,
        amount: 1000,
        currencyCode: 'USD',
        accountAmount: 1000,
        baseAmount: 7200,
        refundedBaseAmount: 2880,
        categoryId: 'c',
        accountId: 'card',
        note: '',
        occurredAt: DateTime(2026, 7, 8),
      ),
      LedgerEntry(
        id: 'usd-refund',
        bookId: 'default',
        type: EntryType.refund,
        amount: 400,
        currencyCode: 'USD',
        accountAmount: 400,
        baseAmount: 2880,
        categoryId: 'c',
        accountId: 'card',
        note: '',
        occurredAt: DateTime(2026, 7, 9),
        settledAt: DateTime(2026, 7, 9),
        refundOf: 'usd-expense',
      ),
    ];

    expect(
      billingCycleExpenseInAccountCurrency(entries, 'card', cycle, 'USD'),
      600,
    );
    // 账本口径仍是冻结的本位币净额。
    expect(billingCycleExpense(entries, 'card', cycle), 4320);
  });
}
