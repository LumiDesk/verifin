import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/ai/ai_ledger_snapshot.dart';
import 'package:verifin/app/ai/ai_query_tool.dart';
import 'package:verifin/app/ai/ai_tool_schema.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/l10n/app_localizations.dart';

LedgerEntry _e({
  required String id,
  EntryType type = EntryType.expense,
  int amount = 10000,
  String categoryId = 'food',
  String note = '',
  List<String> tagIds = const <String>[],
  DateTime? at,
}) {
  return LedgerEntry(
    id: id,
    bookId: 'b',
    type: type,
    amount: amount,
    categoryId: categoryId,
    accountId: 'acc',
    note: note,
    occurredAt: at ?? DateTime(2026, 6, 15),
    tagIds: tagIds,
  );
}

AiToolContext _ctx(
  List<LedgerEntry> entries, {
  List<Category> categories = const <Category>[],
  List<Tag> tags = const <Tag>[],
  List<Account> accounts = const <Account>[],
  List<ExchangeRate> exchangeRates = const <ExchangeRate>[],
  DateTime? now,
  String baseCurrencyCode = 'CNY',
  int Function(Account account)? balanceOf,
  MoneyCodeDisplay currencyDisplay = MoneyCodeDisplay.code,
  AiBudgetSnapshot? budget,
}) {
  return AiToolContext(
    ledger: AiLedgerSnapshot.forTesting(
      bookId: 'b',
      baseCurrencyCode: baseCurrencyCode,
      entries: entries,
      accounts: accounts,
      categories: categories,
      tags: tags,
      exchangeRates: exchangeRates,
      balanceOf: balanceOf ?? (_) => 0,
      budget: budget,
    ),
    now: now ?? DateTime(2026, 6, 20),
    l10n: lookupAppLocalizations(const Locale('zh')),
    currencyDisplay: currencyDisplay,
  );
}

Category _cat(String id, String label) => Category(
  bookId: 'b',
  id: id,
  label: label,
  type: EntryType.expense,
  iconCode: 'food',
);

Account _account({
  required String id,
  required String name,
  String currencyCode = 'CNY',
}) => Account(
  id: id,
  bookId: 'b',
  name: name,
  type: AccountType.cash,
  groupId: null,
  initialBalance: 0,
  iconCode: 'cash',
  note: '',
  includeInAssets: true,
  hidden: false,
  currencyCode: currencyCode,
);

AiQueryTool _tool(String name) =>
    buildAiQueryTools().firstWhere((t) => t.name == name);

void main() {
  test('注册表工具名唯一且非空', () {
    final tools = buildAiQueryTools();
    final names = tools.map((t) => t.name).toList();
    expect(names.toSet().length, names.length, reason: '工具名不应重复');
    for (final t in tools) {
      expect(t.name.trim(), isNotEmpty);
      expect(t.description.trim(), isNotEmpty);
      expect(t.description, isNot(contains('可点击')));
      // 无参工具（账户一览 / 净资产 / 信用卡账单）的参数说明本来就为空。
      if (t.schema.properties.isNotEmpty) {
        expect(t.schema.promptDescription, isNotEmpty);
      }
    }
  });

  test('typed schema generates native definitions and validates arguments', () {
    final tool = _tool('queryTransactions');
    final definition = tool.toNativeDefinition();
    final function = definition['function']! as Map<String, Object?>;
    final parameters = function['parameters']! as Map<String, Object?>;
    final properties = parameters['properties']! as Map<String, Object?>;

    expect(definition['type'], 'function');
    expect(function['name'], 'queryTransactions');
    expect(parameters['type'], 'object');
    expect(parameters['additionalProperties'], isFalse);
    expect(properties.keys, containsAll(<String>['range', 'start', 'end']));
    final valid = tool.schema.validateArguments(<String, Object?>{
      'range': 'thisMonth',
      'limit': '20',
    });
    expect(valid.isValid, isTrue);
    expect(valid.normalizedArguments['limit'], 20);
    final invalid = tool.schema.validateArguments(<String, Object?>{
      'range': 'not-a-range',
      'unknown': true,
    });
    expect(invalid.issues, hasLength(2));
    expect(
      invalid.issues.map((issue) => issue.field),
      containsAll(['range', 'unknown']),
    );
  });

  test('prompt schema keeps enum, range and required constraints', () {
    final tool = _tool('categoryRanking');
    expect(tool.schema.promptDescription, contains('expense/income'));
    expect(tool.schema.promptDescription, contains('integer'));
    expect(tool.schema.promptDescription, contains('最小 1'));

    const schema = AiToolSchema(
      properties: <String, AiToolParameter>{
        'type': AiToolParameter(
          type: AiToolParameterType.string,
          description: '类型',
          enumValues: <Object>['expense', 'income'],
        ),
      },
      required: <String>{'type'},
    );
    final validation = schema.validateArguments(const <String, Object?>{});
    expect(validation.isValid, isFalse);
    expect(validation.issues.single.field, 'type');
    expect(schema.promptDescription, contains('必填：type'));
  });

  test('summary 汇总当月收支净额', () {
    final ctx = _ctx(<LedgerEntry>[
      _e(id: 'x', type: EntryType.expense, amount: 30000),
      _e(id: 'i', type: EntryType.income, amount: 100000),
      _e(
        id: 'old',
        type: EntryType.expense,
        amount: 99900,
        at: DateTime(2026, 5, 1),
      ),
    ]);
    final r = _tool(
      'summary',
    ).run(ctx, <String, Object?>{'range': 'thisMonth'});
    final d = r.display as AiStatDisplay;
    expect(d.items.firstWhere((i) => i.label == '支出').value, 30000);
    expect(d.items.firstWhere((i) => i.label == '收入').value, 100000);
    expect(d.items.firstWhere((i) => i.label == '净额').value, 70000);
  });

  test('categoryRanking 按顶级分类降序、支持 limit', () {
    final ctx = _ctx(
      <LedgerEntry>[
        _e(id: 'a', amount: 10000, categoryId: 'food'),
        _e(id: 'b', amount: 40000, categoryId: 'travel'),
        _e(id: 'c', amount: 5000, categoryId: 'fun'),
      ],
      categories: <Category>[
        _cat('food', '餐饮'),
        _cat('travel', '出行'),
        _cat('fun', '娱乐'),
      ],
    );
    final r = _tool(
      'categoryRanking',
    ).run(ctx, <String, Object?>{'range': 'thisMonth', 'limit': 2});
    final d = r.display as AiRankingDisplay;
    expect(d.rows.length, 2);
    expect(d.rows.first.label, '出行');
    expect(d.rows.first.amount, 40000);
  });

  test('largestTransactions 取最大若干笔并返回 entryIds', () {
    final ctx = _ctx(<LedgerEntry>[
      _e(id: 'small', amount: 3000),
      _e(id: 'big', amount: 90000),
      _e(id: 'mid', amount: 30000),
    ]);
    final r = _tool(
      'largestTransactions',
    ).run(ctx, <String, Object?>{'range': 'all', 'limit': 2});
    final d = r.display as AiTransactionsDisplay;
    expect(d.entryIds, <String>['big', 'mid']);
  });

  test('queryTransactions 按关键词与金额筛选', () {
    final ctx = _ctx(<LedgerEntry>[
      _e(id: 'a', amount: 20000, note: '星巴克咖啡'),
      _e(id: 'b', amount: 2000, note: '星巴克咖啡'),
      _e(id: 'c', amount: 20000, note: '午饭'),
    ]);
    final r = _tool('queryTransactions').run(ctx, <String, Object?>{
      'range': 'all',
      'keyword': '星巴克',
      'minAmount': 50,
    });
    final d = r.display as AiTransactionsDisplay;
    expect(d.entryIds, <String>['a']);
  });

  test('queryTransactions 不指定类型时排除退款', () {
    final ctx = _ctx(<LedgerEntry>[
      _e(id: 'expense', amount: 10000),
      _e(id: 'income', type: EntryType.income, amount: 20000),
      _e(id: 'refund', type: EntryType.refund, amount: 5000),
    ]);

    final result = _tool(
      'queryTransactions',
    ).run(ctx, const <String, Object?>{});
    final display = result.display! as AiTransactionsDisplay;

    expect(display.entryIds, containsAll(<String>['expense', 'income']));
    expect(display.entryIds, isNot(contains('refund')));
  });

  test('queryTransactions 转账摘要展示两端金额而不是本位币 0', () {
    const cny = Account(
      id: 'cny',
      bookId: 'b',
      name: '人民币',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 0,
      iconCode: 'cash',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    const usd = Account(
      id: 'usd',
      bookId: 'b',
      name: '美元',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 0,
      iconCode: 'cash',
      note: '',
      includeInAssets: true,
      hidden: false,
      currencyCode: 'USD',
    );
    final transfer = LedgerEntry(
      id: 'transfer',
      bookId: 'b',
      type: EntryType.transfer,
      amount: 72000,
      currencyCode: 'CNY',
      accountAmount: 72000,
      toAccountAmount: 10000,
      baseAmount: 0,
      categoryId: 'transfer_out',
      accountId: cny.id,
      toAccountId: usd.id,
      note: '换汇',
      occurredAt: DateTime(2026, 6, 15),
    );
    final result = _tool('queryTransactions').run(
      _ctx(<LedgerEntry>[transfer], accounts: const <Account>[cny, usd]),
      <String, Object?>{'range': 'all', 'type': 'transfer'},
    );

    expect(result.summary, contains('CNY 720'));
    expect(result.summary, contains('USD 100'));
    expect(result.summary, isNot(contains('CNY 0')));
  });

  test('trend 按时间窗返回趋势序列', () {
    final ctx = _ctx(<LedgerEntry>[
      _e(id: 'a', amount: 10000, at: DateTime(2026, 6, 3)),
      _e(id: 'b', amount: 5000, at: DateTime(2026, 6, 10)),
    ]);
    final result = _tool(
      'trend',
    ).run(ctx, <String, Object?>{'range': 'thisMonth', 'type': 'expense'});
    final display = result.display! as AiTrendDisplay;
    expect(display.values.fold<int>(0, (sum, value) => sum + value), 15000);
    expect(result.summary, contains('150'));
  });

  test('compare 给出环比与同比', () {
    final ctx = _ctx(<LedgerEntry>[
      _e(id: 'a', amount: 20000, at: DateTime(2026, 6, 3)),
      _e(id: 'b', amount: 10000, at: DateTime(2026, 5, 3)),
    ]);
    final result = _tool(
      'compare',
    ).run(ctx, <String, Object?>{'month': '2026-06'});
    final display = result.display! as AiStatDisplay;
    expect(display.items.first.value, 20000);
    expect(result.summary, contains('+100.0%'));
  });

  test('accountsOverview 列出账户与余额', () {
    final ctx = _ctx(
      const <LedgerEntry>[],
      accounts: <Account>[_account(id: 'a1', name: '现金')],
      balanceOf: (_) => 12350,
    );
    final result = _tool(
      'accountsOverview',
    ).run(ctx, const <String, Object?>{});
    final display = result.display! as AiTableDisplay;
    expect(display.rows.single.first, '现金');
    expect(display.rows.single[1], 'CNY');
    expect(display.rows.single[2], contains('123.5'));
  });

  test('单币种隐藏单位时账户表去掉币种列，摘要也不写币种代码', () {
    final ctx = _ctx(
      const <LedgerEntry>[],
      accounts: <Account>[_account(id: 'a1', name: '现金')],
      balanceOf: (_) => 12350,
      currencyDisplay: MoneyCodeDisplay.none,
    );
    final result = _tool(
      'accountsOverview',
    ).run(ctx, const <String, Object?>{});
    final display = result.display! as AiTableDisplay;
    // 币种列整列去掉，余额列顺位前移。
    expect(display.headers, <String>['账户', '余额']);
    expect(display.rows.single, <String>['现金', '123.5']);
    // 摘要句要跟界面上的金额同口径，否则模型会照着写出「合计 CNY …」。
    expect(result.summary, isNot(contains('CNY')));
  });

  test('单币种隐藏单位时同币种转账只报一次金额', () {
    const from = Account(
      id: 'a',
      bookId: 'b',
      name: '招行',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 0,
      iconCode: 'cash',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    const to = Account(
      id: 'b2',
      bookId: 'b',
      name: '现金',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 0,
      iconCode: 'cash',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final transfer = LedgerEntry(
      id: 'transfer',
      bookId: 'b',
      type: EntryType.transfer,
      amount: 10000,
      currencyCode: 'CNY',
      accountAmount: 10000,
      toAccountAmount: 10000,
      baseAmount: 0,
      categoryId: 'transfer_out',
      accountId: from.id,
      toAccountId: to.id,
      note: '',
      occurredAt: DateTime(2026, 6, 15),
    );
    final result = _tool('queryTransactions').run(
      _ctx(<LedgerEntry>[transfer], accounts: const <Account>[from, to]),
      <String, Object?>{'range': 'all', 'type': 'transfer'},
    );

    // 两端同币种，报「100 → 100」是重复信息。
    expect(result.summary, isNot(contains('→')));
    expect(result.summary, contains('100'));
  });

  test('netWorth 缺汇率时不给部分和', () {
    final ctx = _ctx(
      const <LedgerEntry>[],
      accounts: <Account>[
        _account(id: 'a1', name: '美元账户', currencyCode: 'USD'),
      ],
      balanceOf: (_) => 10000,
    );
    final result = _tool('netWorth').run(ctx, const <String, Object?>{});
    expect(result.display, isNull);
    expect(result.summary, contains('缺少汇率'));
  });

  test('creditCardBill 汇总欠款、可用额度与本期账单', () {
    final card = Account(
      id: 'acc',
      bookId: 'b',
      name: '信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: 0,
      iconCode: 'bank',
      note: '',
      includeInAssets: true,
      hidden: false,
      creditLimit: 1000000,
      statementDay: 5,
      dueDay: 20,
    );
    final ctx = _ctx(
      <LedgerEntry>[_e(id: 'c', amount: 30000, at: DateTime(2026, 6, 6))],
      accounts: <Account>[card],
      balanceOf: (_) => -30000,
    );
    final result = _tool('creditCardBill').run(ctx, const <String, Object?>{});
    final display = result.display! as AiTableDisplay;
    expect(display.rows.single.first, '信用卡');
    expect(result.summary, contains('300'));
  });

  test('单币种隐藏单位时信用卡摘要不带币种代码', () {
    final card = Account(
      id: 'acc',
      bookId: 'b',
      name: '信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: 0,
      iconCode: 'bank',
      note: '',
      includeInAssets: true,
      hidden: false,
      creditLimit: 10000,
      statementDay: 5,
      dueDay: 20,
    );
    final ctx = _ctx(
      <LedgerEntry>[_e(id: 'c', amount: 30000, at: DateTime(2026, 6, 6))],
      accounts: <Account>[card],
      balanceOf: (_) => -30000,
      currencyDisplay: MoneyCodeDisplay.none,
    );
    final result = _tool('creditCardBill').run(ctx, const <String, Object?>{});
    // 卡片表格本来就没有币种列，摘要句是这张卡唯一的币种来源；隐藏单位时它也不能写代码。
    expect(result.summary, isNot(contains('CNY')));
    expect(result.summary, contains('300'));
  });

  test('信用卡摘要跟随 symbol 单位样式', () {
    const card = Account(
      id: 'acc',
      bookId: 'b',
      name: '信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: 0,
      iconCode: 'bank',
      note: '',
      includeInAssets: true,
      hidden: false,
      creditLimit: 1000000,
    );
    final ctx = _ctx(
      <LedgerEntry>[_e(id: 'c', amount: 30000, at: DateTime(2026, 6, 6))],
      accounts: const <Account>[card],
      balanceOf: (_) => -30000,
      currencyDisplay: MoneyCodeDisplay.symbol,
    );
    final result = _tool('creditCardBill').run(ctx, const <String, Object?>{});
    expect(result.summary, contains('¥'));
    expect(result.summary, isNot(contains('CNY')));
  });

  test('多币种信用卡表格保留币种列，避免金额无法辨认', () {
    final cny = Account(
      id: 'cny-card',
      bookId: 'b',
      name: '人民币卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: 0,
      iconCode: 'bank',
      note: '',
      includeInAssets: true,
      hidden: false,
      currencyCode: 'CNY',
      creditLimit: 1000000,
    );
    final usd = cny.copyWith(id: 'usd-card', name: '美元卡', currencyCode: 'USD');
    final result = _tool('creditCardBill').run(
      _ctx(
        const <LedgerEntry>[],
        accounts: <Account>[cny, usd],
        balanceOf: (account) => account.id == usd.id ? -20000 : -10000,
      ),
      const <String, Object?>{},
    );
    final display = result.display! as AiTableDisplay;
    expect(display.headers, <String>['账户', '币种', '当前欠款', '可用额度', '本期账单']);
    expect(
      display.rows.map((row) => row[1]),
      containsAll(<String>['CNY', 'USD']),
    );
  });

  test('budgetStatus 汇总预算执行并列出需要关注的分类', () {
    final ctx = _ctx(
      <LedgerEntry>[_e(id: 'a', amount: 90000, at: DateTime(2026, 6, 3))],
      categories: <Category>[_cat('food', '餐饮')],
      budget: AiBudgetSnapshot(
        cycleStartDay: 1,
        monthlyBudgetByMonth: const <String, int>{},
        defaultMonthlyBudget: 100000,
        categoryBudgetByMonthAndCategory: const <String, int>{},
        defaultCategoryBudgetByCategory: const <String, int>{'food': 50000},
      ),
    );
    final result = _tool('budgetStatus').run(ctx, const <String, Object?>{});
    final display = result.display! as AiStatDisplay;
    expect(display.items.firstWhere((i) => i.label == '预算').value, 100000);
    expect(display.items.firstWhere((i) => i.label == '已花').value, 90000);
    expect(result.summary, contains('需要关注'));
  });

  test('缺省 / 非法参数优雅降级不抛异常', () {
    final ctx = _ctx(<LedgerEntry>[_e(id: 'a', amount: 10000)]);
    for (final tool in buildAiQueryTools()) {
      expect(
        () =>
            tool.run(ctx, <String, Object?>{'range': 'nonsense', 'limit': 'x'}),
        returnsNormally,
        reason: '${tool.name} 应对非法参数降级',
      );
    }
  });
}
