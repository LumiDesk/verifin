import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/backup/import/duplicate_detector.dart';
import 'package:verifin/app/backup/payment_import.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/pages/entry_detail_page.dart';
import 'package:verifin/pages/import_preview_page.dart';

import 'support/test_harness.dart';

Uint8List _csvBytes(String csv) => Uint8List.fromList(utf8.encode(csv));

Uint8List _tallyBytes(Map<String, Object?> data) {
  final archive = Archive()
    ..addFile(ArchiveFile.string('backup_data.json', jsonEncode(data)));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

const _csv =
    '日期,类型,金额,分类,账户,转入账户,备注\n'
    '2026-02-01,支出,12.5,测试餐饮,测试钱包A,,午饭\n'
    '2026-02-02,支出,30,测试交通,测试钱包B,,打车\n';

const _refundCsv =
    '日期,类型,金额,分类,账户,转入账户,备注,币种,账户金额,本位币金额,'
    '账户币种,记录编号,原支出编号,到账日期\n'
    '2026-02-01,支出,100,测试餐饮,测试钱包A,,午饭,CNY,100,100,CNY,'
    'expense-1,,\n'
    '2026-02-05,退款,40,测试餐饮,测试钱包A,,部分退款,CNY,40,40,CNY,'
    'refund-1,expense-1,2026-02-06\n';

// 带「子分类」「标签」列的通用 CSV，验证层级分类与多标签落库（issue #11）。
const _tagCsv =
    '日期,类型,金额,分类,子分类,账户,备注,标签\n'
    '2026-03-01,支出,99,购物消费,手机数码,测试钱包A,买配件,"客户, 代购"\n';

// 两笔都引用同一个新账户「新钱包甲」，用于验证映射批量生效。
const _mapCsv =
    '日期,类型,金额,分类,账户,转入账户,备注\n'
    '2026-02-01,支出,10,测试餐饮,新钱包甲,,a\n'
    '2026-02-02,支出,20,测试餐饮,新钱包甲,,b\n';

// 分类列为空：兜底进「未分类」候选（issue #16），验证预览页默认展开分类映射区并可整体映射。
const _noCategoryCsv =
    '日期,类型,金额,分类,账户,转入账户,备注\n'
    '2026-02-01,支出,15,,测试钱包A,,早饭\n'
    '2026-02-02,支出,25,,测试钱包A,,晚饭\n';

class _Holder {
  ImportPreviewResult? result;
}

Future<_Holder> _openPreview(
  WidgetTester tester,
  dynamic controller,
  ImportPlan plan,
) async {
  final holder = _Holder();
  await tester.pumpWidget(
    VeriFinScope(
      controller: controller,
      child: zhMaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  holder.result = await Navigator.of(context)
                      .push<ImportPreviewResult>(
                        MaterialPageRoute<ImportPreviewResult>(
                          builder: (_) => ImportPreviewPage(
                            plan: plan,
                            sourceLabel: '其他 CSV',
                          ),
                        ),
                      );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return holder;
}

void main() {
  useTestDatabases();

  test('重复导入检测按日期/金额/账户/分类/备注比对', () {
    LedgerEntry entry(String id, {String note = '午饭'}) => LedgerEntry(
      id: id,
      bookId: 'default',
      type: EntryType.expense,
      amount: 1250,
      categoryId: 'dining',
      accountId: 'cash',
      note: note,
      occurredAt: DateTime(2026, 2, 1, 12, 30),
    );

    final duplicates = findDuplicateImportEntryIds(
      imported: <LedgerEntry>[
        entry('new-1'),
        entry('new-2', note: '打车'),
      ],
      existing: <LedgerEntry>[entry('old-1')],
      accountNames: const <String, String>{'cash': '现金'},
      categoryLabels: const <String, String>{'dining': '餐饮'},
    );

    expect(duplicates, <String>{'new-1'});
  });

  group('parsePlatformImport（只解析不落库）', () {
    test('解析返回计划但不修改账本', () async {
      final controller = await makeController();
      final beforeEntries = controller.entries.length;
      final beforeAccounts = controller.accounts.length;
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_csv),
      );
      expect(plan.importedCount, 2);
      expect(
        plan.newAccounts.map((a) => a.name),
        containsAll(<String>['测试钱包A', '测试钱包B']),
      );
      // 未落库：账本不变。
      expect(controller.entries.length, beforeEntries);
      expect(controller.accounts.length, beforeAccounts);
    });
  });

  test('后台 isolate 解析与同步解析结果一致', () async {
    final controller = await makeController();
    final sync = controller.parsePlatformImport(
      ImportPlatform.csvTemplate,
      _csvBytes(_csv),
    );
    final asyncPlan = await controller.parsePlatformImportAsync(
      ImportPlatform.csvTemplate,
      _csvBytes(_csv),
    );
    expect(asyncPlan.entries.length, sync.entries.length);
    expect(
      asyncPlan.newAccounts.map((a) => a.name),
      sync.newAccounts.map((a) => a.name),
    );
    expect(asyncPlan.importedCount, sync.importedCount);
  });

  group('applyImportEntries（落库被引用子集）', () {
    test('金额或账户引用不合法时拒绝整批且不写入', () async {
      final controller = await makeController();
      final before = controller.entries.length;
      final applied = await controller.applyImportEntries(
        entries: <LedgerEntry>[
          LedgerEntry(
            id: 'invalid-import',
            bookId: controller.activeBook.id,
            type: EntryType.expense,
            amount: 1000,
            accountAmount: 1000,
            baseAmount: 1000,
            categoryId: 'dining',
            accountId: 'missing-account',
            note: '',
            occurredAt: DateTime(2026, 8, 25),
          ),
        ],
        candidateAccounts: const <Account>[],
        candidateCategories: const <Category>[],
      );

      expect(applied, isFalse);
      expect(controller.entries.length, before);
    });

    test('全部保留：交易与其引用的新账户/分类都落地', () async {
      final controller = await makeController();
      final beforeEntries = controller.entries.length;
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_csv),
      );
      await controller.applyImportEntries(
        entries: plan.entries,
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
      );
      expect(controller.entries.length, beforeEntries + 2);
      expect(controller.accounts.any((a) => a.name == '测试钱包A'), isTrue);
      expect(controller.accounts.any((a) => a.name == '测试钱包B'), isTrue);
      expect(controller.categories.any((c) => c.label == '测试交通'), isTrue);
    });

    test('排除某笔后：只创建被保留交易引用到的账户/分类', () async {
      final controller = await makeController();
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_csv),
      );
      final walletAId = plan.newAccounts
          .firstWhere((a) => a.name == '测试钱包A')
          .id;
      // 只保留第一笔（引用 测试钱包A / 测试餐饮）。
      final kept = plan.entries.where((e) => e.accountId == walletAId).toList();
      expect(kept, hasLength(1));
      await controller.applyImportEntries(
        entries: kept,
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
      );
      expect(controller.accounts.any((a) => a.name == '测试钱包A'), isTrue);
      expect(controller.categories.any((c) => c.label == '测试餐饮'), isTrue);
      // 第二笔被排除：测试钱包B 与 测试交通 不应被创建。
      expect(controller.accounts.any((a) => a.name == '测试钱包B'), isFalse);
      expect(controller.categories.any((c) => c.label == '测试交通'), isFalse);
    });

    test('标签与子分类层级随交易落库（issue #11）', () async {
      final controller = await makeController();
      final beforeTags = controller.tags.length;
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_tagCsv),
      );
      await controller.applyImportEntries(
        entries: plan.entries,
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
        candidateTags: plan.newTags,
      );
      // 标签落库、去重（客户 / 代购 共 2 个）。
      expect(controller.tags.length, beforeTags + 2);
      final tagLabels = controller.tags.map((t) => t.label).toSet();
      expect(tagLabels, containsAll(<String>['客户', '代购']));
      // 子分类挂在父分类下。
      final child = controller.categories.firstWhere((c) => c.label == '手机数码');
      expect(child.parentId, isNotNull);
      final parent = controller.categories.firstWhere(
        (c) => c.id == child.parentId,
      );
      expect(parent.label, '购物消费');
      // 交易引用子分类叶子，并带上两个标签。
      final entry = controller.entries.firstWhere((e) => e.amount == 9900);
      expect(entry.categoryId, child.id);
      expect(entry.tagIds, hasLength(2));
    });

    test('标签映射到现有标签时不新建（引用改写为现有 id）', () async {
      final controller = await makeController();
      final existingTagId = controller.addTag('客户')!;
      final beforeTags = controller.tags.length;
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_tagCsv),
      );
      final provisional = plan.newTags.firstWhere((t) => t.label == '客户');
      // 模拟预览页把待建「客户」映射到现有标签：改写交易 tagIds、候选去引用。
      final remapped = plan.entries
          .map(
            (e) => e.copyWith(
              tagIds: e.tagIds
                  .map((id) => id == provisional.id ? existingTagId : id)
                  .toList(),
            ),
          )
          .toList();
      await controller.applyImportEntries(
        entries: remapped,
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
        candidateTags: plan.newTags,
      );
      // 现有「客户」不重复新建，只多出「代购」。
      expect(controller.tags.length, beforeTags + 1);
      expect(controller.tags.where((t) => t.label == '客户'), hasLength(1));
    });

    test('确认保存的导入汇率随交易落库', () async {
      final controller = await makeController();
      const csv =
          '日期,类型,金额,分类,账户,币种,账户金额,本位币金额,汇率（1原币=X本位币）\n'
          '2026-02-01,支出,10,餐饮,美元现金,USD,10,72,7.2\n';
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(csv),
      );
      await controller.applyImportEntries(
        entries: plan.entries,
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
        candidateExchangeRates: <ExchangeRate>[
          plan.exchangeRateCandidates.single.rate,
        ],
      );
      await controller.waitForPendingWrites();

      expect(controller.exchangeRates.single.currencyCode, 'USD');
      expect(controller.exchangeRates.single.rateToBase, 7.2);
    });
  });

  group('ImportPreviewPage', () {
    testWidgets('导入汇率默认不保存，用户开启后仅随确认结果返回', (tester) async {
      final controller = await makeController();
      const csv =
          '日期,类型,金额,分类,账户,币种,账户金额,本位币金额,汇率（1原币=X本位币）\n'
          '2026-02-01,支出,10,餐饮,美元现金,USD,10,72,7.2\n';
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(csv),
      );
      final holder = await _openPreview(tester, controller, plan);

      expect(find.text('保存导入汇率'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('确认导入（1）'));
      await tester.tap(find.text('确认导入（1）'));
      await tester.pumpAndSettle();

      expect(holder.result, isNotNull);
      expect(holder.result!.candidateExchangeRates, hasLength(1));
      expect(holder.result!.candidateExchangeRates.single.rateToBase, 7.2);
      expect(controller.exchangeRates, isEmpty);
    });

    testWidgets('渲染待导入交易，可排除后确认返回子集', (tester) async {
      final controller = await makeController();
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_csv),
      );
      final holder = await _openPreview(tester, controller, plan);

      // 两笔交易都渲染。
      expect(find.text('测试餐饮'), findsOneWidget);
      expect(find.text('测试交通'), findsOneWidget);
      // 初始确认按钮：全部 2 笔。
      expect(find.text('确认导入（2）'), findsOneWidget);

      // 点第一笔（测试餐饮）排除 → 变 1 笔。
      await tester.tap(find.text('测试餐饮'));
      await tester.pumpAndSettle();
      expect(find.text('确认导入（1）'), findsOneWidget);

      // 确认导入，返回被保留的那一笔。
      await tester.tap(find.text('确认导入（1）'));
      await tester.pumpAndSettle();
      expect(holder.result, isNotNull);
      expect(holder.result!.entries, hasLength(1));
      expect(holder.result!.entries.single.note, '打车');
    });

    testWidgets('显式退款随原支出一起返回，不计入确认笔数', (tester) async {
      final controller = await makeController();
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_refundCsv),
      );
      final holder = await _openPreview(tester, controller, plan);

      expect(find.text('确认导入（1）'), findsOneWidget);
      await tester.tap(find.text('确认导入（1）'));
      await tester.pumpAndSettle();

      expect(holder.result, isNotNull);
      expect(holder.result!.entries, hasLength(2));
      final expense = holder.result!.entries.singleWhere(
        (entry) => entry.type == EntryType.expense,
      );
      final refund = holder.result!.entries.singleWhere(
        (entry) => entry.type == EntryType.refund,
      );
      expect(refund.refundOf, expense.id);
      expect(refund.amount, 4000);
      expect(refund.accountAmount, 4000);
      expect(refund.baseAmount, 4000);
      expect(refund.settledAt, DateTime(2026, 2, 6));
    });

    testWidgets('纯账户导入：展示账户与余额，可用「账户」按钮确认', (tester) async {
      final controller = await makeController();
      final bytes = _tallyBytes(<String, Object?>{
        'assets': <Object?>[
          <String, Object?>{'id': 1, 'name': '妈妈', 'amount': 2000.0, 'type': 2},
        ],
        'records': <Object?>[],
      });
      final plan = controller.parsePlatformImport(ImportPlatform.tally, bytes);
      final holder = await _openPreview(tester, controller, plan);

      // 账户区默认展开，账户名与余额都可见。
      expect(find.text('妈妈'), findsOneWidget);
      expect(find.textContaining('2000'), findsWidgets);

      // 无交易时确认按钮为「账户」变体。
      final confirm = find.textContaining('个账户');
      expect(confirm, findsWidgets);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(holder.result, isNotNull);
      expect(holder.result!.entries, isEmpty);
      expect(holder.result!.alwaysCreateAccountIds, isNotEmpty);
    });

    testWidgets('映射区把新账户整体映射到现有账户（批量生效）', (tester) async {
      final controller = await makeController();
      final cash = Account(
        id: 'cash1',
        bookId: controller.activeBook.id,
        name: '现金',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 0,
        iconCode: 'wallet',
        note: '',
        includeInAssets: true,
        hidden: false,
      );
      controller.addAccount(cash);
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_mapCsv),
      );
      // 两笔都引用同一个新账户「新钱包甲」。
      expect(plan.newAccounts.where((a) => a.name == '新钱包甲'), hasLength(1));

      final holder = await _openPreview(tester, controller, plan);

      // 展开「导入账户」映射区，点开唯一的账户行，映射到现有「现金」。
      await tester.tap(find.text('导入账户'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.unfold_more));
      await tester.pumpAndSettle();
      await tester.tap(find.text('现金'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('确认导入（2）'));
      await tester.pumpAndSettle();

      expect(holder.result, isNotNull);
      // 两笔都被整体改到现有「现金」账户。
      expect(
        holder.result!.entries.every((e) => e.accountId == 'cash1'),
        isTrue,
      );
    });

    testWidgets('同一账单再次导入时默认排除疑似重复交易', (tester) async {
      final controller = await makeController();
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_csv),
      );
      final applied = await controller.applyImportEntries(
        entries: plan.entries,
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
      );
      expect(applied, isTrue);

      await _openPreview(tester, controller, plan);

      expect(find.textContaining('疑似已导入'), findsOneWidget);
      // 两笔都默认排除，确认按钮应显示「未选择」而不是可导入 2 笔。
      expect(find.text('确认导入（2）'), findsNothing);
    });

    testWidgets('异币种账户不出现在映射候选里', (tester) async {
      final controller = await makeController();
      final cash = Account(
        id: 'cash1',
        bookId: controller.activeBook.id,
        name: '现金',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 0,
        iconCode: 'wallet',
        note: '',
        includeInAssets: true,
        hidden: false,
        currencyCode: controller.activeBook.baseCurrencyCode,
      );
      controller.addAccount(cash);
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(
          '日期,类型,金额,分类,账户,转入账户,备注,币种,账户金额,本位币金额,账户币种\n'
          '2026-02-01,支出,10,测试餐饮,美元钱包,,a,USD,10,72,USD\n',
        ),
      );
      expect(plan.newAccounts.single.currencyCode, 'USD');

      await _openPreview(tester, controller, plan);
      await tester.tap(find.text('导入账户'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.unfold_more));
      await tester.pumpAndSettle();

      expect(find.text('现金'), findsNothing, reason: 'CNY 账户不能承接 USD 计划里的原币金额');
      expect(find.text('新建此账户'), findsOneWidget);
    });

    testWidgets('缺失分类兜底「未分类」：分类映射区默认展开、可整体映射到现有分类', (tester) async {
      final controller = await makeController();
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_noCategoryCsv),
      );
      expect(
        plan.newCategories.single.key,
        uncategorizedCategoryKey(EntryType.expense),
      );

      final holder = await _openPreview(tester, controller, plan);

      // 分类映射区默认展开：无需点开卡片即可见「未分类」映射行的选择控件
      // （账户映射卡此时是折叠的，页面上仅这一处 unfold_more）。
      expect(find.text('导入分类'), findsOneWidget);
      expect(find.byIcon(Icons.unfold_more), findsOneWidget);

      // 点开「未分类」映射行，整体映射到现有「餐饮」分类。
      await tester.tap(find.byIcon(Icons.unfold_more));
      await tester.pumpAndSettle();
      await tester.tap(find.text('餐饮'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('确认导入（2）'));
      await tester.pumpAndSettle();

      final food = controller.categories.firstWhere((c) => c.label == '餐饮');
      expect(holder.result, isNotNull);
      expect(
        holder.result!.entries.every((e) => e.categoryId == food.id),
        isTrue,
      );
    });

    testWidgets('映射区可给新账户改名', (tester) async {
      final controller = await makeController();
      final plan = controller.parsePlatformImport(
        ImportPlatform.csvTemplate,
        _csvBytes(_mapCsv),
      );
      final provisionalId = plan.newAccounts
          .firstWhere((a) => a.name == '新钱包甲')
          .id;

      final holder = await _openPreview(tester, controller, plan);

      await tester.tap(find.text('导入账户'));
      await tester.pumpAndSettle();
      // 点改名图标 → 弹窗输入新名。
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '我的钱包');
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('确认导入（2）'));
      await tester.pumpAndSettle();

      expect(holder.result, isNotNull);
      expect(
        holder.result!.candidateAccounts
            .firstWhere((a) => a.id == provisionalId)
            .name,
        '我的钱包',
      );
    });
  });

  group('Tally 导入：账户余额与无流水账户落库', () {
    Uint8List sampleBackup() => _tallyBytes(<String, Object?>{
      'assets': <Object?>[
        <String, Object?>{
          'id': 1,
          'name': '微信余额',
          'amount': 1035.18,
          'type': 0,
        },
        <String, Object?>{'id': 2, 'name': 'qq钱包', 'amount': 0, 'type': 0},
        <String, Object?>{'id': 3, 'name': '妈妈', 'amount': 2000.0, 'type': 2},
      ],
      'records': <Object?>[
        <String, Object?>{
          'date': DateTime(2026, 7, 5, 12).millisecondsSinceEpoch,
          'type': 1,
          'amount': 2996.17,
          'category': '工资',
          'assetId': 1,
          'note': '',
        },
        <String, Object?>{
          'date': DateTime(2026, 7, 5, 13).millisecondsSinceEpoch,
          'type': 0,
          'amount': 1960.99,
          'category': '购物',
          'assetId': 1,
          'note': '',
        },
      ],
    });

    test('只有账户、没有交易也能导入（standaloneAccountIds 非空）', () async {
      final controller = await makeController();
      final bytes = _tallyBytes(<String, Object?>{
        'assets': <Object?>[
          <String, Object?>{'id': 1, 'name': '现金', 'amount': 500.0, 'type': 0},
          <String, Object?>{'id': 2, 'name': '花呗', 'amount': 300.0, 'type': 1},
        ],
        'records': <Object?>[],
      });
      final plan = controller.parsePlatformImport(ImportPlatform.tally, bytes);
      expect(plan.importedCount, 0);
      expect(plan.standaloneAccountIds, isNotEmpty);
      expect(
        plan.newAccounts.map((a) => a.name),
        containsAll(<String>['现金', '花呗']),
      );

      // 空交易 + 独立账户：applyImportEntries 仍创建账户。
      await controller.applyImportEntries(
        entries: const <LedgerEntry>[],
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
        alwaysCreateAccountIds: plan.standaloneAccountIds,
      );
      final cash = controller.accounts.firstWhere((a) => a.name == '现金');
      expect(controller.accountBalance(cash), 50000);
      final huabei = controller.accounts.firstWhere((a) => a.name == '花呗');
      expect(controller.accountBalance(huabei), -30000);
    });

    test('落库后账户余额对齐 Tally，无流水账户也被创建', () async {
      final controller = await makeController();
      final plan = controller.parsePlatformImport(
        ImportPlatform.tally,
        sampleBackup(),
      );
      final result = ImportPreviewResult(
        entries: plan.entries,
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
        alwaysCreateAccountIds: plan.standaloneAccountIds,
      );
      await controller.applyImportEntries(
        entries: result.entries,
        candidateAccounts: result.candidateAccounts,
        candidateCategories: result.candidateCategories,
        alwaysCreateAccountIds: result.alwaysCreateAccountIds,
      );

      final wechat = controller.accounts.firstWhere((a) => a.name == '微信余额');
      expect(controller.accountBalance(wechat), 103518);
      // 无流水的账户也被创建。
      final qq = controller.accounts.firstWhere((a) => a.name == 'qq钱包');
      expect(controller.accountBalance(qq), 0);
      final mama = controller.accounts.firstWhere((a) => a.name == '妈妈');
      expect(controller.accountBalance(mama), 200000);
    });
  });

  group('EntryDetailPage.draft（草稿编辑不落库）', () {
    testWidgets('编辑后返回修改草稿，账本不变', (tester) async {
      final controller = await makeController();
      final account = Account(
        id: 'acc_x',
        bookId: controller.activeBook.id,
        name: '测试账户',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 0,
        iconCode: 'wallet',
        note: '',
        includeInAssets: true,
        hidden: false,
      );
      controller.addAccount(account);
      // 临时（未落库）分类，经 extraCategories 传入草稿编辑页解析。
      const category = Category(
        bookId: defaultLedgerBookId,
        id: 'cat_x',
        label: '测试类',
        type: EntryType.expense,
        iconCode: 'category',
      );
      final entry = LedgerEntry(
        id: 'draft_1',
        bookId: controller.activeBook.id,
        type: EntryType.expense,
        amount: 4200,
        categoryId: category.id,
        accountId: account.id,
        note: '原备注',
        occurredAt: DateTime(2026, 2, 3, 9, 0),
      );
      final before = controller.entries.length;
      LedgerEntry? popped;
      await tester.pumpWidget(
        VeriFinScope(
          controller: controller,
          child: zhMaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      popped = await Navigator.of(context).push<LedgerEntry>(
                        MaterialPageRoute<LedgerEntry>(
                          builder: (_) => EntryDetailPage.draft(
                            entry: entry,
                            extraCategories: const <Category>[category],
                          ),
                        ),
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // 预填了原备注。
      expect(find.text('原备注'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('entry_note_field')), '改后备注');
      await tester.ensureVisible(find.byKey(const Key('save_entry_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_entry_button')));
      await tester.pumpAndSettle();

      expect(popped, isNotNull);
      expect(popped!.id, 'draft_1');
      expect(popped!.note, '改后备注');
      expect(popped!.amount, 4200);
      // 未落库：账本交易数不变。
      expect(controller.entries.length, before);
    });

    testWidgets('临时标签（导入待新建）在草稿页显示标签名而非「添加标签」', (tester) async {
      final controller = await makeController();
      // 交易引用一个尚未落库的临时标签 id，经 extraTags 传入草稿页解析。
      const provisional = Tag(
        bookId: defaultLedgerBookId,
        id: 'tag_x',
        label: '代购',
      );
      final entry = LedgerEntry(
        id: 'draft_tag',
        bookId: controller.activeBook.id,
        type: EntryType.expense,
        amount: 2000,
        categoryId: '',
        accountId: '',
        note: '',
        occurredAt: DateTime(2026, 3, 1, 9, 0),
        tagIds: const <String>['tag_x'],
      );
      await tester.pumpWidget(
        VeriFinScope(
          controller: controller,
          child: zhMaterialApp(
            home: EntryDetailPage.draft(
              entry: entry,
              extraTags: const <Tag>[provisional],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // 标签入口在「更多信息」中；打开现有选择器后，临时标签仍按名称展示。
      await tester.scrollUntilVisible(
        find.byKey(const Key('entry_metadata_tags')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('entry_metadata_tags')));
      await tester.pumpAndSettle();
      expect(find.text('代购'), findsOneWidget);
    });
  });
}
