import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/recurring.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/pages/home_page.dart';
import 'package:verifin/pages/recurring_page.dart';

import 'support/test_harness.dart';

RecurringRule _rule({
  required RecurringFrequency freq,
  required DateTime start,
  DateTime? next,
  bool active = true,
  EntryType type = EntryType.expense,
}) => RecurringRule(
  id: 'r1',
  bookId: defaultLedgerBookId,
  type: type,
  amount: 100,
  categoryId: 'dining',
  accountId: '',
  note: '房租',
  frequency: freq,
  startDate: start,
  nextRunDate: next ?? start,
  active: active,
);

void main() {
  useTestDatabases();

  testWidgets('首页显示等待汇率的周期规则并可进入处理页', (tester) async {
    final controller = await makeController();
    final now = DateTime.now();
    final bookId = controller.activeBook.id;
    controller.addAccount(
      Account(
        id: 'usd-cash',
        bookId: bookId,
        name: '美元现金',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 0,
        iconCode: 'cash',
        note: '',
        includeInAssets: true,
        hidden: false,
        currencyCode: 'USD',
      ),
    );
    await controller.saveRecurringRuleDraft(
      RecurringRule(
        id: 'usd-rule',
        bookId: bookId,
        type: EntryType.income,
        amount: 100,
        currencyCode: 'USD',
        accountAmount: 100,
        baseAmount: 720,
        ratePolicy: RecurringRatePolicy.latestAvailable,
        categoryId: 'salary',
        accountId: 'usd-cash',
        note: '美元工资',
        frequency: RecurringFrequency.monthly,
        startDate: now,
        nextRunDate: now,
      ),
      isNew: true,
    );
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(home: const Scaffold(body: HomePage())),
      ),
    );

    expect(find.text('1 条周期记账等待汇率'), findsOneWidget);
    expect(find.textContaining('缺少 USD'), findsOneWidget);
    await tester.tap(find.text('1 条周期记账等待汇率'));
    await tester.pumpAndSettle();
    expect(find.text('周期记账'), findsOneWidget);
  });

  test('advanceRecurring 各频率', () {
    expect(
      advanceRecurring(DateTime(2026, 1, 31), RecurringFrequency.daily),
      DateTime(2026, 2, 1),
    );
    expect(
      advanceRecurring(DateTime(2026, 1, 1), RecurringFrequency.weekly),
      DateTime(2026, 1, 8),
    );
    // 月推进遇短月收敛到最后一天。
    expect(
      advanceRecurring(DateTime(2026, 1, 31), RecurringFrequency.monthly),
      DateTime(2026, 2, 28),
    );
    expect(
      advanceRecurring(DateTime(2026, 3, 15), RecurringFrequency.yearly),
      DateTime(2027, 3, 15),
    );
  });

  test('dueDatesFor 补齐到今天，停用规则不产出', () {
    final rule = _rule(
      freq: RecurringFrequency.monthly,
      start: DateTime(2026, 4, 10),
    );
    final due = dueDatesFor(rule, DateTime(2026, 7, 15));
    expect(due, <DateTime>[
      DateTime(2026, 4, 10),
      DateTime(2026, 5, 10),
      DateTime(2026, 6, 10),
      DateTime(2026, 7, 10),
    ]);

    final inactive = _rule(
      freq: RecurringFrequency.monthly,
      start: DateTime(2026, 4, 10),
      active: false,
    );
    expect(dueDatesFor(inactive, DateTime(2026, 7, 15)), isEmpty);
  });

  test('月末锚定：31 号规则不随短月永久漂移', () {
    // 锚定 1/31，逐月应为 1/31、2/28、3/31、4/30、5/31、6/30，而非锁死在 28。
    final rule = _rule(
      freq: RecurringFrequency.monthly,
      start: DateTime(2026, 1, 31),
    );
    final due = dueDatesFor(rule, DateTime(2026, 7, 15));
    expect(due, <DateTime>[
      DateTime(2026, 1, 31),
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 31),
      DateTime(2026, 4, 30),
      DateTime(2026, 5, 31),
      DateTime(2026, 6, 30),
    ]);
  });

  test('月末锚定：即使 nextRunDate 已被收缩到 28 也能回到 31', () {
    // 模拟历史遗留：nextRunDate 停在 2/28，但锚定日仍是 31。
    final rule = _rule(
      freq: RecurringFrequency.monthly,
      start: DateTime(2026, 1, 31),
      next: DateTime(2026, 2, 28),
    );
    final due = dueDatesFor(rule, DateTime(2026, 5, 1));
    expect(due, <DateTime>[
      DateTime(2026, 2, 28),
      DateTime(2026, 3, 31),
      DateTime(2026, 4, 30),
    ]);
  });

  test('年度锚定：2/29 规则闰年回到 29', () {
    final rule = _rule(
      freq: RecurringFrequency.yearly,
      start: DateTime(2024, 2, 29),
    );
    final due = dueDatesFor(rule, DateTime(2028, 3, 1));
    expect(due, <DateTime>[
      DateTime(2024, 2, 29),
      DateTime(2025, 2, 28),
      DateTime(2026, 2, 28),
      DateTime(2027, 2, 28),
      DateTime(2028, 2, 29),
    ]);
  });

  test('周期规则不能引用不存在的账户', () async {
    final controller = await makeController();
    final rule = RecurringRule(
      id: 'ghost-rule',
      bookId: controller.activeBook.id,
      type: EntryType.expense,
      amount: 100,
      currencyCode: controller.activeBook.baseCurrencyCode,
      accountAmount: 100,
      baseAmount: 100,
      categoryId: 'dining',
      accountId: 'ghost-account',
      note: '',
      frequency: RecurringFrequency.monthly,
      startDate: DateTime(2026, 9, 1),
      nextRunDate: DateTime(2026, 9, 1),
    );
    expect(await controller.saveRecurringRuleDraft(rule, isNew: true), isFalse);
    expect(controller.recurringRules, isEmpty);
    controller.dispose();
  });

  test('applyDueRecurring 补记交易并推进 nextRunDate', () async {
    final controller = await makeController();
    final now = DateTime(2026, 7, 15);
    controller.addRecurringRule(
      _rule(
        freq: RecurringFrequency.monthly,
        start: DateTime(2026, 5, 1),
      ).copyWith(),
    );
    // addRecurringRule 保存的是账本无关计数；用 activeBook 版本重建 bookId。
    final generated = await controller.applyDueRecurring(now);
    // 5/1、6/1、7/1 三笔。
    expect(generated, 3);
    expect(controller.entries.length, 3);
    // 再次调用不应重复补记。
    expect(await controller.applyDueRecurring(now), 0);
    expect(controller.recurringRules.single.nextRunDate, DateTime(2026, 8, 1));
    controller.dispose();
  });

  test('规则日期回拨后重新补记不重复生成同一天的交易', () async {
    final controller = await makeController();
    final now = DateTime(2026, 7, 15);
    controller.addRecurringRule(
      _rule(freq: RecurringFrequency.monthly, start: DateTime(2026, 7, 1)),
    );
    expect(await controller.applyDueRecurring(now), 1); // 7/1 一笔
    expect(controller.entries.length, 1);
    // 用户把规则 nextRunDate 回拨到 7/1，重新触发补记。
    final rule = controller.recurringRules.single;
    controller.updateRecurringRule(
      rule.copyWith(nextRunDate: DateTime(2026, 7, 1)),
    );
    // 同一到期日 id 已存在，应跳过而非覆盖，交易数保持 1。
    expect(await controller.applyDueRecurring(now), 0);
    expect(controller.entries.length, 1);
    controller.dispose();
  });

  test('最新汇率策略缺汇率时不生成也不推进，补率后可重试', () async {
    final controller = await makeController();
    final bookId = controller.activeBook.id;
    controller.addAccount(
      Account(
        id: 'usd-cash',
        bookId: bookId,
        name: '美元现金',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 0,
        iconCode: 'cash',
        note: '',
        includeInAssets: true,
        hidden: false,
        currencyCode: 'USD',
      ),
    );
    final due = DateTime(2026, 7, 1);
    final rule = RecurringRule(
      id: 'usd-rule',
      bookId: bookId,
      type: EntryType.income,
      amount: 100,
      currencyCode: 'USD',
      accountAmount: 100,
      baseAmount: 720,
      ratePolicy: RecurringRatePolicy.latestAvailable,
      categoryId: 'salary',
      accountId: 'usd-cash',
      note: '美元工资',
      frequency: RecurringFrequency.monthly,
      startDate: due,
      nextRunDate: due,
    );
    expect(await controller.saveRecurringRuleDraft(rule, isNew: true), isTrue);

    expect(await controller.applyDueRecurring(DateTime(2026, 7, 2)), 0);
    expect(controller.entries, isEmpty);
    expect(controller.recurringRules.single.nextRunDate, due);
    expect(
      controller.dueRecurringMissingRates(DateTime(2026, 7, 2)),
      <String, Set<String>>{
        'usd-rule': <String>{'USD'},
      },
    );

    expect(
      await controller.saveExchangeRateDraft(
        currencyCode: 'USD',
        effectiveDate: due,
        rateToBase: 7.2,
      ),
      isTrue,
    );
    expect(await controller.applyDueRecurring(DateTime(2026, 7, 2)), 1);
    final generated = controller.entries.single;
    expect(generated.currencyCode, 'USD');
    expect(generated.accountAmount, 100);
    expect(generated.baseAmount, 720);
    expect(controller.recurringRules.single.nextRunDate, DateTime(2026, 8, 1));
    controller.dispose();
  });

  test('固定金额策略不依赖后来修改的汇率', () async {
    final controller = await makeController();
    final due = DateTime(2026, 7, 1);
    final rule = RecurringRule(
      id: 'fixed-usd',
      bookId: controller.activeBook.id,
      type: EntryType.expense,
      amount: 10,
      currencyCode: 'USD',
      accountAmount: null,
      baseAmount: 71,
      ratePolicy: RecurringRatePolicy.fixedAmounts,
      categoryId: 'dining',
      accountId: '',
      note: '',
      frequency: RecurringFrequency.monthly,
      startDate: due,
      nextRunDate: due,
    );
    expect(await controller.saveRecurringRuleDraft(rule, isNew: true), isTrue);
    await controller.saveExchangeRateDraft(
      currencyCode: 'USD',
      effectiveDate: due,
      rateToBase: 9,
    );

    expect(await controller.applyDueRecurring(DateTime(2026, 7, 2)), 1);
    expect(controller.entries.single.baseAmount, 71);
    expect(controller.entries.single.conversionSource, ConversionSource.manual);
    controller.dispose();
  });

  test('周期规则随导出导入往返', () async {
    final source = await makeController();
    source.addRecurringRule(
      _rule(
        freq: RecurringFrequency.monthly,
        start: DateTime(2026, 5, 1),
      ).copyWith(),
    );
    final backup = source.exportDataJson();
    source.dispose();

    final target = await makeController();
    await target.importDataJson(backup);
    expect(target.recurringRules.single.note, '房租');
    expect(target.recurringRules.single.frequency, RecurringFrequency.monthly);
    target.dispose();
  });

  testWidgets('周期规则开关变更即保存', (tester) async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    final rule = _rule(
      freq: RecurringFrequency.monthly,
      start: DateTime(2030, 1, 1),
    );
    expect(await controller.saveRecurringRuleDraft(rule, isNew: true), isTrue);

    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(home: const RecurringRulesPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(controller.recurringRules.single.active, isFalse);
    expect(find.text('未保存的修改'), findsNothing);
  });

  testWidgets('编辑后删除规则会直接退出，不再触发未保存提示', (tester) async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    final rule = _rule(
      freq: RecurringFrequency.monthly,
      start: DateTime(2030, 1, 1),
    );
    expect(await controller.saveRecurringRuleDraft(rule, isNew: true), isTrue);

    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                key: const Key('open_recurring_editor'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => RecurringRuleEditPage(rule: rule),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_recurring_editor')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('频率'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('每周'));
    await tester.pumpAndSettle();
    expect(
      controller.recurringRules.single.frequency,
      RecurringFrequency.weekly,
    );

    await tester.tap(find.byTooltip('删除规则'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(controller.recurringRules, isEmpty);
    expect(find.byKey(const Key('open_recurring_editor')), findsOneWidget);
    expect(find.text('保存修改？'), findsNothing);
  });

  testWidgets('新建周期规则保存按钮防连点：双击只创建一条规则', (tester) async {
    final controller = await makeController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(home: const RecurringRuleEditPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('金额'));
    await tester.pumpAndSettle();
    for (final key in <String>['1', '0', '0']) {
      await tester.tap(find.byKey(Key('number_key_$key')));
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('number_pad_ok')));
    await tester.pumpAndSettle();
    expect(find.text('100'), findsOneWidget);

    final saveButton = find.byIcon(Icons.save_outlined);
    expect(saveButton, findsOneWidget);
    await tester.tap(saveButton);
    // 第二次点击落在已禁用/已退场的按钮上属预期，显式关闭 hit-test 警告。
    await tester.tap(saveButton, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(controller.recurringRules, hasLength(1));
  });
}
