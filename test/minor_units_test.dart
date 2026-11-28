import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/currency_math.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/money.dart';

import 'support/test_harness.dart';

/// 金额整数 minor unit 的边界测试：模型 JSON、旧备份兼容、比例分摊与汇率换算。
void main() {
  useTestDatabases();

  group('模型 JSON', () {
    LedgerEntry entry({
      required int amount,
      String currencyCode = defaultCurrencyCode,
    }) => LedgerEntry(
      id: 'e1',
      bookId: defaultLedgerBookId,
      type: EntryType.expense,
      amount: amount,
      currencyCode: currencyCode,
      categoryId: 'dining',
      accountId: 'cash',
      note: '',
      occurredAt: DateTime(2026, 5, 1),
    );

    test('新格式金额是整数 minor unit，往返不丢分', () {
      final json = entry(amount: 12345).toJson();
      expect(json['amount'], 12345);
      expect(LedgerEntry.fromJson(json).amount, 12345);
    });

    test('旧格式主单位 double 按币种换算 minor unit', () {
      Map<String, Object?> legacy(double majorish, String code) =>
          <String, Object?>{
            'id': 'legacy',
            'type': 'expense',
            'amount': majorish,
            'currencyCode': code,
            'categoryId': 'cat',
            'accountId': 'acc',
            'note': '',
            'occurredDate': '2026-05-01',
          };
      expect(
        LedgerEntry.fromJson(legacy(25.5, 'CNY'), legacyAmounts: true).amount,
        2550,
      );
      expect(
        LedgerEntry.fromJson(legacy(1000, 'JPY'), legacyAmounts: true).amount,
        1000,
      );
      expect(
        LedgerEntry.fromJson(legacy(1.234, 'KWD'), legacyAmounts: true).amount,
        1234,
      );
      // 不传 legacyAmounts 时按新格式解释（数值就是 minor unit）。
      expect(LedgerEntry.fromJson(legacy(25, 'CNY')).amount, 25);
    });

    test('账户与周期规则的旧金额同样按币种换算', () {
      final account = Account.fromJson(<String, Object?>{
        'id': 'acc',
        'bookId': defaultLedgerBookId,
        'name': '美元卡',
        'type': 'creditCard',
        'initialBalance': 123.45,
        'currencyCode': 'USD',
        'creditLimit': 8000.5,
      }, legacyAmounts: true);
      expect(account.initialBalance, 12345);
      expect(account.creditLimit, 800050);

      final rule = RecurringRule.fromJson(<String, Object?>{
        'id': 'r1',
        'bookId': defaultLedgerBookId,
        'type': 'expense',
        'amount': 30.0,
        'currencyCode': 'CNY',
        'categoryId': 'cat',
        'accountId': 'acc',
        'note': '',
        'frequency': 'monthly',
        'startDate': '2026-01-01',
        'nextRunDate': '2026-02-01',
      }, legacyAmounts: true);
      expect(rule.amount, 3000);
    });
  });

  group('比例分摊与汇率换算', () {
    test('比例分摊四舍五入到最小单位，正负对称', () {
      expect(proratedMinorUnits(100, 1, 3), 33);
      expect(proratedMinorUnits(100, 2, 3), 67);
      expect(proratedMinorUnits(-100, 1, 3), -33);
      expect(proratedMinorUnits(100, 0, 3), 0);
      expect(proratedMinorUnits(0, 2, 3), 0);
      expect(() => proratedMinorUnits(1, 1, 0), throwsArgumentError);
    });

    test('minor unit 比率换算：CNY 元角分与 JPY 元', () {
      // 100.00 CNY = 10000 minor；USD→CNY 汇率 7.2：10.00 USD = 72.00 CNY。
      expect(
        convertMinorUnitsByRate(
          amount: 1000,
          sourceCurrencyCode: 'USD',
          targetCurrencyCode: 'CNY',
          rate: 7.2,
        ),
        7200,
      );
      // JPY 无小数位：1000 日元 × 0.048 = 48 CNY = 4800 minor。
      expect(
        convertMinorUnitsByRate(
          amount: 1000,
          sourceCurrencyCode: 'JPY',
          targetCurrencyCode: 'CNY',
          rate: 0.048,
        ),
        4800,
      );
      expect(
        convertMinorUnitsByRate(
          amount: 1234,
          sourceCurrencyCode: 'CNY',
          targetCurrencyCode: 'CNY',
          rate: 1,
        ),
        1234,
      );
    });
  });

  group('备份版本兼容', () {
    test('v6 导出金额为整数 minor unit，旧 v5 备份仍可按主单位导入', () async {
      final source = await makeController();
      final bookId = source.activeBook.id;
      source.addAccount(
        Account(
          id: 'cash',
          bookId: bookId,
          name: '现金',
          type: AccountType.cash,
          groupId: null,
          initialBalance: 10000,
          iconCode: 'cash',
          note: '',
          includeInAssets: true,
          hidden: false,
        ),
      );
      source.addEntry(
        LedgerEntry(
          id: 'e1',
          bookId: bookId,
          type: EntryType.expense,
          amount: 12345,
          baseAmount: 12345,
          accountAmount: 12345,
          categoryId: source.categoriesForType(EntryType.expense).first.id,
          accountId: 'cash',
          note: '午饭',
          occurredAt: DateTime(2026, 5, 1),
        ),
      );
      source.setDefaultMonthlyBudget(500000);
      final exported = source.exportDataJson();
      source.dispose();

      final root = jsonDecode(exported) as Map<String, Object?>;
      expect(root['version'], 6);
      final data = root['data'] as Map<String, Object?>;
      final entriesJson = (data['entries'] as List)
          .cast<Map<String, Object?>>();
      final accountsJson = (data['accounts'] as List)
          .cast<Map<String, Object?>>();
      final monthlyBudgetsJson = (data['monthlyBudgets'] as Map)
          .cast<String, Object?>();
      expect(entriesJson.single['amount'], 12345);
      expect(accountsJson.single['initialBalance'], 10000);
      expect(monthlyBudgetsJson['$bookId:default'], 500000);

      // 把导出的 v6 备份改写为 v5 主单位 double，模拟旧版备份。
      root['version'] = 5;
      entriesJson.single['amount'] = 123.45;
      entriesJson.single['baseAmount'] = 123.45;
      entriesJson.single['accountAmount'] = 123.45;
      accountsJson.single['initialBalance'] = 100.0;
      monthlyBudgetsJson['$bookId:default'] = 5000.0;

      final restored = await makeController();
      await restored.importDataJson(jsonEncode(root));
      expect(restored.entries.single.amount, 12345);
      expect(restored.entries.single.baseAmount, 12345);
      expect(restored.accounts.single.initialBalance, 10000);
      expect(restored.defaultMonthlyBudget, 500000);
      restored.dispose();
    });

    test('旧 v5 备份的三层金额按各自币种换算（JPY/KWD 与 CNY 混用）', () async {
      // 旧备份只存主单位 double；三层金额的币种不同：amount=交易币种、
      // accountAmount/toAccountAmount=账户币种、base/refunded=账本本位币。
      final legacyJson = <String, Object?>{
        'app': 'verifin',
        'version': 5,
        'exportedAt': '2026-07-03T16:00:00.000',
        'data': <String, Object?>{
          'ledgerBooks': <Object?>[
            <String, Object?>{
              'id': 'default',
              'name': '人民币账本',
              'createdAt': '2026-01-01T00:00:00.000',
              'isDefault': true,
              'baseCurrencyCode': 'CNY',
              'currencySetupStatus': 'confirmed',
            },
          ],
          'activeBookId': 'default',
          'accounts': <Object?>[
            <String, Object?>{
              'id': 'acc_jpy',
              'bookId': 'default',
              'name': '日元现金',
              'type': 'cash',
              'initialBalance': 1000.0,
              'currencyCode': 'JPY',
            },
            <String, Object?>{
              'id': 'acc_kwd',
              'bookId': 'default',
              'name': '第纳尔卡',
              'type': 'cash',
              'initialBalance': 1.234,
              'currencyCode': 'KWD',
            },
            <String, Object?>{
              'id': 'acc_cny',
              'bookId': 'default',
              'name': '人民币现金',
              'type': 'cash',
              'initialBalance': 0.0,
              'currencyCode': 'CNY',
            },
          ],
          'entries': <Object?>[
            // 交易币种 JPY、账户 JPy、本位币 CNY：base 48.0 必须按 CNY 换算成 4800。
            <String, Object?>{
              'id': 'e_jpy',
              'bookId': 'default',
              'type': 'expense',
              'amount': 1000.0,
              'currencyCode': 'JPY',
              'accountAmount': 1000.0,
              'baseAmount': 48.0,
              'conversionSource': 'rateTable',
              'categoryId': '',
              'accountId': 'acc_jpy',
              'note': '',
              'occurredDate': '2026-01-02',
            },
            // 账户币种 KWD：accountAmount 1.234 必须按 KWD 换算成 1234，而不是 CNY 的 123。
            // refundedAmount 5.0 是本位币缓存，必须按 CNY 换算成 500。
            <String, Object?>{
              'id': 'e_kwd',
              'bookId': 'default',
              'type': 'expense',
              'amount': 100.0,
              'currencyCode': 'CNY',
              'accountAmount': 1.234,
              'baseAmount': 100.0,
              'currencyCodeAcc': 'CNY',
              'refundedAmount': 5.0,
              'conversionSource': 'rateTable',
              'categoryId': '',
              'accountId': 'acc_kwd',
              'note': '',
              'occurredDate': '2026-01-03',
            },
            // 转账：toAccountAmount 是转入账户 KWD 金额。
            <String, Object?>{
              'id': 'e_transfer',
              'bookId': 'default',
              'type': 'transfer',
              'amount': 100.0,
              'currencyCode': 'CNY',
              'accountAmount': 100.0,
              'toAccountAmount': 1.234,
              'baseAmount': 0.0,
              'conversionSource': 'identity',
              'categoryId': '',
              'accountId': 'acc_cny',
              'toAccountId': 'acc_kwd',
              'note': '',
              'occurredDate': '2026-01-04',
            },
          ],
          'recurringRules': <Object?>[
            <String, Object?>{
              'id': 'rule_jpy',
              'bookId': 'default',
              'type': 'expense',
              'amount': 3000.0,
              'currencyCode': 'JPY',
              'accountAmount': 3000.0,
              'baseAmount': 144.0,
              'categoryId': '',
              'accountId': 'acc_jpy',
              'note': '',
              'frequency': 'monthly',
              'startDate': '2026-01-01',
              'nextRunDate': '2026-02-01',
            },
          ],
          'monthlyBudgets': <String, Object?>{'default:default': 3000.0},
        },
      };

      final restored = await makeController();
      await restored.importDataJson(jsonEncode(legacyJson));
      final entries = <String, LedgerEntry>{
        for (final entry in restored.entries) entry.id: entry,
      };
      expect(entries['e_jpy']!.amount, 1000);
      expect(entries['e_jpy']!.accountAmount, 1000);
      expect(entries['e_jpy']!.baseAmount, 4800);
      expect(entries['e_kwd']!.amount, 10000);
      expect(entries['e_kwd']!.accountAmount, 1234);
      expect(entries['e_kwd']!.baseAmount, 10000);
      expect(entries['e_kwd']!.refundedBaseAmount, 500);
      expect(entries['e_transfer']!.amount, 10000);
      expect(entries['e_transfer']!.accountAmount, 10000);
      expect(entries['e_transfer']!.toAccountAmount, 1234);
      final rule = restored.recurringRules.single;
      expect(rule.amount, 3000);
      expect(rule.accountAmount, 3000);
      expect(rule.baseAmount, 14400);
      expect(restored.defaultMonthlyBudget, 300000);
      restored.dispose();
    });

    test('v6 备份往返后比例/日预算金额保持整数', () async {
      final source = await makeController();
      source
        ..setDefaultMonthlyBudget(300000)
        ..setDailyBudget(15000)
        ..setDefaultCategoryBudget(
          source.categoriesForType(EntryType.expense).first.id,
          50000,
        );
      final backup = source.exportDataJson();
      source.dispose();

      final restored = await makeController();
      await restored.importDataJson(backup);
      expect(restored.defaultMonthlyBudget, 300000);
      expect(restored.dailyBudget(), 15000);
      restored.dispose();
    });
  });
}
