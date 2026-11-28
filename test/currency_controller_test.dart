import 'package:flutter_test/flutter_test.dart';
import 'package:verifin/app/ledger_math.dart';
import 'package:verifin/app/models.dart';
import 'package:verifin/app/veri_fin_controller.dart';
import 'package:verifin/data/ledger_repository.dart';
import 'package:verifin/local_storage/local_storage.dart';

import 'support/in_memory_ledger_repository.dart';
import 'support/test_harness.dart';

void main() {
  useTestDatabases();

  Future<VeriFinController> controllerWith(
    InMemoryLedgerRepository repository,
  ) {
    return createTestController(LocalKeyValueStore(), repository: repository);
  }

  test('新账本有已确认的 CNY 本位币', () async {
    final controller = await controllerWith(InMemoryLedgerRepository());
    expect(controller.activeBook.baseCurrencyCode, 'CNY');
    expect(
      controller.activeBook.currencySetupStatus,
      CurrencySetupStatus.confirmed,
    );
    expect(controller.activeBaseCurrency.nameZh, '人民币');
    controller.dispose();
  });

  test('金额单位偏好持久化，并随活动账本币种构成更新', () async {
    final repository = InMemoryLedgerRepository();
    final store = LocalKeyValueStore();
    final controller = await createTestController(
      store,
      repository: repository,
    );
    expect(controller.moneyUnitStyle, MoneyUnitStyle.symbol);
    expect(controller.hideUnitInSingleCurrency, isTrue);
    expect(controller.activeBookUsesMultipleCurrencies, isFalse);

    controller.addAccount(
      Account(
        id: 'usd-cash',
        bookId: controller.activeBook.id,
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
    expect(controller.activeBookUsesMultipleCurrencies, isTrue);
    controller.setMoneyDisplayPreferences(
      unitStyle: MoneyUnitStyle.code,
      hideInSingleCurrency: false,
    );

    final restarted = await createTestController(store, repository: repository);
    expect(restarted.moneyUnitStyle, MoneyUnitStyle.code);
    expect(restarted.hideUnitInSingleCurrency, isFalse);
    expect(restarted.activeBookUsesMultipleCurrencies, isTrue);
    controller.dispose();
    restarted.dispose();
  });

  test('汇率新增、同日覆盖、历史解析、重启载入与删除', () async {
    final repository = InMemoryLedgerRepository();
    final controller = await controllerWith(repository);
    expect(
      await controller.saveExchangeRateDraft(
        currencyCode: 'USD',
        effectiveDate: DateTime(2026, 8, 1, 23),
        rateToBase: 7.1,
      ),
      isTrue,
    );
    final id = controller.exchangeRates.single.id;
    expect(controller.exchangeRates.single.effectiveDate, DateTime(2026, 8, 1));
    expect(
      await controller.saveExchangeRateDraft(
        currencyCode: 'usd',
        effectiveDate: DateTime(2026, 8, 1),
        rateToBase: 7.2,
      ),
      isTrue,
    );
    expect(controller.exchangeRates, hasLength(1));
    expect(controller.exchangeRates.single.id, id);
    expect(controller.exchangeRates.single.rateToBase, 7.2);
    expect(controller.rateToBaseFor('USD', DateTime(2026, 8, 2)), 7.2);
    expect(controller.rateToBaseFor('USD', DateTime(2026, 7, 31)), isNull);
    expect(controller.rateToBaseFor('CNY', DateTime(1900)), 1);
    expect(
      await controller.saveExchangeRateDraft(
        currencyCode: 'CNY',
        effectiveDate: DateTime(2026, 8, 1),
        rateToBase: 1,
      ),
      isFalse,
    );
    expect(
      await controller.saveExchangeRateDraft(
        currencyCode: 'EUR',
        effectiveDate: DateTime(2026, 8, 1),
        rateToBase: double.nan,
      ),
      isFalse,
    );

    final restarted = await controllerWith(repository);
    expect(restarted.exchangeRates.single.id, id);
    expect(await restarted.deleteExchangeRate(id), isTrue);
    expect(restarted.exchangeRates, isEmpty);
    controller.dispose();
    restarted.dispose();
  });

  test('空账本可改本位币，有交易后锁定', () async {
    final controller = await controllerWith(InMemoryLedgerRepository());
    controller.addLedgerBook('旅行', baseCurrencyCode: 'USD');
    final bookId = controller.activeBook.id;
    controller.addAccount(
      Account(
        id: 'travel-cash',
        bookId: bookId,
        name: '现金',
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
    expect(
      await controller.changeEmptyLedgerBookBaseCurrency(bookId, 'JPY'),
      isTrue,
    );
    expect(controller.activeBook.baseCurrencyCode, 'JPY');
    expect(controller.accounts.single.currencyCode, 'JPY');

    controller.addEntry(
      LedgerEntry(
        id: 'travel-entry',
        bookId: bookId,
        type: EntryType.expense,
        amount: 100,
        currencyCode: 'JPY',
        accountAmount: 100,
        baseAmount: 100,
        categoryId: 'dining',
        accountId: 'travel-cash',
        note: '',
        occurredAt: DateTime(2026, 8, 1),
      ),
    );
    expect(controller.ledgerBookHasFinancialData(bookId), isTrue);
    expect(
      await controller.changeEmptyLedgerBookBaseCurrency(bookId, 'EUR'),
      isFalse,
    );
    expect(controller.activeBook.baseCurrencyCode, 'JPY');
    controller.dispose();
  });

  test('旧账本重解释在一个快照中改标签而不改任何数字', () async {
    final repository = InMemoryLedgerRepository();
    final book = LedgerBook(
      id: 'legacy',
      name: '旧账本',
      createdAt: DateTime(2025),
      isDefault: false,
      currencySetupStatus: CurrencySetupStatus.legacyUnconfirmed,
    );
    const account = Account(
      id: 'legacy-account',
      bookId: 'legacy',
      name: '旧账户',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 12345,
      iconCode: 'cash',
      note: '',
      includeInAssets: true,
      hidden: false,
      creditLimit: 99999,
    );
    final expense = LedgerEntry(
      id: 'legacy-expense',
      bookId: 'legacy',
      type: EntryType.expense,
      amount: 1234,
      categoryId: 'dining',
      accountId: account.id,
      note: '',
      occurredAt: DateTime(2025, 1, 1),
      conversionSource: ConversionSource.legacy,
    );
    final transfer = LedgerEntry(
      id: 'legacy-transfer',
      bookId: 'legacy',
      type: EntryType.transfer,
      amount: 5678,
      categoryId: 'transfer_out',
      accountId: account.id,
      toAccountId: 'legacy-target',
      note: '',
      occurredAt: DateTime(2025, 1, 2),
      conversionSource: ConversionSource.legacy,
    );
    final rule = RecurringRule(
      id: 'legacy-rule',
      bookId: 'legacy',
      type: EntryType.expense,
      amount: 8888,
      categoryId: 'housing',
      accountId: account.id,
      note: '',
      frequency: RecurringFrequency.monthly,
      startDate: DateTime(2025, 1, 1),
      nextRunDate: DateTime(2025, 2, 1),
    );
    await repository.replaceAllLedgerData(
      LedgerDataSnapshot(
        books: <LedgerBook>[book],
        accounts: const <Account>[account],
        accountGroups: const <AccountGroup>[],
        categories: const <Category>[],
        tags: const <Tag>[],
        attachments: const <Attachment>[],
        entries: <LedgerEntry>[expense, transfer],
        recurringRules: <RecurringRule>[rule],
        monthlyBudgets: const <String, int>{'legacy:2025-01': 300000},
        categoryBudgets: const <String, int>{'legacy:2025-01:dining': 50000},
        dailyBudgets: const <String, int>{'legacy': 10000},
      ),
    );
    final controller = await createTestController(
      LocalKeyValueStore()..write('verifin.active_book.v1', 'legacy'),
      repository: repository,
    );

    expect(
      await controller.reinterpretLegacyLedgerBookCurrency('legacy', 'KWD'),
      isTrue,
    );
    expect(controller.activeBook.baseCurrencyCode, 'KWD');
    expect(
      controller.activeBook.currencySetupStatus,
      CurrencySetupStatus.confirmed,
    );
    expect(controller.accounts.single.currencyCode, 'KWD');
    expect(controller.accounts.single.initialBalance, 12345);
    expect(controller.accounts.single.creditLimit, 99999);
    final restoredExpense = controller.entries.singleWhere(
      (entry) => entry.id == expense.id,
    );
    expect(restoredExpense.amount, 1234);
    expect(restoredExpense.accountAmount, 1234);
    expect(restoredExpense.baseAmount, 1234);
    expect(restoredExpense.currencyCode, 'KWD');
    final restoredTransfer = controller.entries.singleWhere(
      (entry) => entry.id == transfer.id,
    );
    expect(restoredTransfer.amount, 5678);
    expect(restoredTransfer.toAccountAmount, 5678);
    expect(restoredTransfer.baseAmount, 0);
    expect(controller.recurringRules.single.amount, 8888);
    expect(controller.recurringRules.single.currencyCode, 'KWD');
    expect(controller.recurringRules.single.baseAmount, 8888);
    expect(
      await controller.reinterpretLegacyLedgerBookCurrency('legacy', 'USD'),
      isFalse,
    );

    final restarted = await createTestController(
      LocalKeyValueStore()..write('verifin.active_book.v1', 'legacy'),
      repository: repository,
    );
    expect(restarted.activeBook.baseCurrencyCode, 'KWD');
    expect(
      restarted.entries.singleWhere((e) => e.id == expense.id).amount,
      1234,
    );
    controller.dispose();
    restarted.dispose();
  });

  test('旧账本重解释持久化失败时内存保持原样', () async {
    final repository = _FailingReplaceRepository();
    await repository.replaceAllLedgerData(
      LedgerDataSnapshot(
        books: <LedgerBook>[
          LedgerBook(
            id: 'legacy',
            name: '旧账本',
            createdAt: DateTime(2025),
            isDefault: false,
            currencySetupStatus: CurrencySetupStatus.legacyUnconfirmed,
          ),
        ],
        accounts: const <Account>[],
        accountGroups: const <AccountGroup>[],
        categories: const <Category>[],
        tags: const <Tag>[],
        attachments: const <Attachment>[],
        entries: const <LedgerEntry>[],
        recurringRules: const <RecurringRule>[],
        monthlyBudgets: const <String, int>{},
        categoryBudgets: const <String, int>{},
        dailyBudgets: const <String, int>{},
      ),
    );
    final controller = await createTestController(
      LocalKeyValueStore()..write('verifin.active_book.v1', 'legacy'),
      repository: repository,
    );
    repository.failReplace = true;
    expect(
      await controller.reinterpretLegacyLedgerBookCurrency('legacy', 'USD'),
      isFalse,
    );
    expect(controller.activeBook.baseCurrencyCode, 'CNY');
    expect(
      controller.activeBook.currencySetupStatus,
      CurrencySetupStatus.legacyUnconfirmed,
    );
    controller.dispose();
  });

  test('核心数学分别使用冻结本位币金额和账户真实金额', () {
    final expense = LedgerEntry(
      id: 'expense',
      bookId: 'book',
      type: EntryType.expense,
      amount: 1000,
      currencyCode: 'USD',
      accountAmount: 7235,
      baseAmount: 7235,
      refundedBaseAmount: 2000,
      conversionSource: ConversionSource.manual,
      categoryId: 'dining',
      accountId: 'cny-card',
      note: '',
      occurredAt: DateTime(2026, 8, 1),
    );
    expect(signedAmount(expense), -5235);
    expect(accountDeltaForEntry(expense, 'cny-card'), -7235);

    final transfer = LedgerEntry(
      id: 'transfer',
      bookId: 'book',
      type: EntryType.transfer,
      amount: 10000,
      currencyCode: 'USD',
      accountAmount: 10000,
      toAccountAmount: 72000,
      baseAmount: 0,
      categoryId: 'transfer_out',
      accountId: 'usd-cash',
      toAccountId: 'cny-card',
      fee: 100,
      note: '',
      occurredAt: DateTime(2026, 8, 1),
    );
    expect(accountDeltaForEntry(transfer, 'usd-cash'), -10100);
    expect(accountDeltaForEntry(transfer, 'cny-card'), 72000);
    expect(signedAmount(transfer), 0);
  });

  test('混合币种资产缺汇率时不返回部分总额，补齐后按本位币估值', () async {
    final controller = await controllerWith(InMemoryLedgerRepository());
    final bookId = controller.activeBook.id;
    const cnyAccount = Account(
      id: 'cny-account',
      bookId: defaultLedgerBookId,
      name: '人民币账户',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 10000,
      iconCode: 'cash',
      note: '',
      includeInAssets: true,
      hidden: false,
      currencyCode: 'CNY',
    );
    const usdAccount = Account(
      id: 'usd-account',
      bookId: defaultLedgerBookId,
      name: '美元账户',
      type: AccountType.cash,
      groupId: null,
      initialBalance: 1000,
      iconCode: 'cash',
      note: '',
      includeInAssets: true,
      hidden: false,
      currencyCode: 'USD',
    );
    controller.addAccount(cnyAccount);
    controller.addAccount(usdAccount);

    final missing = controller.accountBalancesInBase();
    expect(missing.completeTotal, isNull);
    expect(missing.missingCurrencyCodes, <String>{'USD'});
    expect(missing.affectedAccountIds, <String>{'usd-account'});
    expect(missing.amountsByAccountId['cny-account'], 10000);

    expect(
      await controller.saveExchangeRateDraft(
        currencyCode: 'USD',
        effectiveDate: DateTime(2020),
        rateToBase: 7.2,
      ),
      isTrue,
    );
    final complete = controller.accountBalancesInBase();
    expect(complete.isComplete, isTrue);
    expect(complete.amountsByAccountId['usd-account'], 7200);
    expect(complete.completeTotal, 17200);
    expect(controller.activeBook.id, bookId);
    controller.dispose();
  });

  test('退款原币限额与本位币净额缓存分开计算', () async {
    final controller = await controllerWith(InMemoryLedgerRepository());
    controller
      ..addAccount(
        Account(
          id: 'usd-account',
          bookId: controller.activeBook.id,
          name: '美元账户',
          type: AccountType.cash,
          groupId: null,
          initialBalance: 0,
          iconCode: 'cash',
          note: '',
          includeInAssets: true,
          hidden: false,
          currencyCode: 'USD',
        ),
      )
      ..addAccount(
        Account(
          id: 'cny-account',
          bookId: controller.activeBook.id,
          name: '人民币账户',
          type: AccountType.cash,
          groupId: null,
          initialBalance: 0,
          iconCode: 'cash',
          note: '',
          includeInAssets: true,
          hidden: false,
        ),
      );
    final expense = LedgerEntry(
      id: 'expense',
      bookId: controller.activeBook.id,
      type: EntryType.expense,
      amount: 10000,
      currencyCode: 'USD',
      accountAmount: 10000,
      baseAmount: 72000,
      conversionSource: ConversionSource.manual,
      categoryId: 'dining',
      accountId: 'usd-account',
      note: '',
      occurredAt: DateTime(2026, 8, 1),
    );
    final refund = LedgerEntry(
      id: 'refund',
      bookId: controller.activeBook.id,
      type: EntryType.refund,
      amount: 5000,
      currencyCode: 'USD',
      accountAmount: 37000,
      baseAmount: 36000,
      conversionSource: ConversionSource.manual,
      categoryId: 'dining',
      accountId: 'cny-account',
      note: '',
      occurredAt: DateTime(2026, 8, 2),
      refundOf: expense.id,
      settledAt: DateTime(2026, 8, 3),
    );
    expect(
      await controller.saveEntryAggregateDraft(
        entry: expense,
        isNew: true,
        refunds: <LedgerEntry>[refund],
      ),
      isTrue,
    );
    final saved = controller.entries.singleWhere(
      (entry) => entry.id == expense.id,
    );
    expect(saved.refundedBaseAmount, 36000);
    expect(saved.netBaseAmount, 36000);
    expect(accountDeltaForEntry(refund, 'cny-account'), 37000);
    controller.dispose();
  });

  test('交易可与记住的当日汇率原子保存并覆盖同日记录', () async {
    final repository = InMemoryLedgerRepository();
    final controller = await controllerWith(repository);
    final occurredAt = DateTime(2026, 8, 18, 20, 30);
    final entry = LedgerEntry(
      id: 'foreign-cash',
      bookId: controller.activeBook.id,
      type: EntryType.expense,
      amount: 1000,
      currencyCode: 'USD',
      accountAmount: null,
      baseAmount: 7235,
      conversionSource: ConversionSource.manual,
      categoryId: 'dining',
      accountId: '',
      note: '',
      occurredAt: occurredAt,
    );

    expect(
      await controller.saveEntryAggregateDraft(
        entry: entry,
        isNew: true,
        rememberRateCurrencyCode: 'USD',
        rememberRateToBase: 7.235,
        rememberRateEffectiveDate: occurredAt,
      ),
      isTrue,
    );
    final rateId = controller.exchangeRates.single.id;
    expect(
      controller.exchangeRates.single.effectiveDate,
      DateTime(2026, 8, 18),
    );
    expect(controller.exchangeRates.single.rateToBase, 7.235);

    expect(
      await controller.saveEntryAggregateDraft(
        entry: entry.copyWith(baseAmount: 7300),
        isNew: false,
        rememberRateCurrencyCode: 'USD',
        rememberRateToBase: 7.3,
        rememberRateEffectiveDate: occurredAt,
      ),
      isTrue,
    );
    expect(controller.exchangeRates.single.id, rateId);
    expect(controller.exchangeRates.single.rateToBase, 7.3);

    final restarted = await controllerWith(repository);
    expect(restarted.entries.single.baseAmount, 7300);
    expect(restarted.exchangeRates.single.rateToBase, 7.3);
    controller.dispose();
    restarted.dispose();
  });
}

class _FailingReplaceRepository extends InMemoryLedgerRepository {
  bool failReplace = false;

  @override
  Future<void> replaceAllLedgerData(LedgerDataSnapshot snapshot) {
    if (failReplace) throw StateError('simulated replace failure');
    return super.replaceAllLedgerData(snapshot);
  }
}
