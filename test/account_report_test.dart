import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/chart_painters.dart';
import 'package:verifin/app/common_widgets.dart';
import 'package:verifin/app/entry_sheets.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/veri_fin_controller.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/pages/account_report_page.dart';
import 'package:verifin/pages/transactions_pages.dart';

import 'support/test_harness.dart';

class _ReportFixture {
  const _ReportFixture({
    required this.controller,
    required this.account,
    required this.dining,
    required this.transport,
    required this.tagId,
    required this.tagLabel,
  });

  final VeriFinController controller;
  final Account account;
  final Category dining;
  final Category transport;
  final String tagId;
  final String tagLabel;
}

Future<_ReportFixture> _makeFixture() async {
  final controller = await makeController();
  final bookId = controller.activeBook.id;
  final account = Account(
    id: 'report-account',
    bookId: bookId,
    name: '报告测试账户',
    type: AccountType.cash,
    groupId: null,
    initialBalance: 100000,
    iconCode: 'cash',
    note: '',
    includeInAssets: true,
    hidden: false,
  );
  controller.addAccount(account);

  final expenseCategories = controller.categoriesForType(EntryType.expense);
  final dining = expenseCategories.first;
  final transport = expenseCategories.length > 1
      ? expenseCategories[1]
      : expenseCategories.first;
  final incomeCategory = controller.categoriesForType(EntryType.income).first;
  const tagLabel = '出差';
  final tagId = controller.addTag(tagLabel)!;
  final now = DateTime.now();
  final previousMonth = DateTime(now.year, now.month - 1, 15);

  controller
    ..addEntry(
      LedgerEntry(
        id: 'report-income',
        bookId: bookId,
        type: EntryType.income,
        amount: 50000,
        categoryId: incomeCategory.id,
        accountId: account.id,
        note: '工资',
        occurredAt: DateTime(now.year, now.month, 3),
      ),
    )
    ..addEntry(
      LedgerEntry(
        id: 'report-expense-current',
        bookId: bookId,
        type: EntryType.expense,
        amount: 20000,
        categoryId: dining.id,
        accountId: account.id,
        note: '午餐',
        tagIds: <String>[tagId],
        occurredAt: DateTime(now.year, now.month, 2),
      ),
    )
    ..addEntry(
      LedgerEntry(
        id: 'report-expense-previous',
        bookId: bookId,
        type: EntryType.expense,
        amount: 30000,
        categoryId: transport.id,
        accountId: account.id,
        note: '上月交通',
        occurredAt: previousMonth,
      ),
    );

  return _ReportFixture(
    controller: controller,
    account: account,
    dining: dining,
    transport: transport,
    tagId: tagId,
    tagLabel: tagLabel,
  );
}

Future<_ReportFixture> _pumpReport(
  WidgetTester tester, {
  Size size = const Size(393, 2200),
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final fixture = await _makeFixture();
  await tester.pumpWidget(
    VeriFinScope(
      controller: fixture.controller,
      child: zhMaterialApp(home: AccountReportPage(account: fixture.account)),
    ),
  );
  await tester.pumpAndSettle();
  return fixture;
}

String _metric(WidgetTester tester, String key) {
  final finder = find.byKey(Key(key));
  expect(finder, findsOneWidget, reason: key);
  return tester.widget<SummaryMetric>(finder).value;
}

Future<void> _selectPeriod(WidgetTester tester, String value) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('account_report_period_filter')),
      matching: find.byType(FilterPill),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.byKey(
      ValueKey<String>('anchored_menu_item_account_report_time_$value'),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _selectCategory(WidgetTester tester, Category category) async {
  await tester.tap(find.byKey(const Key('account_report_category_filter')));
  await tester.pumpAndSettle();
  await tester.tap(
    find
        .descendant(
          of: find.byType(CategoryPickerSheet),
          matching: find.text(category.label),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

Future<void> _selectTag(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const Key('account_report_tag_filter')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  useTestDatabases();

  testWidgets('默认本月：收支、期初期末与最近交易都只看本月', (tester) async {
    await _pumpReport(tester);

    expect(_metric(tester, 'account_report_opening_balance'), '700');
    expect(_metric(tester, 'account_report_closing_balance'), '1000');
    expect(_metric(tester, 'account_report_net_change'), '+300');
    expect(find.text('当前余额'), findsNothing);
    expect(find.textContaining('期末变化'), findsNothing);
    expect(_metric(tester, 'account_report_income'), '500');
    expect(_metric(tester, 'account_report_expense'), '200');
    expect(_metric(tester, 'account_report_net'), '+300');
    expect(find.byType(TransactionTile), findsNWidgets(2));
    expect(find.byKey(const Key('account_report_view_all')), findsOneWidget);
    // 当前月已包含今天，不能再往后翻到未来期间。
    expect(
      tester
          .widget<IconButton>(
            find.descendant(
              of: find.byKey(const Key('account_report_period_filter')),
              matching: find.widgetWithIcon(IconButton, Icons.chevron_right),
            ),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('切到本年与上一段后，余额区间、收支和列表同步变化', (tester) async {
    await _pumpReport(tester);

    await _selectPeriod(tester, 'year');
    expect(_metric(tester, 'account_report_income'), '500');
    expect(_metric(tester, 'account_report_expense'), '500');
    expect(_metric(tester, 'account_report_net'), '0');
    expect(find.byType(TransactionTile), findsNWidgets(3));

    await _selectPeriod(tester, 'month');
    await tester.tap(find.byTooltip('上一段'));
    await tester.pumpAndSettle();
    expect(_metric(tester, 'account_report_opening_balance'), '1000');
    expect(_metric(tester, 'account_report_closing_balance'), '700');
    expect(_metric(tester, 'account_report_net_change'), '-300');
    expect(_metric(tester, 'account_report_income'), '0');
    expect(_metric(tester, 'account_report_expense'), '300');
    expect(find.byType(TransactionTile), findsOneWidget);
  });

  testWidgets('分类筛选收窄收支与列表，不改变余额和趋势卡', (tester) async {
    final fixture = await _pumpReport(tester);
    final trendBefore = tester
        .widget<InteractiveTrendChart>(find.byType(InteractiveTrendChart))
        .values;

    await _selectCategory(tester, fixture.dining);

    expect(_metric(tester, 'account_report_income'), '0');
    expect(_metric(tester, 'account_report_expense'), '200');
    expect(_metric(tester, 'account_report_opening_balance'), '700');
    expect(_metric(tester, 'account_report_closing_balance'), '1000');
    expect(find.byType(TransactionTile), findsOneWidget);
    expect(
      find.byKey(const Key('account_report_clear_filters')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('account_category_stats_card')), findsNothing);
    expect(
      tester
          .widget<InteractiveTrendChart>(find.byType(InteractiveTrendChart))
          .values,
      trendBefore,
    );

    await tester.tap(find.byKey(const Key('account_report_clear_filters')));
    await tester.pumpAndSettle();
    expect(_metric(tester, 'account_report_income'), '500');
    expect(find.byType(TransactionTile), findsNWidgets(2));
  });

  testWidgets('标签筛选只保留带该标签的交易', (tester) async {
    final fixture = await _pumpReport(tester);

    await _selectTag(tester, fixture.tagLabel);

    expect(_metric(tester, 'account_report_income'), '0');
    expect(_metric(tester, 'account_report_expense'), '200');
    expect(find.byType(TransactionTile), findsOneWidget);
    expect(
      find.byKey(const Key('account_report_clear_filters')),
      findsOneWidget,
    );
  });

  testWidgets('查看更多把账户、期间、分类和标签全部带进交易明细', (tester) async {
    final fixture = await _pumpReport(tester);
    await _selectCategory(tester, fixture.dining);
    await _selectTag(tester, fixture.tagLabel);

    await tester.tap(find.byKey(const Key('account_report_view_all')));
    await tester.pumpAndSettle();

    final page = tester.widget<TransactionsPage>(find.byType(TransactionsPage));
    expect(page.accountId, fixture.account.id);
    expect(page.initialTimeFilter, TransactionTimeFilter.month);
    expect(page.initialCategoryId, fixture.dining.id);
    expect(page.initialTagId, fixture.tagId);
    expect(page.initialPeriodAnchor!.year, DateTime.now().year);
    expect(page.initialPeriodAnchor!.month, DateTime.now().month);
  });

  testWidgets('有支出时渲染余额趋势、收支对比和支出构成三张图', (tester) async {
    await _pumpReport(tester);

    expect(find.byType(InteractiveTrendChart), findsOneWidget);
    expect(find.byType(InteractiveBarChart), findsOneWidget);
    expect(find.byType(VeriDonutChart), findsOneWidget);
  });

  testWidgets('无交易期间显示期间空态，但顶部汇总卡仍显示', (tester) async {
    await _pumpReport(tester);

    await tester.tap(find.byTooltip('上一段'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上一段'));
    await tester.pumpAndSettle();

    expect(_metric(tester, 'account_report_income'), '0');
    expect(_metric(tester, 'account_report_expense'), '0');
    expect(find.text('该时间段没有交易'), findsOneWidget);
    expect(find.byKey(const Key('account_report_view_all')), findsNothing);
  });

  testWidgets('账户从无交易时只保留汇总卡和一个空态', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 1400);
    addTearDown(tester.view.reset);
    final controller = await makeController();
    final bookId = controller.activeBook.id;
    final account = Account(
      id: 'empty-report-account',
      bookId: bookId,
      name: '空账户',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 5000,
      iconCode: 'cash',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    controller.addAccount(account);

    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(home: AccountReportPage(account: account)),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('account_report_summary_card')),
      findsOneWidget,
    );
    expect(find.text('该账户还没有交易记录。'), findsOneWidget);
    expect(find.byType(InteractiveTrendChart), findsNothing);
    expect(find.byType(InteractiveBarChart), findsNothing);
    expect(find.byType(VeriDonutChart), findsNothing);
  });

  testWidgets('360dp 与 2 倍字号下滚动到底部不溢出', (tester) async {
    await _pumpReport(tester, size: const Size(360, 852), textScale: 2);

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byKey(const Key('account_report_recent_card')),
      300,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('account_report_recent_card')), findsOneWidget);
  });

  testWidgets('交易明细页接受 initialTagId 并预置具体标签筛选', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 1200);
    addTearDown(tester.view.reset);
    final fixture = await _makeFixture();

    await tester.pumpWidget(
      VeriFinScope(
        controller: fixture.controller,
        child: zhMaterialApp(
          home: TransactionsPage(
            accountId: fixture.account.id,
            initialTagId: fixture.tagId,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(fixture.tagLabel), findsWidgets);
    expect(find.byType(TransactionTile), findsOneWidget);
  });

  testWidgets('深色主题下余额、图表与筛选行渲染不异常', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    final fixture = await _makeFixture();

    await tester.pumpWidget(
      VeriFinScope(
        controller: fixture.controller,
        child: zhMaterialApp(
          theme: ThemeData.dark(),
          home: AccountReportPage(account: fixture.account),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('account_report_summary_card')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('account_report_balance_trend')),
      findsOneWidget,
    );
  });

  testWidgets('全部时间胶囊保持自然宽度，不会被拉满整行', (tester) async {
    await _pumpReport(tester);
    await _selectPeriod(tester, 'all');

    final pill = find.descendant(
      of: find.byKey(const Key('account_report_period_filter')),
      matching: find.byType(FilterPill),
    );
    expect(pill, findsOneWidget);
    expect(tester.getSize(pill).width, lessThan(220));
  });
}
