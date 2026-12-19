import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:verifin/app/common_widgets.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/veri_fin_scope.dart';
import 'package:verifin/data/app_database.dart';
import 'package:verifin/data/ledger_repository.dart';
import 'package:verifin/pages/assets_pages.dart';
import 'package:verifin/local_storage/local_storage.dart';

import 'support/in_memory_ledger_repository.dart';
import 'support/test_harness.dart';

/// 代码审查后补的回归护栏：
/// 1. 导入/恢复是分类与标签自愈的现实入口（幽灵同名分类、悬空引用必须被收进
///    「未分类」/摘除，而不是让页面把交易显示成「已删除分类」）；
/// 2. 阻塞进度弹窗只能关闭自己的路由，任务期间用户推入的页面不能被一起弹掉；
/// 3. 新建账户的保存动作防连点，双击只能创建一个账户。
void main() {
  useTestDatabases();

  testWidgets('导入备份时自愈悬空分类/标签与重复同名分类', (tester) async {
    final controller = await makeController();
    final backup = <String, Object?>{
      'app': 'verifin',
      'version': 6,
      'data': <String, Object?>{
        'ledgerBooks': <Object?>[
          <String, Object?>{
            'id': defaultLedgerBookId,
            'name': '测试账本',
            'createdAt': '2026-01-01T00:00:00.000',
            'isDefault': true,
            'baseCurrencyCode': 'CNY',
            'currencySetupStatus': 'confirmed',
          },
        ],
        'activeBookId': defaultLedgerBookId,
        'accounts': <Object?>[
          <String, Object?>{
            'id': 'cash',
            'bookId': defaultLedgerBookId,
            'name': '现金',
            'type': 'cash',
            'initialBalance': 0,
            'currencyCode': 'CNY',
          },
        ],
        // 两条同名同类型顶级分类（唯一索引会在导入落库时冲突，必须先自愈折叠）；
        // 另有一条 parentId 指向不存在父级的子分类。
        'categories': <Object?>[
          <String, Object?>{
            'id': 'cat_a',
            'bookId': defaultLedgerBookId,
            'label': '餐饮',
            'type': 'expense',
            'iconCode': 'dining',
            'sortOrder': 0,
          },
          <String, Object?>{
            'id': 'cat_b',
            'bookId': defaultLedgerBookId,
            'label': '餐饮',
            'type': 'expense',
            'iconCode': 'dining',
            'sortOrder': 1,
          },
          <String, Object?>{
            'id': 'orphan_child',
            'bookId': defaultLedgerBookId,
            'label': '咖啡',
            'type': 'expense',
            'iconCode': 'dining',
            'sortOrder': 2,
            'parentId': 'missing_parent',
          },
        ],
        'entries': <Object?>[
          <String, Object?>{
            'id': 'e_ghost_category',
            'bookId': defaultLedgerBookId,
            'type': 'expense',
            'amount': 1000,
            'baseAmount': 1000,
            'accountAmount': 1000,
            'currencyCode': 'CNY',
            'categoryId': 'missing_category',
            'accountId': 'cash',
            'note': '',
            'occurredAt': '2026-01-02',
            'tagIds': <String>['missing_tag'],
          },
          <String, Object?>{
            'id': 'e_dup_category',
            'bookId': defaultLedgerBookId,
            'type': 'expense',
            'amount': 2000,
            'baseAmount': 2000,
            'currencyCode': 'CNY',
            'categoryId': 'cat_b',
            'accountId': 'cash',
            'note': '',
            'occurredAt': '2026-01-03',
          },
        ],
      },
    };
    await controller.importDataJson(jsonEncode(backup));

    final categoryIds = controller.categories.map((c) => c.id).toSet();
    for (final entry in controller.entries) {
      expect(
        categoryIds.contains(entry.categoryId),
        isTrue,
        reason: '交易 ${entry.id} 的分类必须在本账本存在，不能被展示成「已删除分类」',
      );
      expect(entry.tagIds, isEmpty, reason: '悬空标签引用必须被摘除');
    }
    final ghost = controller.entries.singleWhere(
      (entry) => entry.id == 'e_ghost_category',
    );
    expect(
      controller.categoryById(ghost.categoryId).key,
      'uncategorized_expense',
      reason: '未知分类应归入本账本的「未分类」兜底',
    );
    // 同名重复被折叠成一条；孤儿子分类重挂为顶级而不是丢 Parent 后崩。
    final dining = controller.categories.where(
      (category) =>
          category.label == '餐饮' && category.type == EntryType.expense,
    );
    expect(dining, hasLength(1));
    final coffee = controller.categories.singleWhere(
      (category) => category.label == '咖啡',
    );
    expect(coffee.parentId, isNull);
    controller.dispose();
  });

  testWidgets('阻塞进度弹窗只关闭自己的路由，不误关任务期间推入的页面', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      zhMaterialApp(
        home: Builder(
          builder: (innerContext) {
            context = innerContext;
            return const Scaffold(body: Text('第一页'));
          },
        ),
      ),
    );
    final completer = Completer<String>();
    final resultFuture = runWithVeriLoadingDialog<String>(
      context: context,
      message: '处理中',
      task: () => completer.future,
    );
    await tester.pump();
    expect(find.byType(SolidDialog), findsOneWidget);

    // 任务还没结束时，用户/回调在弹窗之上推入另一个页面。
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('第二页')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsOneWidget);

    completer.complete('完成');
    expect(await resultFuture, '完成');
    await tester.pumpAndSettle();
    expect(find.byType(SolidDialog), findsNothing, reason: '进度弹窗应关闭');
    expect(find.text('第二页'), findsOneWidget, reason: '任务期间推入的页面不能被一起弹掉');
  });

  testWidgets('新建账户保存按钮防连点：双击只创建一个账户', (tester) async {
    final controller = await makeController();
    await tester.pumpWidget(
      VeriFinScope(
        controller: controller,
        child: zhMaterialApp(home: const AddAccountPage()),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, '防连点账户');
    await tester.pump();

    final saveButton = find.byIcon(Icons.save_outlined);
    expect(saveButton, findsOneWidget);
    // 同一帧内点两次：第二次必须在 `_saving` 守卫处被吞掉。
    await tester.tap(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(
      controller.accounts.where((account) => account.name == '防连点账户'),
      hasLength(1),
    );
    controller.dispose();
  });

  test('全新库播种走单事务：中途失败不留下半套账本/账户/分类', () async {
    final db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final repository = SqliteLedgerRepository(db);
    // 分类唯一索引 (book_id,label,type,IFNULL(parent_id,'')) 在事务内触发失败：
    // 如果 replaceAllLedgerData 不是单事务，books/accounts 会先落库留下半初始化库。
    await expectLater(
      repository.replaceAllLedgerData(
        LedgerDataSnapshot(
          books: <LedgerBook>[
            LedgerBook(
              id: defaultLedgerBookId,
              name: '默认账本',
              createdAt: DateTime(2026),
              isDefault: true,
            ),
          ],
          accounts: const <Account>[],
          accountGroups: const <AccountGroup>[],
          categories: <Category>[
            const Category(
              id: 'cat_a',
              bookId: defaultLedgerBookId,
              label: '餐饮',
              type: EntryType.expense,
              iconCode: 'dining',
            ),
            const Category(
              id: 'cat_b',
              bookId: defaultLedgerBookId,
              label: '餐饮',
              type: EntryType.expense,
              iconCode: 'dining',
            ),
          ],
          tags: const <Tag>[],
          attachments: const <Attachment>[],
          entries: const <LedgerEntry>[],
          recurringRules: const <RecurringRule>[],
          monthlyBudgets: const <String, int>{},
          categoryBudgets: const <String, int>{},
          dailyBudgets: const <String, int>{},
        ),
      ),
      throwsA(anything),
    );
    expect(await repository.loadBooks(), isEmpty, reason: '失败必须整体回滚');
    expect(await repository.loadCategories(), isEmpty, reason: '失败必须整体回滚');
  });

  test('导入事务未提交前，Controller 仍暴露旧的完整账目状态', () async {
    final gate = Completer<void>();
    final repository = _DelayedReplaceRepository(gate);
    final controller = await createTestController(
      LocalKeyValueStore(),
      repository: repository,
    );
    final bookId = controller.activeBook.id;
    controller.addEntry(
      LedgerEntry(
        id: 'old_entry',
        bookId: bookId,
        type: EntryType.expense,
        amount: 1000,
        baseAmount: 1000,
        accountAmount: 1000,
        categoryId: controller.categoriesForType(EntryType.expense).first.id,
        accountId: '',
        note: '旧数据',
        occurredAt: DateTime(2026, 1, 1),
      ),
    );

    final backup = <String, Object?>{
      'app': 'verifin',
      'version': 6,
      'data': <String, Object?>{
        'ledgerBooks': <Object?>[
          <String, Object?>{
            'id': bookId,
            'name': controller.activeBook.name,
            'createdAt': '2026-01-01T00:00:00.000',
            'isDefault': true,
            'baseCurrencyCode': 'CNY',
            'currencySetupStatus': 'confirmed',
          },
        ],
        'activeBookId': bookId,
        'entries': <Object?>[
          <String, Object?>{
            'id': 'imported_entry',
            'bookId': bookId,
            'type': 'expense',
            'amount': 2000,
            'baseAmount': 2000,
            'currencyCode': 'CNY',
            'categoryId': '',
            'accountId': '',
            'note': '导入数据',
            'occurredDate': '2026-02-01',
          },
        ],
      },
    };
    Object? importError;
    repository.arm();
    final importing = controller.importDataJson(jsonEncode(backup));
    unawaited(
      importing.catchError((Object error) {
        importError = error;
      }),
    );
    for (var i = 0; i < 200; i++) {
      if (repository.replaceStarted || importError != null) break;
      await Future<void>.delayed(Duration.zero);
    }
    expect(importError, isNull, reason: '导入在提交前异常：$importError');
    expect(repository.replaceStarted, isTrue);
    // replaceAllLedgerData 已进入但事务尚未提交：内存里必须还是旧账目，
    // 不能让备份/小组件读到「新账目已生效、库里还是旧数据」的中间态。
    expect(controller.entries.single.id, 'old_entry');
    gate.complete();
    await importing;
    expect(controller.entries.single.id, 'imported_entry');
    controller.dispose();
  });
}

/// 包一层内存仓储，让整账本替换挂起，用于检查导入提交前窗口。
class _DelayedReplaceRepository extends InMemoryLedgerRepository {
  _DelayedReplaceRepository(this._gate);

  final Completer<void> _gate;
  bool replaceStarted = false;
  bool _armed = false;

  /// 构造 Controller 时也会用 replaceAllLedgerData 播种默认数据，必须等
  /// 创建完成后再让后续整替挂起。
  void arm() => _armed = true;

  @override
  Future<void> replaceAllLedgerData(LedgerDataSnapshot snapshot) async {
    if (!_armed) {
      return super.replaceAllLedgerData(snapshot);
    }
    replaceStarted = true;
    await _gate.future;
    return super.replaceAllLedgerData(snapshot);
  }
}
