import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/common_widgets.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/veri_fin_controller.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/local_storage/local_storage.dart';
import 'package:verifin/pages/credit_repayment_sheet.dart';
import 'package:verifin/pages/transaction_detail_page.dart';

import 'support/test_harness.dart';

/// 从宿主页面打开还款弹窗：与账户详情页的「还款」按钮走同一个入口。
Future<void> _openRepaymentSheet(
  WidgetTester tester, {
  required VeriFinController controller,
  required Account account,
}) async {
  await tester.pumpWidget(
    VeriFinScope(
      controller: controller,
      child: zhMaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const Key('open_repayment'),
                onPressed: () => showCreditRepaymentSheet(
                  context: context,
                  account: account,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open_repayment')));
  await tester.pumpAndSettle();
}

void main() {
  useTestDatabases();

  testWidgets('信用卡还款：默认预填欠款，确认生成转账并抵消欠款', (WidgetTester tester) async {
    final store = LocalKeyValueStore();
    final controller = await makeController(store);
    final card = Account(
      id: 'credit-card-1',
      bookId: controller.activeBook.id,
      name: '测试信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: -50000,
      iconCode: 'credit',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final bank = Account(
      id: 'bank-1',
      bookId: controller.activeBook.id,
      name: '测试储蓄卡',
      type: AccountType.debitCard,
      groupId: null,
      initialBalance: 100000,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    controller
      ..addAccount(card)
      ..addAccount(bank)
      ..setDefaultAccountId(bank.id);

    expect(controller.accountBalance(card), -50000);

    await _openRepaymentSheet(tester, controller: controller, account: card);

    // 还款金额默认预填当前欠款 500，扣款账户默认取记账默认账户（储蓄卡）。
    expect(find.text('还款'), findsWidgets);
    expect(find.textContaining('500'), findsWidgets);
    expect(find.textContaining('测试储蓄卡'), findsOneWidget);
    // 扣款账户字段展示所选账户的图标，而不是固定钱包图标。
    final iconBox = tester.widget<AccountIconBox>(find.byType(AccountIconBox));
    expect(iconBox.iconCode, bank.iconCode);

    // 弹窗底部确认即原页面右上角的保存。
    await tester.tap(find.byKey(const Key('repay_confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('repay_confirm')), findsNothing);
    // 欠款被抵消，储蓄卡扣款。
    expect(controller.accountBalance(card), 0);
    expect(controller.accountBalance(bank), 50000);
    final repayment = controller.entries.firstWhere(
      (entry) =>
          entry.type == EntryType.transfer && entry.toAccountId == card.id,
    );
    expect(repayment.amount, 50000);
    expect(repayment.accountId, bank.id);
    // 用真实转账分类（非空），列表不会回退成「已删除分类」。
    final transferCategoryIds = controller
        .categoriesForType(EntryType.transfer)
        .map((c) => c.id)
        .toList();
    expect(repayment.categoryId, isNotEmpty);
    expect(transferCategoryIds, contains(repayment.categoryId));
  });

  testWidgets('信用卡还款：无账户（代还）只增额度不扣任何账户', (WidgetTester tester) async {
    final store = LocalKeyValueStore();
    final controller = await makeController(store);
    final card = Account(
      id: 'credit-card-2',
      bookId: controller.activeBook.id,
      name: '花呗',
      type: AccountType.creditAccount,
      groupId: null,
      initialBalance: -30000,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    controller.addAccount(card);

    await _openRepaymentSheet(tester, controller: controller, account: card);

    // 没有可用扣款账户时默认就是「无账户（代还）」，字段不再展示账户图标。
    expect(find.text('无账户（代还）'), findsWidgets);
    expect(find.byType(AccountIconBox), findsNothing);

    // 选择「无账户（代还）」走的是通用账户选择弹窗。
    await tester.tap(find.byKey(const Key('repay_from_account')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '无账户（代还）'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('repay_confirm')));
    await tester.pumpAndSettle();

    // 欠款被抵消，且没有从任何账户扣款（转账 accountId 为空）。
    expect(controller.accountBalance(card), 0);
    final repayment = controller.entries.firstWhere(
      (entry) =>
          entry.type == EntryType.transfer && entry.toAccountId == card.id,
    );
    expect(repayment.accountId, '');
    expect(repayment.amount, 30000);

    // 无账户代还仍可在交易详情中识别来源和转入账户，不能被归一化成首个账户或清空转入端。
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: TransactionDetailPage(entryId: repayment.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('无账户'), findsOneWidget);
    expect(find.textContaining('花呗'), findsWidgets);
  });

  testWidgets('还款弹窗取消后不写交易、不改余额', (WidgetTester tester) async {
    final store = LocalKeyValueStore();
    final controller = await makeController(store);
    final card = Account(
      id: 'credit-card-3',
      bookId: controller.activeBook.id,
      name: '测试信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: -50000,
      iconCode: 'credit',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final bank = Account(
      id: 'bank-3',
      bookId: controller.activeBook.id,
      name: '测试储蓄卡',
      type: AccountType.debitCard,
      groupId: null,
      initialBalance: 100000,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    controller
      ..addAccount(card)
      ..addAccount(bank)
      ..setDefaultAccountId(bank.id);

    await _openRepaymentSheet(tester, controller: controller, account: card);

    await tester.tap(find.byKey(const Key('repay_cancel')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('repay_confirm')), findsNothing);
    expect(controller.entries, isEmpty);
    expect(controller.accountBalance(card), -50000);
    expect(controller.accountBalance(bank), 100000);
  });

  testWidgets('还款弹窗的日期字段仍走系统日期选择器', (WidgetTester tester) async {
    final store = LocalKeyValueStore();
    final controller = await makeController(store);
    final card = Account(
      id: 'credit-card-4',
      bookId: controller.activeBook.id,
      name: '测试信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: -50000,
      iconCode: 'credit',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final bank = Account(
      id: 'bank-4',
      bookId: controller.activeBook.id,
      name: '测试储蓄卡',
      type: AccountType.debitCard,
      groupId: null,
      initialBalance: 100000,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    controller
      ..addAccount(card)
      ..addAccount(bank)
      ..setDefaultAccountId(bank.id);

    await _openRepaymentSheet(tester, controller: controller, account: card);
    final now = DateTime.now();

    await tester.tap(find.byKey(const Key('repay_date')));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('repay_confirm')));
    await tester.pumpAndSettle();

    final repayment = controller.entries.firstWhere(
      (entry) =>
          entry.type == EntryType.transfer && entry.toAccountId == card.id,
    );
    expect(repayment.occurredAt.year, now.year);
    expect(repayment.occurredAt.month, now.month);
    expect(repayment.occurredAt.day, now.day);
  });

  testWidgets('还款弹窗在窄屏和大字号下不溢出', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final store = LocalKeyValueStore();
    final controller = await makeController(store);
    final card = Account(
      id: 'credit-card-5',
      bookId: controller.activeBook.id,
      name: '测试信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: -50000,
      iconCode: 'credit',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    final bank = Account(
      id: 'bank-5',
      bookId: controller.activeBook.id,
      name: '测试储蓄卡',
      type: AccountType.debitCard,
      groupId: null,
      initialBalance: 100000,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
    );
    controller
      ..addAccount(card)
      ..addAccount(bank)
      ..setDefaultAccountId(bank.id);

    await _openRepaymentSheet(tester, controller: controller, account: card);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('repay_amount')), findsOneWidget);
    expect(find.byKey(const Key('repay_from_account')), findsOneWidget);
    expect(find.byKey(const Key('repay_date')), findsOneWidget);
    expect(find.byKey(const Key('repay_cancel')), findsOneWidget);
    expect(find.byKey(const Key('repay_confirm')), findsOneWidget);
    expect(find.byType(AccountIconBox), findsOneWidget);
  });
}
