import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/data/app_database.dart';
import 'package:verifin/data/ledger_repository.dart';

/// 迁移矩阵测试：从每一个历史版本起步升级到最新 schema，断言
/// ① 升级后的库结构与全新建库（onCreate）完全一致——抓「迁移段忘加列/表，
///    与 _schemaCurrent 漂移」这类只坑老用户的 bug；
/// ② v1 时代写入的数据完整幸存，新增列回落到预期默认值。
///
/// 中间版本库的构造方式：真实 v1 建表语句（下方冻结副本）+ 经
/// [AppDatabase.migrations] 逐段推进到目标版本——不在测试里手抄各版本 schema，
/// 避免测试自身与迁移代码漂移。
///
/// **v1 建表语句是历史事实的冻结副本（提交 65d14cd），永远不要改它**；
/// 新版本 schema 变更只体现在迁移段与 _schemaCurrent 里。
const List<String> _schemaV1 = <String>[
  '''
  CREATE TABLE ledger_books (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    is_default INTEGER NOT NULL,
    sort_order INTEGER NOT NULL
  )
  ''',
  '''
  CREATE TABLE entries (
    id TEXT PRIMARY KEY,
    book_id TEXT NOT NULL,
    type TEXT NOT NULL,
    amount REAL NOT NULL,
    category_id TEXT NOT NULL,
    account_id TEXT NOT NULL,
    to_account_id TEXT,
    note TEXT NOT NULL,
    occurred_at INTEGER NOT NULL
  )
  ''',
  'CREATE INDEX idx_entries_book ON entries (book_id)',
  'CREATE INDEX idx_entries_occurred ON entries (occurred_at)',
  '''
  CREATE TABLE accounts (
    id TEXT PRIMARY KEY,
    book_id TEXT NOT NULL,
    name TEXT NOT NULL,
    type TEXT NOT NULL,
    group_id TEXT,
    initial_balance REAL NOT NULL,
    icon_code TEXT NOT NULL,
    note TEXT NOT NULL,
    include_in_assets INTEGER NOT NULL,
    hidden INTEGER NOT NULL,
    card_last4 TEXT NOT NULL,
    sort_order INTEGER NOT NULL
  )
  ''',
  'CREATE INDEX idx_accounts_book ON accounts (book_id)',
  '''
  CREATE TABLE account_groups (
    id TEXT PRIMARY KEY,
    book_id TEXT NOT NULL,
    name TEXT NOT NULL,
    icon_code TEXT NOT NULL,
    sort_order INTEGER NOT NULL
  )
  ''',
  'CREATE INDEX idx_account_groups_book ON account_groups (book_id)',
  '''
  CREATE TABLE categories (
    id TEXT PRIMARY KEY,
    label TEXT NOT NULL,
    type TEXT NOT NULL,
    icon_code TEXT NOT NULL,
    sort_order INTEGER NOT NULL
  )
  ''',
  '''
  CREATE TABLE monthly_budgets (
    scope_key TEXT PRIMARY KEY,
    amount REAL NOT NULL
  )
  ''',
  '''
  CREATE TABLE category_budgets (
    scope_key TEXT PRIMARY KEY,
    amount REAL NOT NULL
  )
  ''',
];

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory tempDir;
  late Map<String, Object?> freshSchema;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('verifin_migration_');
    // 全新建库的结构基线：迁移后的老库必须与它逐表逐列一致。
    final fresh = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    freshSchema = await _describeSchema(fresh.db);
    await fresh.close();
  });

  tearDownAll(() async {
    await tempDir.delete(recursive: true);
  });

  test('迁移注册表覆盖 2..schemaVersion 的每个版本', () {
    for (var version = 2; version <= AppDatabase.schemaVersion; version++) {
      expect(
        AppDatabase.migrations.containsKey(version),
        isTrue,
        reason: '缺少升级到 v$version 的迁移段：提升 schemaVersion 时必须同步注册',
      );
    }
  });

  test('超长备注：v20/v21 迁移不整行读取用户文本（Issue 134）', () async {
    final path = '${tempDir.path}/oversized_note.db';
    final raw = await databaseFactoryFfi.openDatabase(path);
    for (final statement in _schemaV1) {
      await raw.execute(statement);
    }
    await _seedV1Data(raw);
    for (var version = 2; version <= 19; version++) {
      await AppDatabase.migrations[version]!(raw);
    }
    // 1M 个中文字符约 3MB UTF-8，超过 Android CursorWindow 的 2MB 单行上限。
    final hugeNote = '长' * 1000000;
    await raw.update('entries', <String, Object?>{
      'note': hugeNote,
    }, where: "id = 'e1'");
    await raw.execute('PRAGMA user_version = 19');

    // 直接经迁移注册表跑 v20/v21，并用守卫库禁掉 `SELECT *`：
    // ffi 没有 CursorWindow 语义，这样才能在 CI 里锁住「不得整行读取」。
    final guarded = _NoSelectAllDatabase(raw);
    await AppDatabase.migrations[20]!(guarded);
    await AppDatabase.migrations[21]!(guarded);

    final row = (await raw.query(
      'entries',
      columns: const <String>['note', 'amount'],
      where: "id = 'e1'",
    )).single;
    expect(row['note'], hugeNote);
    expect(row['amount'], 2550);
    await raw.close();
  });

  for (var start = 1; start < AppDatabase.schemaVersion; start++) {
    test('v$start 起步升级到最新：结构与全新库一致、数据完整幸存', () async {
      final path = '${tempDir.path}/from_v$start.db';

      // 1) 造真实 v1 库并写入代表性数据（只用 v1 时代存在的列）。
      final raw = await databaseFactoryFfi.openDatabase(path);
      for (final statement in _schemaV1) {
        await raw.execute(statement);
      }
      await _seedV1Data(raw);

      // 2) 经迁移注册表逐段推进到 start 版本，标记 user_version 供重开时续跑。
      for (var version = 2; version <= start; version++) {
        await AppDatabase.migrations[version]!(raw);
      }
      await raw.execute('PRAGMA user_version = $start');
      await raw.close();

      // 3) 正常打开：触发 start → schemaVersion 的剩余迁移。
      final app = await AppDatabase.open(
        factory: databaseFactoryFfi,
        path: path,
      );

      // 4) 结构等价：表清单、每表列（名/类型/非空/主键）、索引清单。
      expect(await _describeSchema(app.db), freshSchema);

      // 5) 数据幸存 + 新增列回落默认值。
      final repo = SqliteLedgerRepository(app);

      final entries = await repo.loadEntries();
      expect(entries, hasLength(4));
      final lunch = entries.singleWhere((e) => e.id == 'e1');
      expect(lunch.amount, 2550);
      expect(lunch.note, '午饭');
      // 旧 epoch 毫秒迁移后仍是同一本地日历日与时刻，不因时区解释改变日期。
      expect(lunch.occurredAt, DateTime(2026, 1, 10, 12));
      expect(lunch.fee, 0);
      expect(lunch.reimbursable, isFalse);
      // v17 新增列：旧交易一律回落「照常计入预算」。
      expect(lunch.excludedFromBudget, isFalse);
      expect(lunch.refundedAmount, 0);
      expect(lunch.refundOf, isNull);
      expect(lunch.settledAt, isNull);
      expect(lunch.tagIds, isEmpty);
      expect(lunch.currencyCode, 'CNY');
      expect(lunch.accountAmount, 2550);
      expect(lunch.toAccountAmount, isNull);
      expect(lunch.baseAmount, 2550);
      expect(lunch.conversionSource, ConversionSource.legacy);
      final transfer = entries.singleWhere((entry) => entry.id == 'e4');
      expect(transfer.currencyCode, 'CNY');
      expect(transfer.accountAmount, 5000);
      expect(transfer.toAccountAmount, 5000);
      expect(transfer.baseAmount, 0);
      expect(transfer.conversionSource, ConversionSource.legacy);

      // v10 去重：两个「餐饮」合并为一个，引用它们的交易统一指向保留者。
      final categories = await repo.loadCategories();
      expect(categories, hasLength(2));
      final dinnerCategory = entries.singleWhere((e) => e.id == 'e2');
      expect(dinnerCategory.categoryId, lunch.categoryId);

      final account = (await repo.loadAccounts()).single;
      expect(account.cardNumber, '');
      // v12 迁移给旧账户默认「不跟随」，与全新账户的默认 true 有意不同。
      expect(account.cardLast4Follows, isFalse);
      expect(account.creditLimit, isNull);
      expect(account.statementDay, isNull);
      expect(account.dueDay, isNull);
      expect(account.currencyCode, 'CNY');
      expect(account.iconCode, 'asset:payment_006');

      final book = (await repo.loadBooks()).single;
      expect(book.name, '日常账本');
      expect(book.baseCurrencyCode, 'CNY');
      expect(book.currencySetupStatus, CurrencySetupStatus.legacyUnconfirmed);
      expect((await repo.loadAccountGroups()).single.name, '资金');
      final groupColumns = await app.db.rawQuery(
        'PRAGMA table_info(account_groups)',
      );
      expect(
        groupColumns.map((row) => row['name']),
        isNot(contains('icon_code')),
      );
      expect(await repo.loadMonthlyBudgets(), {'default:2026-01': 300000});
      expect(await repo.loadCategoryBudgets(), {'default:cat-a': 50000});
      expect(await repo.loadDailyBudgets(), isEmpty);
      expect(await repo.loadTags(), isEmpty);
      expect(await repo.loadAttachments(), isEmpty);
      expect(await repo.loadRecurringRules(), isEmpty);
      expect(await repo.loadExchangeRates(), isEmpty);

      await app.close();
    });
  }

  test('v13 周期规则升级后补齐 CNY 金额模板与固定汇率策略', () async {
    final path = '${tempDir.path}/v13_recurring.db';
    final raw = await databaseFactoryFfi.openDatabase(path);
    for (final statement in _schemaV1) {
      await raw.execute(statement);
    }
    for (var version = 2; version <= 13; version++) {
      await AppDatabase.migrations[version]!(raw);
    }
    await raw.insert('recurring_rules', <String, Object?>{
      'id': 'rule-old',
      'book_id': 'default',
      'type': 'transfer',
      'amount': 66.6,
      'category_id': 'cat-a',
      'account_id': 'acc-1',
      'to_account_id': 'acc-2',
      'note': '旧转账规则',
      'frequency': 'monthly',
      'start_date': DateTime(2026, 1, 1).millisecondsSinceEpoch,
      'next_run_date': DateTime(2026, 2, 1).millisecondsSinceEpoch,
      'active': 1,
      'sort_order': 0,
    });
    await raw.execute('PRAGMA user_version = 13');
    await raw.close();

    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final rule = (await SqliteLedgerRepository(
      app,
    ).loadRecurringRules()).single;
    expect(rule.currencyCode, 'CNY');
    expect(rule.accountAmount, 6660);
    expect(rule.toAccountAmount, 6660);
    expect(rule.baseAmount, 0);
    expect(rule.ratePolicy, RecurringRatePolicy.fixedAmounts);
    await app.close();
  });

  test('v18 → v19：全局分类/标签按每个账本各复制一份并改写引用', () async {
    final path = '${tempDir.path}/v18_book_scope.db';
    final raw = await databaseFactoryFfi.openDatabase(path);
    for (final statement in _schemaV1) {
      await raw.execute(statement);
    }
    for (var version = 2; version <= 18; version++) {
      await AppDatabase.migrations[version]!(raw);
    }
    final when = DateTime(2026, 1, 10, 12).millisecondsSinceEpoch;
    for (final (index, id) in const <String>['default', 'book_b'].indexed) {
      await raw.insert('ledger_books', <String, Object?>{
        'id': id,
        'name': id,
        'created_at': when,
        'is_default': index == 0 ? 1 : 0,
        'sort_order': index,
      });
    }
    // 旧结构：分类/标签是全局的（没有 bookId），「咖啡」是「餐饮」的子分类。
    await raw.insert('categories', <String, Object?>{
      'id': 'dining',
      'label': '餐饮',
      'type': 'expense',
      'icon_code': 'dining',
      'sort_order': 0,
    });
    await raw.insert('categories', <String, Object?>{
      'id': 'coffee',
      'label': '咖啡',
      'type': 'expense',
      'icon_code': 'coffee',
      'sort_order': 1,
      'parent_id': 'dining',
    });
    await raw.insert('tags', <String, Object?>{
      'id': 'tag_meal',
      'label': '工作餐',
      'sort_order': 0,
    });
    for (final bookId in const <String>['default', 'book_b']) {
      await raw.insert('entries', <String, Object?>{
        'id': 'entry_$bookId',
        'book_id': bookId,
        'type': 'expense',
        'amount': 10.0,
        'category_id': 'dining',
        'account_id': '',
        'to_account_id': null,
        'note': '',
        'occurred_at': when,
        'tag_ids': '["tag_meal"]',
      });
    }
    await raw.insert('category_budgets', <String, Object?>{
      'scope_key': 'default:default:dining',
      'amount': 500.0,
    });
    await raw.execute('PRAGMA user_version = 18');
    await raw.close();

    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final repo = SqliteLedgerRepository(app);

    // 每个账本各拿一份完整副本（2 账本 × 2 分类）。
    final categories = await repo.loadCategories();
    expect(categories, hasLength(4));
    final diningByBook = <String, Category>{};
    for (final bookId in const <String>['default', 'book_b']) {
      final bookCategories = categories
          .where((category) => category.bookId == bookId)
          .toList();
      expect(bookCategories, hasLength(2));
      final dining = bookCategories.firstWhere(
        (category) => category.key == 'dining',
      );
      final coffee = bookCategories.firstWhere(
        (category) => category.label == '咖啡',
      );
      // 父级映射到**同一个账本**里的副本。
      expect(coffee.parentId, dining.id);
      // 分类 id 一律随机生成（跨账本不同），语义靠 key 保留。
      expect(dining.key, 'dining');
      expect(coffee.key, isNull);
      diningByBook[bookId] = dining;
    }
    expect(diningByBook['default']!.id, isNot(diningByBook['book_b']!.id));

    // 交易与分类预算的引用改写到各自账本（含预算键）。
    expect(await repo.loadCategoryBudgets(), <String, int>{
      'default:default:${diningByBook['default']!.id}': 50000,
    });

    // 标签同样每账本一份，交易的 tagIds 指向自己账本的那条。
    final tags = await repo.loadTags();
    expect(tags, hasLength(2));
    final tagByBook = <String, Tag>{for (final tag in tags) tag.bookId: tag};
    expect(tagByBook.keys.toSet(), <String>{'default', 'book_b'});
    expect(tagByBook['default']!.id, isNot(tagByBook['book_b']!.id));
    for (final entry in await repo.loadEntries()) {
      expect(
        entry.categoryId,
        diningByBook[entry.bookId]!.id,
        reason: '交易必须指向自己账本的分类副本',
      );
      expect(entry.tagIds, <String>[
        tagByBook[entry.bookId]!.id,
      ], reason: '交易的标签引用必须指向自己账本的标签副本');
    }
    await app.close();
  });

  test('v19 → v20：交易/退款到账/周期规则日期迁移为本地日历日与当日时刻', () async {
    final path = '${tempDir.path}/v19_calendar_dates.db';
    final raw = await databaseFactoryFfi.openDatabase(path);
    for (final statement in _schemaV1) {
      await raw.execute(statement);
    }
    for (var version = 2; version <= 19; version++) {
      await AppDatabase.migrations[version]!(raw);
    }
    final occurred = DateTime(2026, 3, 10, 23, 30, 15);
    final settled = DateTime(2026, 3, 12, 8, 15);
    await raw.insert('entries', <String, Object?>{
      'id': 'entry-date',
      'book_id': 'default',
      'type': 'refund',
      'amount': 12.0,
      'category_id': 'cat-a',
      'account_id': 'acc-1',
      'to_account_id': null,
      'note': '退款',
      'occurred_at': occurred.millisecondsSinceEpoch,
      'settled_at': settled.millisecondsSinceEpoch,
      'refund_of': 'entry-origin',
    });
    await raw.insert('recurring_rules', <String, Object?>{
      'id': 'rule-date',
      'book_id': 'default',
      'type': 'expense',
      'amount': 30.0,
      'category_id': 'cat-a',
      'account_id': 'acc-1',
      'to_account_id': null,
      'note': '房租',
      'frequency': 'monthly',
      'start_date': DateTime(2026, 1, 31, 9, 5).millisecondsSinceEpoch,
      'next_run_date': DateTime(2026, 2, 28, 9, 5).millisecondsSinceEpoch,
      'active': 1,
      'sort_order': 0,
    });
    await raw.execute('PRAGMA user_version = 19');
    await raw.close();

    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final repo = SqliteLedgerRepository(app);
    // 旧行按迁移当时的设备本地时区解释一次，之后不再随时区漂移。
    final entry = (await repo.loadEntries()).single;
    expect(entry.occurredAt, occurred);
    expect(entry.settledAt, DateTime(2026, 3, 12));
    final rule = (await repo.loadRecurringRules()).single;
    expect(rule.startDate, DateTime(2026, 1, 31));
    expect(rule.nextRunDate, DateTime(2026, 2, 28));

    // 落库形态是日历日键 + 当日秒偏移，而不是 epoch 毫秒。
    final entryRow = (await app.db.query('entries')).single;
    expect(entryRow['occurred_date'], '2026-03-10');
    expect(entryRow['occurred_time'], 23 * 3600 + 30 * 60 + 15);
    expect(entryRow['settled_date'], '2026-03-12');
    expect(entryRow.containsKey('occurred_at'), isFalse);
    final ruleRow = (await app.db.query('recurring_rules')).single;
    expect(ruleRow['start_date'], '2026-01-31');
    expect(ruleRow['next_run_date'], '2026-02-28');
    await app.close();
  });

  test('v20 → v21：REAL 主单位金额迁移为 INTEGER minor unit', () async {
    final path = '${tempDir.path}/v20_minor_units.db';
    final raw = await databaseFactoryFfi.openDatabase(path);
    for (final statement in _schemaV1) {
      await raw.execute(statement);
    }
    for (var version = 2; version <= 20; version++) {
      await AppDatabase.migrations[version]!(raw);
    }
    for (final (id, name, currency) in <(String, String, String)>[
      ('default', '人民币账本', 'CNY'),
      ('book_jpy', '日元账本', 'JPY'),
      ('book_kwd', '第纳尔账本', 'KWD'),
    ]) {
      await raw.insert('ledger_books', <String, Object?>{
        'id': id,
        'name': name,
        'created_at': 1,
        'is_default': id == 'default' ? 1 : 0,
        'base_currency_code': currency,
        'currency_setup_status': 'confirmed',
        'sort_order': 0,
      });
    }
    for (final (id, bookId, currency, initial)
        in <(String, String, String, double)>[
          ('acc_cny', 'default', 'CNY', 123.45),
          ('acc_usd', 'default', 'USD', 10),
          ('acc_jpy', 'book_jpy', 'JPY', 1000),
          ('acc_kwd', 'book_kwd', 'KWD', 1.234),
        ]) {
      await raw.insert('accounts', <String, Object?>{
        'id': id,
        'book_id': bookId,
        'name': id,
        'type': 'cash',
        'group_id': null,
        'initial_balance': initial,
        'currency_code': currency,
        'icon_code': 'wallet',
        'note': '',
        'include_in_assets': 1,
        'hidden': 0,
        'card_last4': '',
        'card_number': '',
        'card_last4_follows': 1,
        'credit_limit': id == 'acc_cny' ? 8000.5 : null,
        'sort_order': 0,
        'statement_day': null,
        'due_day': null,
      });
    }
    await raw.insert('entries', <String, Object?>{
      'id': 'e_cny',
      'book_id': 'default',
      'type': 'expense',
      'amount': 25.5,
      'currency_code': 'CNY',
      'account_amount': 25.5,
      'to_account_amount': null,
      'base_amount': 25.5,
      'conversion_source': 'identity',
      'category_id': 'cat',
      'account_id': 'acc_cny',
      'to_account_id': null,
      'note': '',
      'occurred_date': '2026-01-01',
      'occurred_time': 0,
      'tag_ids': null,
      'fee': 0.0,
      'reimbursable': 0,
      'excluded_from_budget': 0,
      'refunded_amount': 5.25,
      'refund_of': null,
      'settled_date': null,
    });
    await raw.insert('entries', <String, Object?>{
      'id': 'e_usd',
      'book_id': 'default',
      'type': 'expense',
      'amount': 10.0,
      'currency_code': 'USD',
      'account_amount': 10.0,
      'to_account_amount': null,
      'base_amount': 72.0,
      'conversion_source': 'rateTable',
      'category_id': 'cat',
      'account_id': 'acc_usd',
      'to_account_id': null,
      'note': '',
      'occurred_date': '2026-01-02',
      'occurred_time': 0,
      'tag_ids': null,
      'fee': 0.0,
      'reimbursable': 0,
      'excluded_from_budget': 0,
      'refunded_amount': 0.0,
      'refund_of': null,
      'settled_date': null,
    });
    await raw.insert('recurring_rules', <String, Object?>{
      'id': 'rule_jpy',
      'book_id': 'book_jpy',
      'type': 'expense',
      'amount': 3000.0,
      'currency_code': 'JPY',
      'account_amount': 3000.0,
      'to_account_amount': null,
      'base_amount': 3000.0,
      'rate_policy': 'fixedAmounts',
      'category_id': 'cat',
      'account_id': 'acc_jpy',
      'to_account_id': null,
      'note': '',
      'frequency': 'monthly',
      'start_date': '2026-01-01',
      'next_run_date': '2026-02-01',
      'active': 1,
      'sort_order': 0,
    });
    await raw.insert('monthly_budgets', <String, Object?>{
      'scope_key': 'default:default',
      'amount': 3000.0,
    });
    await raw.insert('category_budgets', <String, Object?>{
      'scope_key': 'book_jpy:default:cat',
      'amount': 5000.0,
    });
    await raw.insert('daily_budgets', <String, Object?>{
      'scope_key': 'book_kwd',
      'amount': 1.5,
    });
    await raw.execute('PRAGMA user_version = 20');
    await raw.close();

    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final repo = SqliteLedgerRepository(app);
    final entries = await repo.loadEntries();
    final cny = entries.singleWhere((entry) => entry.id == 'e_cny');
    expect(cny.amount, 2550);
    expect(cny.accountAmount, 2550);
    expect(cny.baseAmount, 2550);
    expect(cny.refundedBaseAmount, 525);
    final usd = entries.singleWhere((entry) => entry.id == 'e_usd');
    expect(usd.amount, 1000);
    expect(usd.accountAmount, 1000);
    expect(usd.baseAmount, 7200);

    final accounts = await repo.loadAccounts();
    expect(
      accounts.singleWhere((account) => account.id == 'acc_cny').initialBalance,
      12345,
    );
    expect(
      accounts.singleWhere((account) => account.id == 'acc_cny').creditLimit,
      800050,
    );
    expect(
      accounts.singleWhere((account) => account.id == 'acc_jpy').initialBalance,
      1000,
    );
    expect(
      accounts.singleWhere((account) => account.id == 'acc_kwd').initialBalance,
      1234,
    );

    final rule = (await repo.loadRecurringRules()).single;
    expect(rule.amount, 3000);
    expect(rule.accountAmount, 3000);
    expect(rule.baseAmount, 3000);

    expect(await repo.loadMonthlyBudgets(), <String, int>{
      'default:default': 300000,
    });
    expect(await repo.loadCategoryBudgets(), <String, int>{
      'book_jpy:default:cat': 5000,
    });
    expect(await repo.loadDailyBudgets(), <String, int>{'book_kwd': 1500});

    // 列声明类型已是 INTEGER，不再是 REAL。
    for (final (table, column) in const <(String, String)>[
      ('entries', 'amount'),
      ('entries', 'base_amount'),
      ('accounts', 'initial_balance'),
      ('recurring_rules', 'amount'),
      ('monthly_budgets', 'amount'),
    ]) {
      final info = await app.db.rawQuery('PRAGMA table_info($table)');
      final type = info.firstWhere((row) => row['name'] == column)['type'];
      expect(type, 'INTEGER', reason: '$table.$column');
    }
    await app.close();
  });

  test('v15 账户历史图标 code 升级后写回当前 SVG code', () async {
    final path = '${tempDir.path}/v15_account_icons.db';
    final app = await AppDatabase.open(factory: databaseFactoryFfi, path: path);
    final repo = SqliteLedgerRepository(app);
    await repo.saveAccounts(<Account>[
      for (final legacy in const <String>['alipay', 'wechat', 'folder'])
        Account(
          id: 'legacy-$legacy',
          bookId: 'default',
          name: legacy,
          type: AccountType.onlinePayment,
          groupId: null,
          initialBalance: 0,
          iconCode: legacy,
          note: '',
          includeInAssets: true,
          hidden: false,
        ),
    ]);
    await app.db.execute('PRAGMA user_version = 15');
    await app.close();

    final upgraded = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: path,
    );
    final rows = await upgraded.db.query(
      'accounts',
      columns: <String>['id', 'icon_code'],
      orderBy: 'id ASC',
    );
    expect(
      <String, String>{
        for (final row in rows)
          row['id']! as String: row['icon_code']! as String,
      },
      <String, String>{
        'legacy-alipay': 'asset:payment_006',
        'legacy-folder': 'wallet',
        'legacy-wechat': 'asset:payment_004',
      },
    );
    await upgraded.close();
  });
}

/// v1 时代的代表性数据：账本/账户/分组/分类（含一对重复「餐饮」，供 v10 去重
/// 迁移在真实链路上发挥）/四笔交易/两类预算。
Future<void> _seedV1Data(Database db) async {
  final when = DateTime(2026, 1, 10, 12).millisecondsSinceEpoch;
  await db.insert('ledger_books', <String, Object?>{
    'id': 'default',
    'name': '日常账本',
    'created_at': when,
    'is_default': 1,
    'sort_order': 0,
  });
  await db.insert('accounts', <String, Object?>{
    'id': 'acc-1',
    'book_id': 'default',
    'name': '支付宝',
    'type': 'onlinePayment',
    'group_id': null,
    'initial_balance': 100.0,
    'icon_code': 'alipay',
    'note': '',
    'include_in_assets': 1,
    'hidden': 0,
    'card_last4': '',
    'sort_order': 0,
  });
  await db.insert('account_groups', <String, Object?>{
    'id': 'grp-1',
    'book_id': 'default',
    'name': '资金',
    'icon_code': 'wallet',
    'sort_order': 0,
  });
  for (final (index, id) in const <String>['cat-a', 'cat-b'].indexed) {
    await db.insert('categories', <String, Object?>{
      'id': id,
      'label': '餐饮',
      'type': 'expense',
      'icon_code': 'dining',
      'sort_order': index,
    });
  }
  await db.insert('categories', <String, Object?>{
    'id': 'cat-c',
    'label': '工资',
    'type': 'income',
    'icon_code': 'salary',
    'sort_order': 2,
  });
  final entryRows = <(String, String, double, String, String)>[
    ('e1', 'expense', 25.5, 'cat-a', '午饭'),
    ('e2', 'expense', 30.0, 'cat-b', '晚饭'),
    ('e3', 'income', 100.0, 'cat-c', '红包'),
  ];
  for (final (id, type, amount, categoryId, note) in entryRows) {
    await db.insert('entries', <String, Object?>{
      'id': id,
      'book_id': 'default',
      'type': type,
      'amount': amount,
      'category_id': categoryId,
      'account_id': 'acc-1',
      'to_account_id': null,
      'note': note,
      'occurred_at': when,
    });
  }
  await db.insert('entries', <String, Object?>{
    'id': 'e4',
    'book_id': 'default',
    'type': 'transfer',
    'amount': 50.0,
    'category_id': 'cat-a',
    'account_id': 'acc-1',
    'to_account_id': 'acc-2',
    'note': '转账',
    'occurred_at': when,
  });
  await db.insert('monthly_budgets', <String, Object?>{
    'scope_key': 'default:2026-01',
    'amount': 3000.0,
  });
  await db.insert('category_budgets', <String, Object?>{
    'scope_key': 'default:cat-a',
    'amount': 500.0,
  });
}

/// 库结构描述：表 → { 列名 → "类型|notnull|pk" } + 索引名清单。
/// 有意不含列默认值（dflt_value）与列顺序：迁移库与全新库的列顺序必然不同
/// （ALTER 只能追加），card_last4_follows 的默认值也有意不同（老账户 0、新库 1，
/// 见 v12 迁移注释）；这两者不属于「结构漂移」。
Future<Map<String, Object?>> _describeSchema(Database db) async {
  final tables = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type='table' "
    "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' ORDER BY name",
  );
  final description = <String, Object?>{};
  for (final table in tables.map((row) => row['name'] as String)) {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    description[table] = <String, String>{
      for (final column in columns)
        column['name'] as String:
            '${column['type']}|notnull=${column['notnull']}|pk=${column['pk']}',
    };
  }
  final indexes = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type='index' "
    "AND name NOT LIKE 'sqlite_%' ORDER BY name",
  );
  description['__indexes__'] = indexes
      .map((row) => row['name'] as String)
      .toList();
  return description;
}

/// 迁移读取守卫：对 entries/accounts/recurring_rules 的无 `columns` 查询
/// （即 `SELECT *`）直接失败。Android 上 `SELECT *` 会把 `note` 等大文本塞进
/// 2MB 的 CursorWindow；ffi 没有窗口语义，只能靠这个守卫兜住回归（Issue 134）。
class _NoSelectAllDatabase implements Database {
  _NoSelectAllDatabase(this._inner);

  final Database _inner;

  static const Set<String> _userTextTables = <String>{
    'entries',
    'accounts',
    'recurring_rules',
  };

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    if (_userTextTables.contains(table) && columns == null) {
      throw StateError('迁移不得对 $table 执行 SELECT *（Issue 134）');
    }
    return _inner.query(
      table,
      distinct: distinct,
      columns: columns,
      where: where,
      whereArgs: whereArgs,
      groupBy: groupBy,
      having: having,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) => _inner.rawQuery(sql, arguments);

  @override
  Future<QueryCursor> rawQueryCursor(
    String sql,
    List<Object?>? arguments, {
    int? bufferSize,
  }) => _inner.rawQueryCursor(sql, arguments, bufferSize: bufferSize);

  @override
  Future<QueryCursor> queryCursor(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
    int? bufferSize,
  }) => _inner.queryCursor(
    table,
    distinct: distinct,
    columns: columns,
    where: where,
    whereArgs: whereArgs,
    groupBy: groupBy,
    having: having,
    orderBy: orderBy,
    limit: limit,
    offset: offset,
    bufferSize: bufferSize,
  );

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _inner.execute(sql, arguments);

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) =>
      _inner.rawInsert(sql, arguments);

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) =>
      _inner.rawUpdate(sql, arguments);

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) => _inner.update(
    table,
    values,
    where: where,
    whereArgs: whereArgs,
    conflictAlgorithm: conflictAlgorithm,
  );

  @override
  Future<int> rawDelete(String sql, [List<Object?>? arguments]) =>
      _inner.rawDelete(sql, arguments);

  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) =>
      _inner.delete(table, where: where, whereArgs: whereArgs);

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) => _inner.insert(
    table,
    values,
    nullColumnHack: nullColumnHack,
    conflictAlgorithm: conflictAlgorithm,
  );

  @override
  Batch batch() => _inner.batch();

  @override
  Database get database => _inner.database;

  @override
  String get path => _inner.path;

  @override
  bool get isOpen => _inner.isOpen;

  @override
  Future<void> close() => _inner.close();

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) => _inner.transaction(action, exclusive: exclusive);

  @override
  Future<T> readTransaction<T>(Future<T> Function(Transaction txn) action) =>
      _inner.readTransaction(action);

  // 接口完整性需要转发这两个测试专用方法；实际不会被迁移调用。
  @override
  Future<T> devInvokeMethod<T>(String method, [Object? arguments]) =>
      // ignore: deprecated_member_use
      _inner.devInvokeMethod<T>(method, arguments);

  @override
  Future<T> devInvokeSqlMethod<T>(
    String method,
    String sql, [
    List<Object?>? arguments,
  ]) =>
      // ignore: deprecated_member_use
      _inner.devInvokeSqlMethod<T>(method, sql, arguments);
}
