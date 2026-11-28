import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/amount_format.dart';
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
}
