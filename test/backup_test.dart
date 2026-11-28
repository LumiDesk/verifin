import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/backup/backup_service.dart';
import 'package:verifin/app/home_metrics.dart';
import 'package:verifin/app/models.dart';

import 'support/test_harness.dart';

void main() {
  useTestDatabases();

  test(
    'exports a zip archive backup and re-imports with attachment intact',
    () async {
      final source = await makeController();
      final account = Account(
        id: 'acc-1',
        bookId: source.activeBook.id,
        name: '现金账户',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 0,
        iconCode: 'wallet',
        note: '',
        includeInAssets: true,
        hidden: false,
      );
      source
        ..addAccount(account)
        ..addEntry(
          LedgerEntry(
            id: 'entry-att',
            bookId: source.activeBook.id,
            type: EntryType.expense,
            amount: 20,
            categoryId: 'dining',
            accountId: account.id,
            note: '带票据的午餐',
            occurredAt: DateTime(2026, 7, 4, 12),
          ),
        );
      final dataUrl =
          'data:image/jpeg;base64,${base64Encode(List<int>.generate(2048, (i) => i % 256))}';
      await source.addAttachment(
        'entry-att',
        base64Decode(dataUrl.substring(dataUrl.indexOf(',') + 1)),
      );

      final cacheDir = await Directory.systemTemp.createTemp('verifin_backup');
      try {
        final prepared = await BackupService.prepare(
          json: source.exportDataJson(),
          store: source.attachmentStore,
          cacheDirectory: cacheDir,
          passphrase: '',
          now: DateTime(2026, 7, 4, 9),
          auto: false,
        );
        final archiveBytes = await File(prepared.cachePath).readAsBytes();
        // 备份产物应为 zip（PK 头），且体积小于内嵌 base64 的 JSON。
        expect(archiveBytes.sublist(0, 2), <int>[0x50, 0x4B]);
        expect(
          archiveBytes.length,
          lessThan(utf8.encode(source.exportDataJson()).length),
        );

        final target = await makeController();
        final staging = await target.attachmentStore.createStagingStore();
        try {
          final decoded =
              await BackupService.decodeBackupFile(
                    cachePath: prepared.cachePath,
                    sink: staging,
                  )
                  as PlainBackupJson;
          await target.importDataJson(
            decoded.json,
            readStagedAttachment: staging.readBytes,
          );

          expect(target.entries.single.note, '带票据的午餐');
          final restored = target.attachmentsForEntry('entry-att').single;
          expect(
            await target.attachmentStore.readBytes(restored.id),
            base64Decode(dataUrl.substring(dataUrl.indexOf(',') + 1)),
          );
        } finally {
          await target.attachmentStore.discardStagingStore(staging);
        }
        await BackupService.deletePrepared(prepared);
        target.dispose();
      } finally {
        await cacheDir.delete(recursive: true);
      }

      source.dispose();
    },
  );

  test('加密备份走流式容器：解密后可解包导入且附件字节完整', () async {
    final source = await makeController();
    const attachmentBytes = <int>[9, 8, 7, 6, 5];
    source.addEntry(
      LedgerEntry(
        id: 'e-enc',
        bookId: source.activeBook.id,
        type: EntryType.expense,
        amount: 12,
        categoryId: 'dining',
        accountId: '',
        note: '加密备份',
        occurredAt: DateTime(2026, 7, 5),
      ),
    );
    await source.addAttachment('e-enc', Uint8List.fromList(attachmentBytes));

    final cacheDir = await Directory.systemTemp.createTemp('verifin_enc_cache');
    try {
      final prepared = await BackupService.prepare(
        json: source.exportDataJson(),
        store: source.attachmentStore,
        cacheDirectory: cacheDir,
        passphrase: 'secret-key',
        now: DateTime(2026, 7, 5, 8),
        auto: false,
      );
      expect(prepared.filename.endsWith('.verifin'), isTrue);

      final target = await makeController();
      final staging = await target.attachmentStore.createStagingStore();
      try {
        final decoded = await BackupService.decodeBackupFile(
          cachePath: prepared.cachePath,
          sink: staging,
        );
        expect(decoded, isA<EncryptedStreamBackup>());

        final zipPath = await BackupService.decryptStreamToZip(
          encryptedPath: prepared.cachePath,
          cacheDirectory: cacheDir,
          passphrase: 'secret-key',
        );
        try {
          final json = await BackupService.unpackCacheZip(
            cachePath: zipPath,
            sink: staging,
          );
          await target.importDataJson(
            json,
            readStagedAttachment: staging.readBytes,
          );
          expect(target.entries.single.id, 'e-enc');
          final restored = target.attachmentsForEntry('e-enc').single;
          expect(
            await target.attachmentStore.readBytes(restored.id),
            Uint8List.fromList(attachmentBytes),
          );
        } finally {
          await BackupService.deleteCachePath(zipPath);
        }
      } finally {
        await target.attachmentStore.discardStagingStore(staging);
      }
      await BackupService.deletePrepared(prepared);
      target.dispose();
    } finally {
      await cacheDir.delete(recursive: true);
    }
    source.dispose();
  });

  test('备份上报阶段进度；取消时抛异常并清理写了一半的缓存文件', () async {
    final controller = await makeController();
    controller.addEntry(
      LedgerEntry(
        id: 'e-progress',
        bookId: controller.activeBook.id,
        type: EntryType.expense,
        amount: 8,
        categoryId: 'dining',
        accountId: '',
        note: '',
        occurredAt: DateTime(2026, 7, 6),
      ),
    );
    final cacheDir = await Directory.systemTemp.createTemp('verifin_progress');
    try {
      final phases = <BackupPhase>[];
      final prepared = await BackupService.prepare(
        json: controller.exportDataJson(),
        store: controller.attachmentStore,
        cacheDirectory: cacheDir,
        passphrase: '',
        now: DateTime(2026, 7, 6, 9),
        auto: false,
        onProgress: (progress) => phases.add(progress.phase),
      );
      expect(phases, contains(BackupPhase.preparing));
      expect(phases, contains(BackupPhase.packing));
      expect(phases, contains(BackupPhase.verifying));
      await BackupService.deletePrepared(prepared);

      // 取消：进入流程即中止，缓存目录不留残片。
      await expectLater(
        BackupService.prepare(
          json: controller.exportDataJson(),
          store: controller.attachmentStore,
          cacheDirectory: cacheDir,
          passphrase: '',
          now: DateTime(2026, 7, 6, 9),
          auto: false,
          isCancelled: () => true,
        ),
        throwsA(isA<BackupCancelledException>()),
      );
      expect(await cacheDir.list().toList(), isEmpty);
    } finally {
      await cacheDir.delete(recursive: true);
      controller.dispose();
    }
  });

  test('decodeBackupFile 也兼容旧版纯 JSON 备份字节', () async {
    final source = await makeController();
    source.addAccount(
      Account(
        id: 'acc-legacy',
        bookId: source.activeBook.id,
        name: '旧备份账户',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 5,
        iconCode: 'wallet',
        note: '',
        includeInAssets: true,
        hidden: false,
      ),
    );
    final cacheDir = await Directory.systemTemp.createTemp('verifin_legacy');
    final legacyPath = '${cacheDir.path}${Platform.pathSeparator}legacy.json';
    await File(legacyPath).writeAsString(source.exportDataJson());

    final target = await makeController();
    final staging = await target.attachmentStore.createStagingStore();
    try {
      final decoded =
          await BackupService.decodeBackupFile(
                cachePath: legacyPath,
                sink: staging,
              )
              as PlainBackupJson;
      await target.importDataJson(
        decoded.json,
        readStagedAttachment: staging.readBytes,
      );
    } finally {
      await target.attachmentStore.discardStagingStore(staging);
      await cacheDir.delete(recursive: true);
    }

    expect(target.accounts.single.name, '旧备份账户');
    source.dispose();
    target.dispose();
  });

  test('exports and imports a local data backup', () async {
    final source = await makeController();
    final account = Account(
      id: 'cash-test',
      bookId: source.activeBook.id,
      name: '现金账户',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 100,
      iconCode: 'wallet',
      note: '测试账户',
      includeInAssets: true,
      hidden: false,
    );
    source
      ..addAccount(account)
      ..addEntry(
        LedgerEntry(
          id: 'entry-test',
          bookId: source.activeBook.id,
          type: EntryType.expense,
          amount: 45,
          categoryId: 'dining',
          accountId: account.id,
          note: '午餐',
          occurredAt: DateTime(2026, 7, 2, 12),
        ),
      )
      ..setMonthlyBudget(DateTime(2026, 7), 2400)
      ..setCategoryBudget(DateTime(2026, 7), 'dining', 600)
      ..setThemePreference(ThemePreference.dark)
      ..setThemeColorPreference(
        const ThemeColorPreference(
          mode: ThemeColorMode.custom,
          customColorValue: 0xFFB3261E,
        ),
      )
      ..setHapticsEnabled(false)
      ..setDefaultAccountId('cash-test')
      ..setFabActionMode(FabActionMode.ai)
      ..setCurrencyFractionStyle(CurrencyFractionStyle.standard)
      ..setMoneyDisplayPreferences(
        unitStyle: MoneyUnitStyle.code,
        hideInSingleCurrency: false,
      )
      ..setAutoSuggestEnabled(false)
      ..setHomeTrendConfig(
        HomeTrendConfig.defaults.copyWith(
          title: '概览测试',
          series: HomeTrendSeries.income,
        ),
      )
      ..addCategory(type: EntryType.expense, label: '咖啡', iconCode: 'dining');
    final coffeeIndex = source
        .categoriesForType(EntryType.expense)
        .indexWhere((category) => category.label == '咖啡');
    source.reorderCategories(EntryType.expense, null, coffeeIndex, 0);

    final backup = source.exportDataJson();
    final target = await makeController();
    await target.importDataJson(backup);

    expect(target.accounts.single.name, '现金账户');
    expect(target.entries.single.amount, 45);
    expect(target.entries.single.note, '午餐');
    expect(target.monthlyBudget(DateTime(2026, 7)), 2400);
    expect(target.categoryBudget(DateTime(2026, 7), 'dining'), 600);
    expect(target.themePreference, ThemePreference.dark);
    expect(target.themeColorPreference.mode, ThemeColorMode.custom);
    expect(target.themeColorPreference.customColorValue, 0xFFB3261E);
    expect(target.hapticsEnabled, isFalse);
    // 设备偏好也随备份还原：默认账户、记一笔按钮行为、金额小数位风格、自动识别开关、
    // 首页指标配置。
    expect(target.defaultAccountId, 'cash-test');
    expect(target.fabActionMode, FabActionMode.ai);
    expect(target.currencyFractionStyle, CurrencyFractionStyle.standard);
    expect(target.moneyUnitStyle, MoneyUnitStyle.code);
    expect(target.hideUnitInSingleCurrency, isFalse);
    expect(target.autoSuggestEnabled, isFalse);
    expect(target.homeTrendConfig.title, '概览测试');
    expect(target.homeTrendConfig.series, HomeTrendSeries.income);
    expect(target.categories.any((category) => category.label == '咖啡'), isTrue);
    expect(target.categoriesForType(EntryType.expense).first.label, '咖啡');

    await expectLater(
      target.importDataJson(
        '{"data":{"ledgerBooks":[],"entries":[],"accounts":"bad"}}',
      ),
      throwsFormatException,
    );
    expect(target.entries.single.id, 'entry-test');
    expect(target.accounts.single.id, account.id);

    source.dispose();
    target.dispose();
  });

  test(
    'v2 backup round-trip preserves currencies, frozen amounts and rates',
    () async {
      final source = await makeController();
      final book = source.activeBook;
      final account = Account(
        id: 'usd-cash',
        bookId: book.id,
        name: '美元现金',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 100,
        iconCode: 'wallet',
        note: '',
        includeInAssets: true,
        hidden: false,
        currencyCode: 'USD',
      );
      source
        ..addAccount(account)
        ..addEntry(
          LedgerEntry(
            id: 'usd-expense',
            bookId: book.id,
            type: EntryType.expense,
            amount: 10,
            currencyCode: 'USD',
            accountAmount: 10,
            baseAmount: 72,
            conversionSource: ConversionSource.imported,
            categoryId: 'dining',
            accountId: account.id,
            note: '外币午餐',
            occurredAt: DateTime(2026, 7, 2, 12),
          ),
        );
      expect(
        await source.saveExchangeRateDraft(
          currencyCode: 'USD',
          effectiveDate: DateTime(2026, 7, 1),
          rateToBase: 7.2,
          source: ExchangeRateSource.imported,
        ),
        isTrue,
      );

      final backup = source.exportDataJson();
      final root = jsonDecode(backup) as Map<String, dynamic>;
      // v6：金额改存 minor unit 整数（分/元/厘）；日期仍存日历日键 + 当日秒偏移。
      expect(root['version'], 6);
      final data = root['data'] as Map<String, dynamic>;
      expect(data['exchangeRates'], hasLength(1));
      expect(data['currencyFractionStyle'], isNotNull);
      expect(data['moneyUnitStyle'], 'symbol');
      expect(data['themeColor'], <String, Object?>{
        'mode': 'defaultColor',
        'color': 0xFF346EDB,
      });
      expect(data['hideUnitInSingleCurrency'], isTrue);

      final target = await makeController();
      await target.importDataJson(backup);
      final restoredAccount = target.accounts.single;
      final restoredEntry = target.entries.single;
      expect(target.activeBook.baseCurrencyCode, book.baseCurrencyCode);
      expect(
        target.activeBook.currencySetupStatus,
        CurrencySetupStatus.confirmed,
      );
      expect(restoredAccount.currencyCode, 'USD');
      expect(restoredEntry.currencyCode, 'USD');
      expect(restoredEntry.accountAmount, 10);
      expect(restoredEntry.baseAmount, 72);
      expect(restoredEntry.conversionSource, ConversionSource.imported);
      // 日期走日历日键 + 当日秒偏移，导出→导入往返后墙钟时间不变。
      expect(restoredEntry.occurredAt, DateTime(2026, 7, 2, 12));
      expect(target.exchangeRates.single.currencyCode, 'USD');
      expect(target.exchangeRates.single.rateToBase, 7.2);
      expect(target.exchangeRates.single.source, ExchangeRateSource.imported);

      source.dispose();
      target.dispose();
    },
  );

  test(
    'v1 backup reinterprets missing currency fields as legacy CNY',
    () async {
      final controller = await makeController();
      await controller.importDataJson(
        jsonEncode(<String, Object?>{
          'app': 'verifin',
          'version': 1,
          'data': <String, Object?>{
            'ledgerBooks': <Object?>[
              <String, Object?>{
                'id': 'default',
                'name': '旧账本',
                'createdAt': '2026-01-01T00:00:00.000',
                'isDefault': true,
              },
            ],
            'activeBookId': 'default',
            'accounts': <Object?>[
              <String, Object?>{
                'id': 'legacy-cash',
                'bookId': 'default',
                'name': '现金',
                'type': 'cash',
                'initialBalance': 88,
              },
            ],
            'entries': <Object?>[
              <String, Object?>{
                'id': 'legacy-entry',
                'bookId': 'default',
                'type': 'expense',
                'amount': 12.34,
                'categoryId': 'dining',
                'accountId': 'legacy-cash',
                'note': '',
                'occurredAt': '2026-01-02T12:00:00.000',
              },
            ],
          },
        }),
      );

      expect(controller.activeBook.baseCurrencyCode, 'CNY');
      expect(
        controller.activeBook.currencySetupStatus,
        CurrencySetupStatus.legacyUnconfirmed,
      );
      expect(controller.accounts.single.currencyCode, 'CNY');
      final entry = controller.entries.single;
      // v1 备份金额是主单位 double，导入时按币种（CNY）换算成 minor unit 整数。
      expect(entry.amount, 1234);
      expect(entry.accountAmount, 1234);
      expect(entry.baseAmount, 1234);
      expect(entry.conversionSource, ConversionSource.legacy);
      expect(controller.exchangeRates, isEmpty);

      controller.dispose();
    },
  );

  test(
    'invalid v2 currency data is rejected before existing data changes',
    () async {
      final controller = await makeController();
      controller.addAccount(
        Account(
          id: 'keep-account',
          bookId: controller.activeBook.id,
          name: '保留账户',
          type: AccountType.cash,
          groupId: null,
          initialBalance: 30,
          iconCode: 'wallet',
          note: '',
          includeInAssets: true,
          hidden: false,
        ),
      );
      final root =
          jsonDecode(controller.exportDataJson()) as Map<String, dynamic>;
      final data = root['data'] as Map<String, dynamic>;
      final accounts = data['accounts'] as List<dynamic>;
      (accounts.single as Map<String, dynamic>)['currencyCode'] = 'ZZZ';

      await expectLater(
        controller.importDataJson(jsonEncode(root)),
        throwsFormatException,
      );
      expect(controller.accounts.single.id, 'keep-account');
      expect(controller.accounts.single.currencyCode, 'CNY');

      controller.dispose();
    },
  );

  test('legacy backup without panel fields falls back to defaults', () async {
    final source = await makeController();
    final exported = source.exportDataJson();
    source.dispose();

    final legacyJson = jsonEncode(
      Map<String, Object?>.from(jsonDecode(exported) as Map<dynamic, dynamic>)
        ..update('data', (value) {
          return Map<String, Object?>.from(value as Map<dynamic, dynamic>)
            ..remove('homePanels')
            ..remove('reportPanels')
            ..remove('reportDailyPanels')
            ..remove('reportYearlyPanels');
        }),
    );

    final target = await makeController();
    await target.importDataJson(legacyJson);

    expect(
      target.enabledPanelIds(PanelPageKind.home).length,
      homePanelSpecs.length,
    );
    expect(
      target.enabledPanelIds(PanelPageKind.reportsMonthly).length,
      reportMonthlyPanelSpecs.length,
    );

    target.dispose();
  });

  test('sample backup imports into controller', () async {
    final rawJson = File('docs/fixtures/sample-backup.json').readAsStringSync();
    final controller = await makeController();

    await controller.importDataJson(rawJson);

    expect(controller.accounts.length, greaterThanOrEqualTo(9));
    expect(controller.entries.length, greaterThanOrEqualTo(20));
    expect(controller.accountGroups.length, greaterThanOrEqualTo(4));
    // 旧备份（v2）的分类/标签是全局的：导入时展开成每个账本各一份，id 重新随机
    // 生成，因此断言一律按名称/层级，不写死 id。
    final coffee = controller.categories.firstWhere(
      (category) => category.label == '咖啡',
    );
    // 多级分类：样例中「咖啡」是「餐饮」的子分类，导入后层级应保留。
    expect(controller.categoryById(coffee.parentId!).label, '餐饮');
    // 两个账本（默认 + 旅行）各有一份分类副本。
    expect(
      controller
          .categoriesForBook('book_travel')
          .any((category) => category.label == '餐饮'),
      isTrue,
    );
    expect(
      controller.childCategories(coffee.parentId!).map((c) => c.label),
      contains('咖啡'),
    );
    // 标签系统：样例含标签，且首条交易带标签，导入后应保留（标签 id 同样重新生成，
    // 按引用关系断言）。
    expect(controller.tags.map((t) => t.label), contains('工作餐'));
    final workMealTag = controller.tags.firstWhere((t) => t.label == '工作餐');
    expect(
      controller.entries.firstWhere((e) => e.id == 'entry_20260703_001').tagIds,
      contains(workMealTag.id),
    );
    // 图片附件：样例首条交易带一张附件，导入后应能读回。
    expect(controller.attachmentCountForEntry('entry_20260703_001'), 1);
    // 周期记账：样例含每月房租规则，导入后应能读回。
    expect(controller.recurringRules.map((r) => r.note), contains('房租'));
    final usdAccount = controller.accounts.firstWhere(
      (account) => account.id == 'acc_usd_cash',
    );
    expect(usdAccount.currencyCode, 'USD');
    final usdExpense = controller.entries.firstWhere(
      (entry) => entry.id == 'entry_usd_expense_001',
    );
    expect(usdExpense.currencyCode, 'USD');
    expect(usdExpense.accountAmount, 1000);
    expect(usdExpense.baseAmount, 7200);
    expect(usdExpense.refundedBaseAmount, 1440);
    final crossTransfer = controller.entries.firstWhere(
      (entry) => entry.id == 'entry_cross_transfer_001',
    );
    expect(crossTransfer.accountAmount, 72000);
    expect(crossTransfer.toAccountAmount, 10000);
    expect(controller.exchangeRates.single.currencyCode, 'USD');
    expect(controller.exchangeRates.single.rateToBase, 7.2);
    // 设备偏好：样例含默认账户、记一笔按钮行为、金额小数位风格、自动识别开关、首页指标
    // 配置，导入后应读回。
    expect(controller.defaultAccountId, 'acc_alipay');
    expect(controller.fabActionMode, FabActionMode.manualTapAiLongPress);
    expect(controller.currencyFractionStyle, CurrencyFractionStyle.standard);
    expect(controller.autoSuggestEnabled, isFalse);
    expect(controller.homeTrendConfig.title, '本月概览');
    expect(controller.homeTrendConfig.series, HomeTrendSeries.net);
    // 转账手续费：样例转账带 fee，导入后应保留。
    expect(
      controller.entries.firstWhere((e) => e.id == 'entry_20260703_003').fee,
      200,
    );
    // 报销/退款：样例首条支出标记待报销并部分退款，净额应为 28.5 - 8.5 = 20。
    final reimbursed = controller.entries.firstWhere(
      (e) => e.id == 'entry_20260703_001',
    );
    expect(reimbursed.reimbursable, isTrue);
    expect(reimbursed.netAmount, 2000);
    // 样例带一条关联退款条目（新格式：refundOf + settledAt），导入后应能读回。
    final sampleRefunds = controller.refundsForEntry('entry_20260703_001');
    expect(sampleRefunds.length, 1);
    expect(sampleRefunds.single.amount, 850);
    expect(sampleRefunds.single.settledAt, isNotNull);
    // 预算外支出：样例含一笔标记「不计入预算」的代付，导入后应保留；
    // 同账本其余未标记的交易不受影响。
    final excluded = controller.entries.firstWhere(
      (e) => e.id == 'entry_20260702_003',
    );
    expect(excluded.excludedFromBudget, isTrue);
    expect(reimbursed.excludedFromBudget, isFalse);
    // 分类预算键里嵌的是分类 id（导入后重新随机生成），按导入后的 餐饮 id 取。
    expect(
      controller.categoryBudget(DateTime(2026, 7), coffee.parentId!),
      greaterThan(0),
    );
    // 默认预算（每月自动沿用）：样例带默认月预算与分类默认预算，导入后应读回。
    expect(controller.defaultMonthlyBudget, 600000);
    expect(controller.defaultCategoryBudget(coffee.parentId!), 110000);
    // 未设单月覆盖的月份沿用默认月预算。
    expect(controller.monthlyBudget(DateTime(2026, 9)), 600000);
    expect(
      controller.isAssetSectionCollapsed(
        mode: AssetAccountViewMode.type,
        sectionId: AccountType.investment.name,
      ),
      isTrue,
    );
    expect(
      controller
          .sortedAssetSections<String>(
            mode: AssetAccountViewMode.type,
            sections: AccountType.values.map((type) => type.name).toList(),
            idOf: (section) => section,
          )
          .first,
      AccountType.onlinePayment.name,
    );
    expect(controller.profile.occupation, '产品设计师');
    final creditAccount = controller.accounts.firstWhere(
      (account) => account.id == 'acc_credit',
    );
    expect(creditAccount.cardLast4, '8321');
    // 信用卡账期：样例信用卡设了账单日/还款日，导入后应保留。
    expect(creditAccount.statementDay, 5);
    expect(creditAccount.dueDay, 25);
    expect(controller.enabledPanelIds(PanelPageKind.home), <String>[
      'trend',
      'budget',
      'recent',
    ]);
    expect(controller.enabledPanelIds(PanelPageKind.reportsMonthly), <String>[
      // summary / category_stats 是样例备份没有的面板：归一化按它们在目录里的
      // 位置插入，而不是一律追加到末尾（daily_trend 在样例里是关闭的，不出现；
      // category_ring / category_rank / tag_stats 已随排行卡合并下线、
      // monthly_structure 已随月度趋势面板移除，都会被丢弃）。
      'summary',
      'budget_execution',
      'category_stats',
      'ranking',
    ]);

    controller.dispose();
  });

  test('拒绝导入非本应用的合法 JSON，且不清空现有数据', () async {
    final controller = await makeController();
    controller.addAccount(
      Account(
        id: 'keep-me',
        bookId: controller.activeBook.id,
        name: '要保住的账户',
        type: AccountType.cash,
        groupId: null,
        initialBalance: 30,
        iconCode: 'wallet',
        note: '',
        includeInAssets: true,
        hidden: false,
      ),
    );

    // 合法 JSON 但不是本应用备份：应报错，且现有数据原封不动。
    await expectLater(
      controller.importDataJson('{"foo":1,"bar":[2,3]}'),
      throwsFormatException,
    );
    expect(controller.accounts.single.name, '要保住的账户');

    // 带 app 标记但 data 为空对象也应被拦截（无任何已知键）。
    await expectLater(
      controller.importDataJson('{"app":"other","data":{"x":1}}'),
      throwsFormatException,
    );
    expect(controller.accounts.single.name, '要保住的账户');

    controller.dispose();
  });

  test('imports legacy backup budget keys into the default book', () async {
    // 旧备份里预算键没有 bookId 前缀，导入时应归入默认账本。
    final controller = await makeController();
    await controller.importDataJson(
      jsonEncode(<String, Object?>{
        'data': <String, Object?>{
          'monthlyBudgets': <String, Object?>{'2026-07': 3000},
          'categoryBudgets': <String, Object?>{'2026-07:dining': 450},
        },
      }),
    );

    expect(controller.monthlyBudget(DateTime(2026, 7)), 300000);
    expect(controller.categoryBudget(DateTime(2026, 7), 'dining'), 45000);
    controller.dispose();
  });
}
