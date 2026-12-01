import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/amount_format.dart';
import 'package:verifin/app/ledger_math.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/series_math.dart';
import 'package:verifin/l10n/app_localizations.dart';

Account _account(String id, {int initial = 0}) => Account(
  id: id,
  bookId: 'b',
  name: id,
  type: AccountType.cash,
  groupId: null,
  initialBalance: initial,
  iconCode: 'cash',
  note: '',
  includeInAssets: true,
  hidden: false,
);

LedgerEntry _expense(String id, int amount, String accountId, DateTime at) =>
    LedgerEntry(
      id: id,
      bookId: 'b',
      type: EntryType.expense,
      amount: amount,
      categoryId: 'food',
      accountId: accountId,
      note: '',
      occurredAt: at,
    );

void main() {
  LedgerEntry incomeEntry(
    String id,
    int amount,
    String accountId,
    DateTime at,
  ) => LedgerEntry(
    id: id,
    bookId: 'b',
    type: EntryType.income,
    amount: amount,
    categoryId: 'salary',
    accountId: accountId,
    note: '',
    occurredAt: at,
  );

  LedgerEntry transferEntry(
    String id,
    int amount,
    String accountId,
    String toAccountId,
    DateTime at, {
    int fee = 0,
  }) => LedgerEntry(
    id: id,
    bookId: 'b',
    type: EntryType.transfer,
    amount: amount,
    categoryId: 'transfer',
    accountId: accountId,
    toAccountId: toAccountId,
    note: '',
    occurredAt: at,
    fee: fee,
  );

  LedgerEntry refundEntry(
    String id,
    int amount,
    String accountId,
    DateTime at, {
    DateTime? settledAt,
  }) => LedgerEntry(
    id: id,
    bookId: 'b',
    type: EntryType.refund,
    amount: amount,
    categoryId: 'food',
    accountId: accountId,
    note: '',
    occurredAt: at,
    refundOf: 'original',
    settledAt: settledAt,
  );

  test('逐笔结余按生效日累加，包含账户初始余额', () {
    final balances = accountBalanceAfterEntry(
      accounts: <Account>[_account('cash', initial: 100000)],
      entries: <LedgerEntry>[
        _expense('b', 4000, 'cash', DateTime(2026, 6, 2)),
        _expense('a', 3000, 'cash', DateTime(2026, 6, 1)),
      ],
    );

    expect(balances['a'], 97000);
    expect(balances['b'], 93000, reason: '按时间顺序累计，而不是按传入顺序');
  });

  test('转账同时更新两端账户，手续费由转出账户承担', () {
    final transfer = LedgerEntry(
      id: 't',
      bookId: 'b',
      type: EntryType.transfer,
      amount: 20000,
      categoryId: 'transfer_out',
      accountId: 'a',
      toAccountId: 'b',
      note: '',
      occurredAt: DateTime(2026, 6, 3),
      fee: 200,
    );
    final balances = accountBalanceAfterEntry(
      accounts: <Account>[
        _account('a', initial: 100000),
        _account('b', initial: 0),
      ],
      entries: <LedgerEntry>[transfer],
    );

    expect(balances['t'], 79800, reason: '转出账户扣 200 本金 + 2 手续费');
  });

  test('同账户转账的逐笔结余只算一次（净额为 −手续费）', () {
    final transfer = LedgerEntry(
      id: 'self',
      bookId: 'b',
      type: EntryType.transfer,
      amount: 10000,
      categoryId: 'transfer_out',
      accountId: 'cash',
      toAccountId: 'cash',
      note: '',
      occurredAt: DateTime(2026, 6, 3),
      fee: 200,
    );
    final balances = accountBalanceAfterEntry(
      accounts: <Account>[_account('cash', initial: 100000)],
      entries: <LedgerEntry>[transfer],
    );

    // 转出 −10000 − 200 手续费 + 转入 +10000 = −200；不能把合并后的两端 delta 再加一遍。
    expect(balances['self'], 99800);
  });

  test('无账户的交易不产生逐笔结余', () {
    final balances = accountBalanceAfterEntry(
      accounts: <Account>[_account('cash', initial: 0)],
      entries: <LedgerEntry>[_expense('n', 1000, '', DateTime(2026, 6, 4))],
    );

    expect(balances.containsKey('n'), isFalse);
  });

  test('退款只在到账后计入到账账户', () {
    final refund = LedgerEntry(
      id: 'r',
      bookId: 'b',
      type: EntryType.refund,
      amount: 5000,
      categoryId: 'food',
      accountId: 'cash',
      note: '',
      occurredAt: DateTime(2026, 6, 1),
      settledAt: DateTime(2026, 6, 5),
      refundOf: 'e',
    );
    final balances = accountBalanceAfterEntry(
      accounts: <Account>[_account('cash', initial: 0)],
      entries: <LedgerEntry>[refund],
    );

    expect(balances['r'], 5000);
  });

  group('earliestEntryDate', () {
    test('空账本没有下界，否则取最早一笔的发生时间', () {
      expect(earliestEntryDate(<LedgerEntry>[]), isNull);
      final entries = <LedgerEntry>[
        _expense('later', 1000, 'cash', DateTime(2026, 5, 3)),
        _expense('earliest', 1000, 'cash', DateTime(2024, 12, 31, 23, 40)),
      ];
      expect(earliestEntryDate(entries), DateTime(2024, 12, 31, 23, 40));
    });
  });

  group('余额纵轴刻度', () {
    test('同一根轴的三个刻度同档：千位以上统一取整，0 只显示 0', () async {
      // 保留固定小数位的金额偏好会暴露混排问题：旧实现把最小值按整数、0 按
      // 两位小数输出，轴上同时出现「-1682」和「0.00」。
      final previous = currencyFractionStyle;
      currencyFractionStyle = CurrencyFractionStyle.standard;
      addTearDown(() => currencyFractionStyle = previous);

      final l10n = await AppLocalizations.delegate.load(const Locale('zh'));
      expect(
        balanceAxisLabels(const <int>[0, -336300], l10n, currencyCode: 'CNY'),
        <String>['-3363', '-1682', '0'],
      );
      expect(
        balanceAxisLabels(const <int>[0, 58500], l10n, currencyCode: 'CNY'),
        <String>['0', '292.50', '585.00'],
      );
    });

    test('按账户币种判断零值和显示精度', () async {
      final previous = currencyFractionStyle;
      currencyFractionStyle = CurrencyFractionStyle.standard;
      addTearDown(() => currencyFractionStyle = previous);

      final l10n = await AppLocalizations.delegate.load(const Locale('zh'));
      final labels = balanceAxisLabels(
        const <int>[0, 2],
        l10n,
        currencyCode: 'KWD',
      );

      expect(labels, <String>['0', '0.001', '0.002']);
    });
  });

  group('窗口余额序列', () {
    final window = DateWindow(
      start: DateTime(2026, 6, 1),
      end: DateTime(2026, 6, 7),
    );

    test('日粒度：期初剔除窗口前流水，窗口内按天累计', () {
      final account = _account('cash', initial: 100000);
      final series = accountBalanceWindowSeries(
        account: account,
        entries: <LedgerEntry>[
          _expense('before', 10000, 'cash', DateTime(2026, 5, 30)),
          _expense('in-1', 20000, 'cash', DateTime(2026, 6, 3)),
          incomeEntry('in-2', 50000, 'cash', DateTime(2026, 6, 5)),
          _expense('after', 30000, 'cash', DateTime(2026, 6, 10)),
        ],
        window: window,
        monthly: false,
      );
      expect(series.openingBalance, 90000);
      expect(series.values, <int>[
        90000,
        90000,
        70000,
        70000,
        120000,
        120000,
        120000,
      ]);
      expect(series.closingBalance, 120000);
      expect(series.bucketEnds.first, DateTime(2026, 6, 1));
      expect(series.bucketEnds.last, DateTime(2026, 6, 7));
      expect(series.monthly, isFalse);
    });

    test('转账两端与手续费都按账户净额计入', () {
      final account = _account('cash', initial: 100000);
      final series = accountBalanceWindowSeries(
        account: account,
        entries: <LedgerEntry>[
          transferEntry(
            'out',
            10000,
            'cash',
            'bank',
            DateTime(2026, 6, 2),
            fee: 500,
          ),
          transferEntry('in', 20000, 'bank', 'cash', DateTime(2026, 6, 4)),
        ],
        window: window,
        monthly: false,
      );
      expect(series.openingBalance, 100000);
      expect(series.values[1], 89500);
      expect(series.values[3], 109500);
      expect(series.closingBalance, 109500);
    });

    test('已到账退款按到账日计入，待到账不影响余额', () {
      final account = _account('cash', initial: 100000);
      final series = accountBalanceWindowSeries(
        account: account,
        entries: <LedgerEntry>[
          _expense('original', 30000, 'cash', DateTime(2026, 5, 1)),
          refundEntry(
            'settled',
            10000,
            'cash',
            DateTime(2026, 6, 2),
            settledAt: DateTime(2026, 6, 3),
          ),
          refundEntry('pending', 5000, 'cash', DateTime(2026, 6, 4)),
        ],
        window: window,
        monthly: false,
      );
      expect(series.openingBalance, 70000);
      expect(series.values[1], 70000);
      expect(series.values[2], 80000);
      expect(series.closingBalance, 80000);
    });

    test('月粒度按自然月末累计，最后一桶截到窗口末端', () {
      final account = _account('cash');
      final series = accountBalanceWindowSeries(
        account: account,
        entries: <LedgerEntry>[
          incomeEntry('jan', 100000, 'cash', DateTime(2026, 1, 10)),
          _expense('mar', 40000, 'cash', DateTime(2026, 3, 5)),
          incomeEntry('dec', 60000, 'cash', DateTime(2026, 12, 20)),
        ],
        window: DateWindow(
          start: DateTime(2026, 1, 1),
          end: DateTime(2026, 12, 31),
        ),
        monthly: true,
      );
      expect(series.values.length, 12);
      expect(series.values[0], 100000);
      expect(series.values[1], 100000);
      expect(series.values[2], 60000);
      expect(series.values[11], 120000);
      expect(series.bucketEnds.first, DateTime(2026, 1, 31));
      expect(series.bucketEnds.last, DateTime(2026, 12, 31));
      expect(series.monthly, isTrue);
    });

    test('负余额不钳制', () {
      final account = _account('cash', initial: -100000);
      final series = accountBalanceWindowSeries(
        account: account,
        entries: <LedgerEntry>[
          _expense('credit', 50000, 'cash', DateTime(2026, 6, 3)),
        ],
        window: window,
        monthly: false,
      );
      expect(series.openingBalance, -100000);
      expect(series.values[0], -100000);
      expect(series.values[2], -150000);
      expect(series.closingBalance, -150000);
    });

    test('本月曲线与旧 accountBalanceSeries 结果一致', () {
      final now = DateTime.now();
      final account = _account('cash', initial: 50000);
      final entries = <LedgerEntry>[
        _expense('a', 10000, 'cash', DateTime(now.year, now.month, 2)),
        incomeEntry('b', 20000, 'cash', DateTime(now.year, now.month, 3)),
      ];
      expect(
        accountBalanceSeries(account, entries),
        accountBalanceWindowSeries(
          account: account,
          entries: entries,
          window: monthWindowFor(now),
          monthly: false,
        ).values,
      );
    });
  });

  group('月粒度横轴标签', () {
    test('单年 12 个月按间隔留空，首尾保留', () {
      expect(
        sparseMonthAxisLabels(<DateTime>[
          for (var month = 1; month <= 12; month += 1) DateTime(2026, month),
        ]),
        <String>['1', '', '3', '', '5', '', '7', '', '9', '', '11', '12'],
      );
    });

    test('跨年补两位年份', () {
      final months = <DateTime>[
        DateTime(2025, 12),
        for (var month = 1; month <= 12; month += 1) DateTime(2026, month),
        DateTime(2027, 1),
      ];
      expect(sparseMonthAxisLabels(months), <String>[
        '25.12',
        '',
        '26.2',
        '',
        '26.4',
        '',
        '26.6',
        '',
        '26.8',
        '',
        '26.10',
        '',
        '26.12',
        '27.1',
      ]);
    });

    test('空列表与短列表', () {
      expect(sparseMonthAxisLabels(const <DateTime>[]), isEmpty);
      expect(
        sparseMonthAxisLabels(<DateTime>[DateTime(2026, 1), DateTime(2026, 2)]),
        <String>['1', '2'],
      );
    });
  });
}
