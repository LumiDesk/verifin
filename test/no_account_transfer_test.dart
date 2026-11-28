import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/veri_fin_controller.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/local_storage/local_storage.dart';
import 'package:verifin/pages/transaction_detail_page.dart';

import 'support/test_harness.dart';

void main() {
  useTestDatabases();

  Future<VeriFinController> setup() async {
    final store = LocalKeyValueStore();
    final controller = await makeController(store);
    final bank = Account(
      id: 'bank',
      bookId: controller.activeBook.id,
      name: '储蓄卡',
      type: AccountType.debitCard,
      groupId: null,
      initialBalance: 100000,
      iconCode: 'wallet',
      note: '',
      includeInAssets: true,
      hidden: false,
      currencyCode: 'CNY',
    );
    final card = Account(
      id: 'usd-card',
      bookId: controller.activeBook.id,
      name: '美元信用卡',
      type: AccountType.creditCard,
      groupId: null,
      initialBalance: 0,
      iconCode: 'credit',
      note: '',
      includeInAssets: true,
      hidden: false,
      currencyCode: 'USD',
    );
    controller
      ..addAccount(bank)
      ..addAccount(card);
    await controller.saveExchangeRateDraft(
      currencyCode: 'USD',
      effectiveDate: DateTime(2026, 1, 1),
      rateToBase: 7.0,
    );
    return controller;
  }

  LedgerEntry noAccountTransfer(VeriFinController controller) {
    final categoryId = controller
        .categoriesForType(EntryType.transfer)
        .first
        .id;
    return LedgerEntry(
      id: 'transfer-1',
      bookId: controller.activeBook.id,
      type: EntryType.transfer,
      amount: 10000,
      currencyCode: 'CNY',
      toAccountAmount: 10000,
      baseAmount: 0,
      categoryId: categoryId,
      accountId: '',
      toAccountId: 'bank',
      note: '',
      occurredAt: DateTime(2026, 1, 1),
    );
  }

  testWidgets('无账户转账转入外币账户：币种跟随转入账户并自动保存', (tester) async {
    final controller = await setup();
    addTearDown(controller.dispose);
    controller.addEntry(noAccountTransfer(controller));

    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: TransactionDetailPage(entryId: 'transfer-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 把转入账户从储蓄卡(CNY)切换为美元信用卡(USD)。
    await tester.tap(find.text('转入账户'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('美元信用卡'));
    await tester.pumpAndSettle();
    expect(find.textContaining('转入币种由 CNY 改为 USD'), findsOneWidget);
    await tester.tap(find.textContaining('保留原金额数字'));
    await tester.pumpAndSettle();

    final saved = controller.entries.firstWhere((e) => e.id == 'transfer-1');
    expect(saved.currencyCode, 'USD');
    expect(saved.toAccountId, 'usd-card');
    expect(saved.accountId, '');
    expect(saved.toAccountAmount, 10000);
  });

  testWidgets('无账户转账切换币种可选择按汇率换算', (tester) async {
    final controller = await setup();
    addTearDown(controller.dispose);
    controller.addEntry(noAccountTransfer(controller));

    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: TransactionDetailPage(entryId: 'transfer-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('转入账户'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('美元信用卡'));
    await tester.pumpAndSettle();
    expect(find.textContaining('转入币种由 CNY 改为 USD'), findsOneWidget);
    await tester.tap(find.textContaining('按汇率换算为'));
    await tester.pumpAndSettle();

    final saved = controller.entries.firstWhere((e) => e.id == 'transfer-1');
    expect(saved.currencyCode, 'USD');
    expect(saved.toAccountId, 'usd-card');
    expect(saved.accountId, '');
    expect(saved.amount, 1429);
    expect(saved.toAccountAmount, 1429);
  });

  testWidgets('单边转账编辑备注后仍保持转入账户为空', (tester) async {
    final controller = await setup();
    addTearDown(controller.dispose);
    final categoryId = controller
        .categoriesForType(EntryType.transfer)
        .first
        .id;
    controller.addEntry(
      LedgerEntry(
        id: 'single-sided',
        bookId: controller.activeBook.id,
        type: EntryType.transfer,
        amount: 10000,
        currencyCode: 'CNY',
        baseAmount: 0,
        categoryId: categoryId,
        accountId: 'bank',
        toAccountId: null,
        note: '',
        occurredAt: DateTime(2026, 1, 1),
      ),
    );

    await tester.binding.setSurfaceSize(const Size(460, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: TransactionDetailPage(entryId: 'single-sided'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('无账户'), findsOneWidget);
    await tester.ensureVisible(find.text('点击添加备注'));
    await tester.tap(find.text('点击添加备注'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '只改备注');
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();

    final saved = controller.entries.firstWhere((e) => e.id == 'single-sided');
    expect(saved.note, '只改备注');
    expect(saved.toAccountId, isNull, reason: '单边转账不能在编辑时被自动补成双边');
    expect(saved.toAccountAmount, isNull);
  });

  testWidgets('无账户转账不显示手续费字段', (tester) async {
    final controller = await setup();
    addTearDown(controller.dispose);
    controller.addEntry(noAccountTransfer(controller));

    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(
          home: TransactionDetailPage(entryId: 'transfer-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('手续费'), findsNothing);
    expect(find.text('无账户'), findsOneWidget);
  });
}
