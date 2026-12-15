part of 'veri_fin_controller.dart';

final RegExp _budgetMonthKeyPattern = RegExp(r'^\d{4}-\d{2}$');

/// 控制器的「领域操作」层：交易/账户/分组/账本/分类/标签/预算/偏好/备份/
/// 导入导出等所有对外方法。字段与持久化在 [_ControllerState]。
mixin _ControllerOps on ChangeNotifier, _ControllerState {
  /// 组装某个账本的桌面小组件投影输入；账本不存在时返回 `null`。
  ///
  /// 只读：不切换活动账本、不改写任何数据，供投影服务为每个账本各取一份快照。
  WidgetBookSnapshot? widgetBookSnapshot(String? selectedBookId, DateTime now) {
    final id = selectedBookId ?? _activeBookId;
    final book = ledgerBooks.where((item) => item.id == id).firstOrNull;
    if (book == null) return null;
    final startDay = _budgetCycleStartDays[id] ?? naturalMonthStartDay;
    final keyMonth = budgetCycleKeyMonthFor(now, startDay);
    final accounts = List<Account>.unmodifiable(
      _accounts.where((item) => item.bookId == id),
    );
    final entries = entriesForBook(id);
    final rates = List<ExchangeRate>.unmodifiable(
      _exchangeRates.where((item) => item.bookId == id),
    );
    return WidgetBookSnapshot(
      book: book,
      entries: entries,
      accounts: accounts,
      rates: rates,
      budgetWindow: budgetCycleOfKeyMonth(keyMonth, startDay),
      budget:
          _monthlyBudgets['$id:${_monthKey(keyMonth)}'] ??
          _monthlyBudgets[_defaultMonthlyBudgetKey(id)] ??
          0,
      usesMultipleCurrencies: bookUsesMultipleCurrencies(
        bookId: id,
        baseCurrencyCode: book.baseCurrencyCode,
        accounts: accounts,
        entries: entries,
        rules: _recurringRules.where((rule) => rule.bookId == id),
        rates: rates,
      ),
    );
  }

  List<LedgerEntry> get entries =>
      _entriesView ??= List<LedgerEntry>.unmodifiable(
        _entries.where((entry) => entry.bookId == _activeBookId),
      );

  /// Read-only entries for cross-book widget previews.
  List<LedgerEntry> entriesForBook(String bookId) =>
      List<LedgerEntry>.unmodifiable(
        _entries.where((entry) => entry.bookId == bookId),
      );

  List<LedgerBook> get ledgerBooks => List<LedgerBook>.unmodifiable(
    _ledgerBooks.isEmpty ? _seedLedgerBooks : _ledgerBooks,
  );

  LedgerBook get activeBook => ledgerBooks.firstWhere(
    (book) => book.id == _activeBookId,
    orElse: () => ledgerBooks.first,
  );

  CurrencyDefinition get activeBaseCurrency =>
      CurrencyCatalog.require(activeBook.baseCurrencyCode);

  List<ExchangeRate> get exchangeRates =>
      _exchangeRatesView ??= List<ExchangeRate>.unmodifiable(
        _exchangeRates.where((rate) => rate.bookId == _activeBookId).toList()
          ..sort((a, b) {
            final byCode = a.currencyCode.compareTo(b.currencyCode);
            if (byCode != 0) return byCode;
            final byDate = b.effectiveDate.compareTo(a.effectiveDate);
            return byDate != 0 ? byDate : b.id.compareTo(a.id);
          }),
      );

  /// 某账本的汇率（只读，按币种与生效日倒序）。
  List<ExchangeRate> exchangeRatesForBook(String bookId) =>
      List<ExchangeRate>.unmodifiable(
        _exchangeRates.where((rate) => rate.bookId == bookId).toList()
          ..sort((a, b) {
            final byCode = a.currencyCode.compareTo(b.currencyCode);
            if (byCode != 0) return byCode;
            final byDate = b.effectiveDate.compareTo(a.effectiveDate);
            return byDate != 0 ? byDate : b.id.compareTo(a.id);
          }),
      );

  ExchangeRate? exchangeRateFor(String currencyCode, DateTime date) {
    return exchangeRateAt(
      bookId: _activeBookId,
      baseCurrencyCode: activeBook.baseCurrencyCode,
      currencyCode: currencyCode,
      date: date,
      rates: _exchangeRates,
    );
  }

  double? rateToBaseFor(String currencyCode, DateTime date) {
    return rateToBaseAt(
      bookId: _activeBookId,
      baseCurrencyCode: activeBook.baseCurrencyCode,
      currencyCode: currencyCode,
      date: date,
      rates: _exchangeRates,
    );
  }

  CurrencyConversionResult convertAmount({
    required int amount,
    required String sourceCurrencyCode,
    required String targetCurrencyCode,
    required DateTime date,
  }) {
    return convertCurrencyAmount(
      amount: amount,
      sourceCurrencyCode: sourceCurrencyCode,
      targetCurrencyCode: targetCurrencyCode,
      baseCurrencyCode: activeBook.baseCurrencyCode,
      bookId: _activeBookId,
      date: date,
      rates: _exchangeRates,
    );
  }

  ConvertedAccountBalances accountBalancesInBase({
    Iterable<Account>? accounts,
    DateTime? date,
  }) {
    return convertAccountBalancesToBase(
      accounts: accounts ?? this.accounts,
      balanceOf: accountBalance,
      bookId: _activeBookId,
      baseCurrencyCode: activeBook.baseCurrencyCode,
      date: date ?? DateTime.now(),
      rates: _exchangeRates,
    );
  }

  bool ledgerBookHasFinancialData(String bookId) {
    bool hasBudget(Map<String, int> budgets) => budgets.entries.any(
      (entry) => entry.key.startsWith('$bookId:') && entry.value != 0,
    );

    return _entries.any((entry) => entry.bookId == bookId) ||
        _accounts.any(
          (account) =>
              account.bookId == bookId &&
              (account.initialBalance != 0 || account.creditLimit != null),
        ) ||
        _recurringRules.any((rule) => rule.bookId == bookId) ||
        _exchangeRates.any((rate) => rate.bookId == bookId) ||
        hasBudget(_monthlyBudgets) ||
        hasBudget(_categoryBudgets) ||
        (_dailyBudgets[bookId] ?? 0) != 0;
  }

  bool accountCurrencyLocked(Account account) {
    return account.initialBalance != 0 ||
        account.creditLimit != null ||
        _entries.any(
          (entry) =>
              entry.bookId == account.bookId &&
              entryTouchesAccount(entry, account.id),
        );
  }

  ({int accounts, int entries, int recurringRules, int budgetSettings})
  currencyReinterpretImpact(String bookId) {
    bool belongsToBook(String key) => key.startsWith('$bookId:');
    return (
      accounts: _accounts.where((account) => account.bookId == bookId).length,
      entries: _entries.where((entry) => entry.bookId == bookId).length,
      recurringRules: _recurringRules
          .where((rule) => rule.bookId == bookId)
          .length,
      budgetSettings:
          _monthlyBudgets.keys.where(belongsToBook).length +
          _categoryBudgets.keys.where(belongsToBook).length +
          ((_dailyBudgets[bookId] ?? 0) != 0 ? 1 : 0),
    );
  }

  List<Account> get accounts => _accountsView ??= List<Account>.unmodifiable(
    _accounts.where((account) => account.bookId == _activeBookId),
  );

  /// 某账本的账户（只读，供 AI 对话等跨账本读取入口使用）。
  List<Account> accountsForBook(String bookId) => List<Account>.unmodifiable(
    _accounts.where((account) => account.bookId == bookId),
  );

  /// 某账本应使用的金额单位显示口径（AI 对话等非活动账本结果使用）。
  MoneyCodeDisplay moneyCodeDisplayForBook(String bookId) {
    final book = ledgerBooks.where((item) => item.id == bookId).firstOrNull;
    if (book == null) return amount_format.activeMoneyCodeDisplay;
    final multiple = bookUsesMultipleCurrencies(
      bookId: bookId,
      baseCurrencyCode: book.baseCurrencyCode,
      accounts: accountsForBook(bookId),
      entries: entriesForBook(bookId),
      rules: _recurringRules.where((rule) => rule.bookId == bookId),
      rates: exchangeRatesForBook(bookId),
    );
    return amount_format.hideUnitInSingleCurrency && !multiple
        ? MoneyCodeDisplay.none
        : amount_format.preferredMoneyCodeDisplay;
  }

  /// 构建一次 AI turn 使用的冻结账本快照。
  ///
  /// 余额与预算在这里一次求值；之后的工具执行和结果展示不得再读取 Controller。
  AiLedgerSnapshot aiLedgerSnapshotForBook(String bookId, {DateTime? now}) {
    final book = ledgerBooks.where((item) => item.id == bookId).firstOrNull;
    if (book == null) {
      throw ArgumentError.value(bookId, 'bookId', '未知账本');
    }
    final accounts = accountsForBook(bookId);
    final startDay = clampBudgetCycleStartDay(
      _budgetCycleStartDays[bookId] ?? naturalMonthStartDay,
    );
    final prefix = '$bookId:';
    var defaultMonthlyBudget = 0;
    final monthlyBudgetByMonth = <String, int>{};
    for (final entry in _monthlyBudgets.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final suffix = entry.key.substring(prefix.length);
      if (suffix == _budgetDefaultMonthSegment) {
        defaultMonthlyBudget = entry.value;
      } else if (_budgetMonthKeyPattern.hasMatch(suffix)) {
        monthlyBudgetByMonth[suffix] = entry.value;
      }
    }
    final defaultCategoryBudgetByCategory = <String, int>{};
    final categoryBudgetByMonthAndCategory = <String, int>{};
    for (final entry in _categoryBudgets.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final suffix = entry.key.substring(prefix.length);
      final separator = suffix.indexOf(':');
      if (separator <= 0 || separator == suffix.length - 1) continue;
      final monthOrDefault = suffix.substring(0, separator);
      final categoryId = suffix.substring(separator + 1);
      if (monthOrDefault == _budgetDefaultMonthSegment) {
        defaultCategoryBudgetByCategory[categoryId] = entry.value;
      } else if (_budgetMonthKeyPattern.hasMatch(monthOrDefault)) {
        categoryBudgetByMonthAndCategory[suffix] = entry.value;
      }
    }
    return AiLedgerSnapshot(
      bookId: bookId,
      bookName: book.name,
      baseCurrencyCode: book.baseCurrencyCode,
      capturedAt: now ?? DateTime.now(),
      entries: entriesForBook(bookId),
      accounts: accounts,
      categories: categoriesForBook(bookId),
      tags: tagsForBook(bookId),
      exchangeRates: exchangeRatesForBook(bookId),
      balanceByAccountId: <String, int>{
        for (final account in accounts) account.id: accountBalance(account),
      },
      budget: AiBudgetSnapshot(
        cycleStartDay: startDay,
        monthlyBudgetByMonth: monthlyBudgetByMonth,
        defaultMonthlyBudget: defaultMonthlyBudget,
        categoryBudgetByMonthAndCategory: categoryBudgetByMonthAndCategory,
        defaultCategoryBudgetByCategory: defaultCategoryBudgetByCategory,
      ),
    );
  }

  List<AccountGroup> get accountGroups {
    return _accountGroupsView ??= List<AccountGroup>.unmodifiable(
      _accountGroups.where((group) => group.bookId == _activeBookId).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
    );
  }

  /// 当前账本的分类（按排序顺序）。分类属于账本，这里只返回活动账本自己的集合；
  /// 写入路径一律取私有的全量列表 [_categories]，不要用这个 getter 拼「保存整表」的入参。
  List<Category> get categories =>
      _categoriesView ??= List<Category>.unmodifiable(
        _categories.where((category) => category.bookId == _activeBookId),
      );

  /// 某账本的分类（读写跨账本数据的路径用，例如桌面小组件投影）。
  List<Category> categoriesForBook(String bookId) =>
      List<Category>.unmodifiable(
        _categories.where((category) => category.bookId == bookId),
      );

  /// 当前账本的标签（按创建/排序顺序）。标签属于账本。
  List<Tag> get tags =>
      List<Tag>.unmodifiable(_tags.where((tag) => tag.bookId == _activeBookId));

  /// 某账本的标签（读写跨账本数据的路径用，与 [categoriesForBook] 对称）。
  List<Tag> tagsForBook(String bookId) =>
      List<Tag>.unmodifiable(_tags.where((tag) => tag.bookId == bookId));

  /// 当前账本的标签；标签属于账本，跨账本一律用 [tagsForBook]（与 [categoryById]
  /// 只解析当前账本的口径一致）。
  Tag? tagById(String id) => _tags
      .where((tag) => tag.id == id && tag.bookId == _activeBookId)
      .firstOrNull;

  /// 某标签在当前账本被多少笔交易使用（分类/标签的笔数口径一律只看当前账本）。
  int tagUsageCount(String tagId) {
    return _entries
        .where(
          (entry) =>
              entry.bookId == _activeBookId && entry.tagIds.contains(tagId),
        )
        .length;
  }

  /// 某交易的图片附件（按加入顺序）。
  List<Attachment> attachmentsForEntry(String entryId) {
    return List<Attachment>.unmodifiable(
      _attachments.where((a) => a.entryId == entryId),
    );
  }

  int attachmentCountForEntry(String entryId) {
    return _attachments.where((a) => a.entryId == entryId).length;
  }

  // id 生成（_generateId / _idSeq）已下沉到 _ControllerState，便于载入期的
  // _syncRefundData() 等基础流程合成条目时复用。

  /// 写入一张新附件并返回其元数据（此时尚未落库）。
  ///
  /// 编辑期先把字节落盘，保存时只提交元数据；用户取消编辑留下的文件由孤儿回收清理，
  /// 不会污染账目。附件 id 全局唯一，未落库文件不会被误当成已引用数据。
  Future<Attachment> stageNewAttachment({
    required String entryId,
    required Uint8List bytes,
    String mimeType = 'image/jpeg',
  }) async {
    final id = _generateId('att');
    await _attachmentStore.writeBytes(id, bytes);
    return Attachment(
      id: id,
      entryId: entryId,
      mimeType: mimeType,
      byteSize: bytes.length,
    );
  }

  /// 为交易新增一张图片附件（[bytes] 为压缩后的 JPEG 字节）。
  Future<void> addAttachment(String entryId, Uint8List bytes) async {
    if (bytes.isEmpty) {
      return;
    }
    final attachment = await stageNewAttachment(entryId: entryId, bytes: bytes);
    _attachments.add(attachment);
    _persistAttachments();
    notifyListeners();
  }

  void removeAttachment(String attachmentId) {
    final before = _attachments.length;
    _attachments.removeWhere((a) => a.id == attachmentId);
    if (_attachments.length == before) {
      return;
    }
    // 落库成功后再删文件，避免落库失败留下「有行无文件」的不可读附件。
    _persistAttachments(deleteFilesAfter: <String>[attachmentId]);
    notifyListeners();
  }

  // ---- 周期记账 ----

  /// 当前账本下的周期记账规则（按加入顺序）。
  List<RecurringRule> get recurringRules => List<RecurringRule>.unmodifiable(
    _recurringRules.where((rule) => rule.bookId == _activeBookId),
  );

  void addRecurringRule(RecurringRule rule) {
    _recurringRules.add(rule);
    _persistRecurringRules();
    notifyListeners();
  }

  void updateRecurringRule(RecurringRule rule) {
    final index = _recurringRules.indexWhere((item) => item.id == rule.id);
    if (index == -1) {
      return;
    }
    _recurringRules[index] = rule;
    _persistRecurringRules();
    notifyListeners();
  }

  void setRecurringRuleActive(String ruleId, bool active) {
    final index = _recurringRules.indexWhere((item) => item.id == ruleId);
    if (index == -1) {
      return;
    }
    _recurringRules[index] = _recurringRules[index].copyWith(active: active);
    _persistRecurringRules();
    notifyListeners();
  }

  void deleteRecurringRule(String ruleId) {
    final before = _recurringRules.length;
    _recurringRules.removeWhere((item) => item.id == ruleId);
    if (_recurringRules.length == before) {
      return;
    }
    _persistRecurringRules();
    notifyListeners();
  }

  /// Persists one recurring-rule editor draft before publishing it in memory.
  Future<bool> saveRecurringRuleDraft(
    RecurringRule rule, {
    required bool isNew,
  }) async {
    final book = ledgerBooks
        .where((book) => book.id == rule.bookId)
        .firstOrNull;
    if (book == null || !_validRecurringRuleCurrencyAmounts(rule, book)) {
      return false;
    }
    final next = List<RecurringRule>.of(_recurringRules);
    if (isNew) {
      next.add(rule);
    } else {
      final index = next.indexWhere((item) => item.id == rule.id);
      if (index == -1) {
        return false;
      }
      next[index] = rule;
    }
    try {
      await _repository.saveRecurringRules(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _recurringRules
      ..clear()
      ..addAll(next);
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  bool _validRecurringRuleCurrencyAmounts(RecurringRule rule, LedgerBook book) {
    bool positive(int? value) => value != null && value > 0;
    final account = _accounts
        .where(
          (account) =>
              account.id == rule.accountId && account.bookId == rule.bookId,
        )
        .firstOrNull;
    final toAccount = _accounts
        .where(
          (account) =>
              account.id == rule.toAccountId && account.bookId == rule.bookId,
        )
        .firstOrNull;
    if (!CurrencyCatalog.isSupported(rule.currencyCode) ||
        !positive(rule.amount) ||
        rule.accountId.isEmpty && rule.accountAmount != null ||
        rule.accountId.isNotEmpty && !positive(rule.accountAmount) ||
        rule.accountId.isNotEmpty && account == null ||
        rule.toAccountId?.isNotEmpty == true && toAccount == null ||
        rule.categoryId.isNotEmpty &&
            !_categories.any(
              (category) =>
                  category.id == rule.categoryId &&
                  category.bookId == rule.bookId,
            )) {
      return false;
    }
    if (rule.type == EntryType.transfer) {
      return rule.baseAmount == 0 &&
          rule.accountId.isNotEmpty &&
          rule.toAccountId != null &&
          rule.toAccountId!.isNotEmpty &&
          rule.toAccountId != rule.accountId &&
          positive(rule.toAccountAmount) &&
          (account == null || rule.currencyCode == account.currencyCode) &&
          (toAccount == null || rule.toAccountId == toAccount.id);
    }
    return positive(rule.baseAmount) &&
        rule.toAccountId == null &&
        rule.toAccountAmount == null;
  }

  /// Persists the active switches edited on the recurring-rule list as a batch.
  Future<bool> saveRecurringActiveDraft(Map<String, bool> activeById) async {
    final next = _recurringRules
        .map(
          (rule) => activeById.containsKey(rule.id)
              ? rule.copyWith(active: activeById[rule.id])
              : rule,
        )
        .toList();
    try {
      await _repository.saveRecurringRules(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _recurringRules
      ..clear()
      ..addAll(next);
    notifyListeners();
    return true;
  }

  // ---- 本地汇率 ----

  Future<bool> saveExchangeRateDraft({
    String? id,
    required String currencyCode,
    required DateTime effectiveDate,
    required double rateToBase,
    ExchangeRateSource source = ExchangeRateSource.manual,
  }) async {
    final code = currencyCode.trim().toUpperCase();
    final baseCode = activeBook.baseCurrencyCode.toUpperCase();
    if (activeBook.currencySetupStatus != CurrencySetupStatus.confirmed ||
        !CurrencyCatalog.isSupported(code) ||
        code == baseCode ||
        !isValidExchangeRate(rateToBase)) {
      return false;
    }
    final date = DateTime(
      effectiveDate.year,
      effectiveDate.month,
      effectiveDate.day,
    );
    final idIndex = id == null
        ? -1
        : _exchangeRates.indexWhere(
            (rate) => rate.bookId == _activeBookId && rate.id == id,
          );
    final keyIndex = _exchangeRates.indexWhere(
      (rate) =>
          rate.bookId == _activeBookId &&
          rate.baseCurrencyCode == baseCode &&
          rate.currencyCode == code &&
          currencyDateKey(rate.effectiveDate) == currencyDateKey(date),
    );
    if (idIndex != -1 && keyIndex != -1 && idIndex != keyIndex) return false;
    final existingIndex = idIndex != -1 ? idIndex : keyIndex;
    final now = DateTime.now();
    final existing = existingIndex == -1 ? null : _exchangeRates[existingIndex];
    final candidate = ExchangeRate(
      id: existing?.id ?? id ?? _generateId('rate'),
      bookId: _activeBookId,
      baseCurrencyCode: baseCode,
      currencyCode: code,
      effectiveDate: date,
      rateToBase: rateToBase,
      source: source,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    final next = List<ExchangeRate>.of(_exchangeRates);
    if (existingIndex == -1) {
      next.add(candidate);
    } else {
      next[existingIndex] = candidate;
    }
    try {
      await _repository.saveExchangeRates(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _exchangeRates
      ..clear()
      ..addAll(next);
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  Future<bool> deleteExchangeRate(String id) async {
    final next = <ExchangeRate>[
      for (final rate in _exchangeRates)
        if (rate.id != id || rate.bookId != _activeBookId) rate,
    ];
    if (next.length == _exchangeRates.length) return false;
    try {
      await _repository.saveExchangeRates(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _exchangeRates
      ..clear()
      ..addAll(next);
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  /// Returns due rules in the active ledger that cannot currently be posted
  /// because one or more local rates are missing.
  Map<String, Set<String>> dueRecurringMissingRates(DateTime now) {
    final result = <String, Set<String>>{};
    for (final rule in recurringRules.where((rule) => rule.active)) {
      final dueDates = dueDatesFor(rule, now);
      if (dueDates.isEmpty) continue;
      for (final due in dueDates) {
        final materialized = _materializeRecurringEntry(rule, due);
        if (materialized.missingCodes.isNotEmpty) {
          result[rule.id] = materialized.missingCodes;
          break;
        }
      }
    }
    return result;
  }

  ({LedgerEntry? entry, Set<String> missingCodes}) _materializeRecurringEntry(
    RecurringRule rule,
    DateTime due,
  ) {
    final book = ledgerBooks
        .where((book) => book.id == rule.bookId)
        .firstOrNull;
    if (book == null) return (entry: null, missingCodes: const <String>{});
    final account = _accounts
        .where(
          (account) =>
              account.id == rule.accountId && account.bookId == rule.bookId,
        )
        .firstOrNull;
    final toAccount = _accounts
        .where(
          (account) =>
              account.id == rule.toAccountId && account.bookId == rule.bookId,
        )
        .firstOrNull;
    final sourceCode = rule.type == EntryType.transfer && account != null
        ? account.currencyCode
        : rule.currencyCode;
    final id = 'entry_recur_${rule.id}_${due.millisecondsSinceEpoch}';
    if (rule.ratePolicy == RecurringRatePolicy.fixedAmounts) {
      return (
        entry: LedgerEntry(
          id: id,
          bookId: rule.bookId,
          type: rule.type,
          amount: rule.amount,
          currencyCode: sourceCode,
          accountAmount: rule.accountId.isEmpty ? null : rule.accountAmount,
          toAccountAmount: rule.type == EntryType.transfer
              ? rule.toAccountAmount
              : null,
          baseAmount: rule.type == EntryType.transfer ? 0 : rule.baseAmount,
          conversionSource: ConversionSource.manual,
          categoryId: rule.categoryId,
          accountId: rule.accountId,
          toAccountId: rule.type == EntryType.transfer
              ? rule.toAccountId
              : null,
          note: rule.note,
          occurredAt: due,
        ),
        missingCodes: const <String>{},
      );
    }

    final missing = <String>{};
    int? converted(String targetCode) {
      final result = convertCurrencyAmount(
        amount: rule.amount,
        sourceCurrencyCode: sourceCode,
        targetCurrencyCode: targetCode,
        baseCurrencyCode: book.baseCurrencyCode,
        bookId: rule.bookId,
        date: due,
        rates: _exchangeRates,
      );
      if (result is ConvertedCurrencyAmount) return result.amount;
      if (result is MissingCurrencyRate) missing.addAll(result.currencyCodes);
      return null;
    }

    final accountAmount = rule.accountId.isEmpty
        ? null
        : converted(account?.currencyCode ?? sourceCode);
    final toAccountAmount = rule.type == EntryType.transfer
        ? converted(toAccount?.currencyCode ?? sourceCode)
        : null;
    final baseAmount = rule.type == EntryType.transfer
        ? 0
        : converted(book.baseCurrencyCode);
    if (missing.isNotEmpty ||
        rule.accountId.isNotEmpty && accountAmount == null ||
        rule.type == EntryType.transfer && toAccountAmount == null ||
        rule.type != EntryType.transfer && baseAmount == null) {
      return (entry: null, missingCodes: missing);
    }
    return (
      entry: LedgerEntry(
        id: id,
        bookId: rule.bookId,
        type: rule.type,
        amount: rule.amount,
        currencyCode: sourceCode,
        accountAmount: accountAmount,
        toAccountAmount: toAccountAmount,
        baseAmount: baseAmount!,
        conversionSource: ConversionSource.rateTable,
        categoryId: rule.categoryId,
        accountId: rule.accountId,
        toAccountId: rule.type == EntryType.transfer ? rule.toAccountId : null,
        note: rule.note,
        occurredAt: due,
      ),
      missingCodes: const <String>{},
    );
  }

  /// Atomically posts all due recurring entries and advances only dates that
  /// were successfully materialized. A missing rate leaves that due date in
  /// place for retry. Returns -1 if persistence fails.
  Future<int> applyDueRecurring(DateTime now) async {
    var generated = 0;
    final nextEntries = List<LedgerEntry>.of(_entries);
    final nextRules = List<RecurringRule>.of(_recurringRules);
    final existingIds = nextEntries.map((e) => e.id).toSet();
    for (var i = 0; i < nextRules.length; i++) {
      final rule = nextRules[i];
      final dueDates = dueDatesFor(rule, now);
      if (dueDates.isEmpty) {
        continue;
      }
      DateTime? lastProcessed;
      for (final due in dueDates) {
        final id = 'entry_recur_${rule.id}_${due.millisecondsSinceEpoch}';
        if (!existingIds.add(id)) {
          lastProcessed = due;
          continue;
        }
        final materialized = _materializeRecurringEntry(rule, due);
        if (materialized.entry == null) {
          existingIds.remove(id);
          break;
        }
        nextEntries.add(materialized.entry!);
        generated += 1;
        lastProcessed = due;
      }
      if (lastProcessed != null) {
        nextRules[i] = rule.copyWith(
          nextRunDate: advanceRecurring(
            lastProcessed,
            rule.frequency,
            anchorDay: rule.startDate.day,
          ),
        );
      }
    }
    final rulesChanged = !listEquals(nextRules, _recurringRules);
    if (generated == 0 && !rulesChanged) return 0;
    nextEntries.sort(_compareEntriesLatestFirst);
    try {
      await _repository.saveRecurringGeneration(
        entries: nextEntries,
        recurringRules: nextRules,
      );
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return -1;
    }
    _entries
      ..clear()
      ..addAll(nextEntries);
    _recurringRules
      ..clear()
      ..addAll(nextRules);
    _markWidgetProjectionChanged();
    notifyListeners();
    return generated;
  }

  ThemePreference get themePreference => _themePreference;

  UserProfile get profile => _profile;

  String get assetCoverUrl => _assetCoverUrl;

  bool get hapticsEnabled => _hapticsEnabled;

  AssetAccountViewMode get assetAccountViewMode => _assetAccountViewMode;

  BackupSettings get backupSettings => _backupSettings;

  void _persistBackupSettings() {
    _store.write(_backupSettingsKey, _backupSettings.encode());
  }

  /// 保存用户选择的备份目录（Android SAF 树 URI 或桌面路径）。
  void setBackupDirectory(String uri, String label) {
    _backupSettings = _backupSettings.copyWith(
      directoryUri: uri,
      directoryLabel: label,
    );
    _persistBackupSettings();
    notifyListeners();
  }

  /// 清除备份目录，同时关闭自动备份。
  void clearBackupDirectory() {
    _backupSettings = _backupSettings.copyWith(
      clearDirectory: true,
      frequency: BackupFrequency.manual,
    );
    _persistBackupSettings();
    notifyListeners();
  }

  void setBackupFrequency(BackupFrequency frequency) {
    _backupSettings = _backupSettings.copyWith(frequency: frequency);
    _persistBackupSettings();
    notifyListeners();
  }

  void setBackupIntervalHours(int hours) {
    _backupSettings = _backupSettings.copyWith(
      intervalHours: hours < 1 ? 1 : hours,
    );
    _persistBackupSettings();
    notifyListeners();
  }

  void setBackupRetention(int retention) {
    _backupSettings = _backupSettings.copyWith(
      retention: retention < 1 ? 1 : retention,
    );
    _persistBackupSettings();
    notifyListeners();
  }

  /// 备份成功后记录时间，供自动备份频率判断与「上次备份时间」展示。
  void recordBackupTime(DateTime time) {
    _backupSettings = _backupSettings.copyWith(lastBackupAt: time);
    _persistBackupSettings();
    notifyListeners();
  }

  /// 备份加密口令（明文存本机 KV，供自动备份无人值守加密；空表示不加密）。
  /// 保护的是离开设备的备份文件，本机数据本身已在应用私有存储内。
  String get backupPassphrase => _backupPassphrase;

  bool get backupEncryptionEnabled => _backupPassphrase.isNotEmpty;

  void setBackupPassphrase(String passphrase) {
    _backupPassphrase = passphrase;
    if (passphrase.isEmpty) {
      _store.delete(_backupPassphraseKey);
    } else {
      _store.write(_backupPassphraseKey, passphrase);
    }
    notifyListeners();
  }

  /// 清除加密口令：后续备份不再加密（已加密的旧文件仍需原口令导入）。
  void clearBackupPassphrase() => setBackupPassphrase('');

  /// WebDAV 备份配置（地址/账号/密码/是否自动上传）；密码明文存本机 KV。
  WebdavConfig get webdavConfig => _webdavConfig;

  void setWebdavConfig(WebdavConfig config) {
    _webdavConfig = config;
    if (config.isConfigured) {
      _store.write(_webdavKey, config.encode());
    } else {
      _store.delete(_webdavKey);
    }
    notifyListeners();
  }

  /// 显式保存「自动上传到 WebDAV」开关（云备份子页的 AutoSave 用）。
  /// 只有平台确认写入成功后才更新内存镜像。
  Future<bool> saveWebdavAutoUpload(bool enabled) async {
    final next = _webdavConfig.copyWith(autoUpload: enabled);
    if (next.isConfigured) {
      try {
        await _store.writeAndFlush(_webdavKey, next.encode());
      } catch (error, stackTrace) {
        _handlePersistError(error, stackTrace);
        return false;
      }
    }
    _webdavConfig = next;
    notifyListeners();
    return true;
  }

  /// 显式保存自动备份频率/间隔/保留份数（备份设置子页的 AutoSave 用）。
  /// 目的地（本地目录 / WebDAV 自动上传）由各自的配置独立管理。
  Future<bool> saveBackupSettingsDraft({
    required BackupFrequency frequency,
    required int intervalHours,
    required int retention,
  }) async {
    final next = _backupSettings.copyWith(
      frequency: frequency,
      intervalHours: intervalHours < 1 ? 1 : intervalHours,
      retention: retention < 1 ? 1 : retention,
    );
    try {
      await _store.writeAndFlush(_backupSettingsKey, next.encode());
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _backupSettings = next;
    notifyListeners();
    return true;
  }

  void clearWebdavConfig() {
    _webdavConfig = const WebdavConfig();
    _store.delete(_webdavKey);
    notifyListeners();
  }

  List<Category> categoriesForType(EntryType type) {
    return categoriesFor(type, categories);
  }

  /// 某账本内带指定语义键的分类；没有则返回 null。
  Category? categoryByKey(String bookId, String key) => _categories
      .where((category) => category.bookId == bookId && category.key == key)
      .firstOrNull;

  /// 系统分类（余额调整）在该账本内的 id；该账本缺失时补建一条并落库。
  /// 系统分类随默认分类播种、用户不能删除，这里只是兜底（异构备份可能缺）。
  String _ensureBalanceAdjustCategoryId(String bookId, EntryType type) {
    final key = balanceAdjustCategoryKey(type);
    final existing = categoryByKey(bookId, key);
    if (existing != null) {
      return existing.id;
    }
    final created = buildBalanceAdjustCategory(
      _generateId('category'),
      bookId,
      type,
      english: _seedEnglish,
    );
    _categories.add(created);
    _persistCategories();
    return created.id;
  }

  Category categoryById(String id) {
    return categoryByIdFrom(categories, id);
  }

  /// 指定类型的顶级分类（多级分类树的根）。
  List<Category> rootCategoriesForType(EntryType type) {
    return rootCategories(categories, type);
  }

  /// 某分类的直接子分类。
  List<Category> childCategories(String parentId) {
    return childrenOf(categories, parentId);
  }

  /// 某分类的完整路径标签，如「餐饮 / 咖啡」。
  String categoryPathLabel(String id) {
    return pathLabel(categories, id);
  }

  /// 前序展开某类型的整棵分类树（携带层级深度），供缩进列表渲染。
  List<CategoryNode> categoryTreeForType(EntryType type) {
    return flattenTree(categories, type);
  }

  /// 当前账本的预算周期起始日（1–28，默认 1 = 自然月）。预算体系（预算页 / 预算
  /// 面板 / 预算小组件）按此周期取数；统计报表仍按自然月。
  int get budgetCycleStartDay => clampBudgetCycleStartDay(
    _budgetCycleStartDays[_activeBookId] ?? naturalMonthStartDay,
  );

  /// 当前账本是否启用了自定义预算周期（起始日 ≠ 1）。文案据此在「本月/本期」间切换。
  bool get budgetCycleIsCustom => budgetCycleStartDay != naturalMonthStartDay;

  void setBudgetCycleStartDay(int day) {
    final clamped = clampBudgetCycleStartDay(day);
    if (clamped == budgetCycleStartDay) {
      return;
    }
    // 默认值不落键：与「未设置」等价，备份/存储里不留冗余项。
    if (clamped == naturalMonthStartDay) {
      _budgetCycleStartDays.remove(_activeBookId);
    } else {
      _budgetCycleStartDays[_activeBookId] = clamped;
    }
    _persistBudgetCycleStartDays();
    notifyListeners();
  }

  /// 键月为 [keyMonth] 的预算周期窗口（当前账本起始日）。预算的存取键仍是键月
  /// `yyyy-MM`（见 [monthlyBudget]），此窗口决定「这一期」聚合哪些交易。
  DateWindow budgetWindow(DateTime keyMonth) =>
      budgetCycleOfKeyMonth(keyMonth, budgetCycleStartDay);

  /// 某账本某键月的预算周期窗口（只读）。
  DateWindow budgetWindowForBook(String bookId, DateTime keyMonth) =>
      budgetCycleOfKeyMonth(
        keyMonth,
        clampBudgetCycleStartDay(
          _budgetCycleStartDays[bookId] ?? naturalMonthStartDay,
        ),
      );

  /// 包含 [date] 的预算周期的键月（当前账本起始日）——面板/小组件用「现在」换算
  /// 出应读取哪一期的预算。
  DateTime budgetKeyMonthFor(DateTime date) =>
      budgetCycleKeyMonthFor(date, budgetCycleStartDay);

  /// 某账本中 [date] 所属预算期的键月（只读）。
  DateTime budgetKeyMonthForBook(String bookId, DateTime date) =>
      budgetCycleKeyMonthFor(
        date,
        clampBudgetCycleStartDay(
          _budgetCycleStartDays[bookId] ?? naturalMonthStartDay,
        ),
      );

  /// 当前账本的「默认月预算」：设一次每月自动沿用（0 = 未设默认）。存于预算表的
  /// 哨兵键 `bookId:default`，与逐月键 `bookId:yyyy-MM` 天然不冲突。
  int get defaultMonthlyBudget =>
      _monthlyBudgets[_defaultMonthlyBudgetKey(_activeBookId)] ?? 0;

  void setDefaultMonthlyBudget(int amount) {
    final key = _defaultMonthlyBudgetKey(_activeBookId);
    if (amount <= 0) {
      _monthlyBudgets.remove(key);
    } else {
      _monthlyBudgets[key] = amount;
    }
    _persistBudgets();
    notifyListeners();
  }

  /// 某键月的实际月预算：单月覆盖优先，否则沿用默认月预算，都没有则 0。
  int monthlyBudget(DateTime month) =>
      _monthlyBudgets['$_activeBookId:${_monthKey(month)}'] ??
      defaultMonthlyBudget;

  /// 某账本某键月的实际月预算（只读）。
  int monthlyBudgetForBook(String bookId, DateTime month) =>
      _monthlyBudgets['$bookId:${_monthKey(month)}'] ??
      _monthlyBudgets[_defaultMonthlyBudgetKey(bookId)] ??
      0;

  /// 该键月是否设了单独的覆盖值（用于区分「沿用默认」与「本月单独」）。
  bool monthlyBudgetIsOverride(DateTime month) =>
      _monthlyBudgets.containsKey('$_activeBookId:${_monthKey(month)}');

  /// 设某键月的单月覆盖（amount 可为 0，表示「本月不设预算」；恢复默认沿用请用
  /// [clearMonthlyBudgetOverride]）。
  void setMonthlyBudget(DateTime month, int amount) {
    _monthlyBudgets['$_activeBookId:${_monthKey(month)}'] = amount <= 0
        ? 0
        : amount;
    _persistBudgets();
    notifyListeners();
  }

  /// 清除某键月的单月覆盖，回到沿用默认月预算。
  void clearMonthlyBudgetOverride(DateTime month) {
    if (_monthlyBudgets.remove('$_activeBookId:${_monthKey(month)}') != null) {
      _persistBudgets();
      notifyListeners();
    }
  }

  /// 当前账本某分类的「默认预算」：设一次每月自动沿用（0 = 未设）。
  int defaultCategoryBudget(String categoryId) =>
      _categoryBudgets[_defaultCategoryBudgetKey(_activeBookId, categoryId)] ??
      0;

  void setDefaultCategoryBudget(String categoryId, int amount) {
    final key = _defaultCategoryBudgetKey(_activeBookId, categoryId);
    if (amount <= 0) {
      _categoryBudgets.remove(key);
    } else {
      _categoryBudgets[key] = amount;
    }
    _persistCategoryBudgets();
    notifyListeners();
  }

  /// 某键月某分类的实际预算：单月覆盖优先，否则沿用分类默认，都没有则 0。
  int categoryBudget(DateTime month, String categoryId) =>
      _categoryBudgets[_categoryBudgetKey(_activeBookId, month, categoryId)] ??
      defaultCategoryBudget(categoryId);

  /// 某账本某键月某分类的实际预算（只读）。
  int categoryBudgetForBook(String bookId, DateTime month, String categoryId) =>
      _categoryBudgets[_categoryBudgetKey(bookId, month, categoryId)] ??
      _categoryBudgets[_defaultCategoryBudgetKey(bookId, categoryId)] ??
      0;

  /// 该键月的分类是否设置了单独覆盖值。只检查当前账本的单期键，不把默认预算
  /// 视为覆盖，供总览页区分「本期单独」与「沿用默认」。
  bool categoryBudgetIsOverride(DateTime month, String categoryId) =>
      _categoryBudgets.containsKey(
        _categoryBudgetKey(_activeBookId, month, categoryId),
      );

  /// 设某键月某分类的单月覆盖（0 = 移除覆盖，回到沿用分类默认）。
  void setCategoryBudget(DateTime month, String categoryId, int amount) {
    final key = _categoryBudgetKey(_activeBookId, month, categoryId);
    if (amount <= 0) {
      _categoryBudgets.remove(key);
    } else {
      _categoryBudgets[key] = amount;
    }
    _persistCategoryBudgets();
    notifyListeners();
  }

  /// 清除某键月的分类单期覆盖，恢复沿用分类默认预算；没有默认值时回落 0。
  void clearCategoryBudgetOverride(DateTime month, String categoryId) {
    final key = _categoryBudgetKey(_activeBookId, month, categoryId);
    if (_categoryBudgets.remove(key) != null) {
      _persistCategoryBudgets();
      notifyListeners();
    }
  }

  /// 当前账本的每日花销上限（0 表示未设置）。
  int dailyBudget() {
    return _dailyBudgets[_activeBookId] ?? 0;
  }

  void setDailyBudget(int amount) {
    if (amount <= 0) {
      _dailyBudgets.remove(_activeBookId);
    } else {
      _dailyBudgets[_activeBookId] = amount;
    }
    _persistDailyBudgets();
    notifyListeners();
  }

  void setThemePreference(ThemePreference preference) {
    if (_themePreference == preference) {
      return;
    }
    _themePreference = preference;
    themePreferenceListenable.value = preference;
    _store.write(_themeKey, preference.name);
    notifyListeners();
  }

  ThemeColorPreference get themeColorPreference => _themeColorPreference;

  void setThemeColorPreference(ThemeColorPreference preference) {
    if (_themeColorPreference == preference) {
      return;
    }
    _themeColorPreference = preference;
    _store.write(_themeColorKey, preference.encode());
    themeColorPreferenceListenable.value = preference;
    notifyListeners();
  }

  LocalePreference get localePreference => _localePreference;

  /// 语言是设备本地偏好：不进 JSON 备份，初始化数据时保留。
  void setLocalePreference(LocalePreference preference) {
    if (_localePreference == preference) {
      return;
    }
    _localePreference = preference;
    localePreferenceListenable.value = preference;
    _store.write(_localeKey, preference.name);
    notifyListeners();
  }

  NavigationStylePreference get navigationStylePreference =>
      _navigationStylePreference;

  /// 底部导航栏样式是设备本地偏好：不进 JSON 备份，初始化数据时保留。
  void setNavigationStylePreference(NavigationStylePreference preference) {
    if (_navigationStylePreference == preference) {
      return;
    }
    _navigationStylePreference = preference;
    navigationStylePreferenceListenable.value = preference;
    _store.write(_navigationStyleKey, preference.name);
    notifyListeners();
  }

  /// 自动保存入口：先在平台确认写入成功，再发布样式变化。
  Future<bool> saveNavigationStyleDraft(
    NavigationStylePreference preference,
  ) async {
    if (_navigationStylePreference == preference) {
      return true;
    }
    try {
      await _store.writeAndFlush(_navigationStyleKey, preference.name);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _navigationStylePreference = preference;
    navigationStylePreferenceListenable.value = preference;
    notifyListeners();
    return true;
  }

  ReminderSettings get reminderSettings => _reminderSettings;

  /// 记账提醒配置变化时的回调（由 `main.dart` 注入，用于重排本地通知）。
  ValueChanged<ReminderSettings>? onReminderChanged;

  void setReminderSettings(ReminderSettings settings) {
    if (_reminderSettings == settings) {
      return;
    }
    _reminderSettings = settings;
    _store.write(_reminderKey, settings.encode());
    notifyListeners();
    onReminderChanged?.call(settings);
  }

  Future<bool> saveReminderSettingsDraft(ReminderSettings settings) async {
    try {
      await _store.writeAndFlush(_reminderKey, settings.encode());
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _reminderSettings = settings;
    notifyListeners();
    onReminderChanged?.call(settings);
    return true;
  }

  void setHapticsEnabled(bool enabled) {
    if (_hapticsEnabled == enabled) {
      return;
    }
    _hapticsEnabled = enabled;
    _syncHaptics();
    _store.write(_hapticsKey, enabled.toString());
    notifyListeners();
  }

  /// 首页 FAB（记一笔）的行为：手动记账（默认）或 AI 对话记账。设备本地偏好，
  /// 不进 JSON 备份、初始化保留。
  FabActionMode get fabActionMode => _fabActionMode;

  void setFabActionMode(FabActionMode mode) {
    _fabActionMode = mode;
    _store.write(_fabActionKey, mode.name);
    notifyListeners();
  }

  /// 金额数字键盘的数字排列。设备本地偏好，不影响账目数据。
  NumberPadLayout get numberPadLayout => _numberPadLayout;

  /// 首页走势卡片的自定义配置（各槽展示的指标、曲线序列、标题）。设备本地显示偏好，
  /// 不进 JSON 备份、初始化时保留。
  HomeTrendConfig get homeTrendConfig => _homeTrendConfig;

  void setHomeTrendConfig(HomeTrendConfig config) {
    _homeTrendConfig = config;
    _store.write(_homeTrendKey, config.encode());
    notifyListeners();
  }

  void resetHomeTrendConfig() {
    _homeTrendConfig = HomeTrendConfig.defaults;
    _store.delete(_homeTrendKey);
    notifyListeners();
  }

  Future<bool> saveBudgetSettingsDraft({
    required int defaultMonthlyBudget,
    required int dailyBudget,
    required int cycleStartDay,
    required Map<String, int> defaultCategoryBudgets,
  }) async {
    final nextMonthly = Map<String, int>.of(_monthlyBudgets);
    final monthlyKey = _defaultMonthlyBudgetKey(_activeBookId);
    if (defaultMonthlyBudget <= 0) {
      nextMonthly.remove(monthlyKey);
    } else {
      nextMonthly[monthlyKey] = defaultMonthlyBudget;
    }

    final nextCategories = Map<String, int>.of(_categoryBudgets)
      ..removeWhere(
        (key, _) =>
            key.startsWith('$_activeBookId:$_budgetDefaultMonthSegment:'),
      );
    for (final entry in defaultCategoryBudgets.entries) {
      if (entry.value > 0) {
        nextCategories[_defaultCategoryBudgetKey(_activeBookId, entry.key)] =
            entry.value;
      }
    }

    final nextDaily = Map<String, int>.of(_dailyBudgets);
    if (dailyBudget <= 0) {
      nextDaily.remove(_activeBookId);
    } else {
      nextDaily[_activeBookId] = dailyBudget;
    }

    final clampedStartDay = clampBudgetCycleStartDay(cycleStartDay);
    final nextCycleDays = Map<String, int>.of(_budgetCycleStartDays);
    if (clampedStartDay == naturalMonthStartDay) {
      nextCycleDays.remove(_activeBookId);
    } else {
      nextCycleDays[_activeBookId] = clampedStartDay;
    }
    final previousCycleJson = jsonEncode(_budgetCycleStartDays);
    try {
      await _store.writeAndFlush(_budgetCycleKey, jsonEncode(nextCycleDays));
      await _repository.saveBudgetSettings(
        monthlyBudgets: nextMonthly,
        categoryBudgets: nextCategories,
        dailyBudgets: nextDaily,
      );
    } catch (error, stackTrace) {
      try {
        await _store.writeAndFlush(_budgetCycleKey, previousCycleJson);
      } catch (_) {
        // 原错误已上报；回滚偏好也失败时保留同一条用户提示，避免重复噪音。
      }
      _handlePersistError(error, stackTrace);
      return false;
    }

    _monthlyBudgets
      ..clear()
      ..addAll(nextMonthly);
    _categoryBudgets
      ..clear()
      ..addAll(nextCategories);
    _dailyBudgets
      ..clear()
      ..addAll(nextDaily);
    _budgetCycleStartDays
      ..clear()
      ..addAll(nextCycleDays);
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  Future<bool> saveHomeTrendConfigDraft(HomeTrendConfig config) async {
    try {
      await _store.writeAndFlush(_homeTrendKey, config.encode());
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _homeTrendConfig = config;
    notifyListeners();
    return true;
  }

  /// 当前账本的默认付款账户 id；未设置、或该账户已删除/隐藏时返回 null。按账本
  /// 保存在设备偏好中，随 JSON 备份导出/恢复、初始化时随账户一起清空。
  /// 记账（手动/AI 未识别账户时）用它作默认账户。
  String? get defaultAccountId {
    final id = _defaultAccountIds[_activeBookId];
    if (id == null || id.isEmpty) {
      return null;
    }
    final valid = _accounts.any(
      (account) =>
          account.id == id &&
          account.bookId == _activeBookId &&
          !account.hidden,
    );
    return valid ? id : null;
  }

  void setDefaultAccountId(String? accountId) {
    if (accountId == null || accountId.isEmpty) {
      _defaultAccountIds.remove(_activeBookId);
    } else {
      _defaultAccountIds[_activeBookId] = accountId;
    }
    _persistDefaultAccounts();
    notifyListeners();
  }

  /// 账户编辑页显式提交默认账户偏好，KV 写入成功后才更新内存。
  Future<bool> saveDefaultAccountDraft(String? accountId) async {
    final next = Map<String, String>.of(_defaultAccountIds);
    if (accountId == null || accountId.isEmpty) {
      next.remove(_activeBookId);
    } else {
      next[_activeBookId] = accountId;
    }
    try {
      await _store.writeAndFlush(_defaultAccountKey, jsonEncode(next));
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _defaultAccountIds
      ..clear()
      ..addAll(next);
    notifyListeners();
    return true;
  }

  /// 金额小数位风格：按货币 minor unit 的标准精度，或去掉多余的尾随零。
  /// 全局显示偏好（不分账本），进 JSON 备份、初始化保留。经顶层量
  /// [amount_format.currencyFractionStyle] 让无 context 的金额格式化纯函数
  /// （小组件、通知、`series_math` 等）同步生效。
  CurrencyFractionStyle get currencyFractionStyle => _currencyFractionStyle;

  void setCurrencyFractionStyle(CurrencyFractionStyle value) {
    _currencyFractionStyle = value;
    amount_format.currencyFractionStyle = value;
    _store.write(_currencyFractionStyleKey, value.name);
    notifyListeners();
  }

  MoneyUnitStyle get moneyUnitStyle => _moneyUnitStyle;

  bool get hideUnitInSingleCurrency => _hideUnitInSingleCurrency;

  void setMoneyDisplayPreferences({
    required MoneyUnitStyle unitStyle,
    required bool hideInSingleCurrency,
  }) {
    if (_moneyUnitStyle == unitStyle &&
        _hideUnitInSingleCurrency == hideInSingleCurrency) {
      return;
    }
    _moneyUnitStyle = unitStyle;
    _hideUnitInSingleCurrency = hideInSingleCurrency;
    _store.write(_moneyUnitStyleKey, unitStyle.name);
    _store.write(_hideSingleCurrencyUnitKey, hideInSingleCurrency.toString());
    notifyListeners();
  }

  /// 记账自动识别（`category_suggest.dart` 的 `suggestEntry`）总开关：关闭后手动记账
  /// 页不再按历史自动填充类型/分类/标签/备注。全局偏好（不分账本），**默认开**，
  /// 进 JSON 备份、初始化保留。AI 草稿与导入草稿本就不走自动识别，不受此开关影响。
  bool get autoSuggestEnabled => _autoSuggestEnabled;

  /// 交易列表是否在每行显示该账户当时的结余。全局偏好（不分账本），**默认关**，
  /// 进 JSON 备份、初始化保留。
  bool get showRunningBalance => _showRunningBalance;

  /// 交易 id → 该账户在这笔交易之后的余额（当前账本口径）。
  /// 惰性计算并随派生视图一起失效；只有开启「显示逐笔结余」时才会被读取。
  Map<String, int> get balanceAfterEntry => _balanceAfterEntryCache ??=
      accountBalanceAfterEntry(accounts: accounts, entries: entries);

  void setAutoSuggestEnabled(bool value) {
    if (_autoSuggestEnabled == value) {
      return;
    }
    _autoSuggestEnabled = value;
    _store.write(_autoSuggestKey, value.toString());
    notifyListeners();
  }

  /// 主设置页一次性提交显示与记账偏好；所有 KV 写入完成后才更新 Controller。
  Future<bool> saveAppPreferencesDraft({
    required ThemePreference themePreference,
    required ThemeColorPreference themeColorPreference,
    required LocalePreference localePreference,
    required NavigationStylePreference navigationStylePreference,
    required bool hapticsEnabled,
    required CurrencyFractionStyle currencyFractionStyle,
    required MoneyUnitStyle moneyUnitStyle,
    required bool hideUnitInSingleCurrency,
    required FabActionMode fabActionMode,
    required String? defaultAccountId,
    required bool autoSuggestEnabled,
    required bool showRunningBalance,
    required NumberPadLayout numberPadLayout,
  }) async {
    final nextDefaultAccounts = Map<String, String>.of(_defaultAccountIds);
    if (defaultAccountId == null || defaultAccountId.isEmpty) {
      nextDefaultAccounts.remove(_activeBookId);
    } else {
      nextDefaultAccounts[_activeBookId] = defaultAccountId;
    }
    try {
      await _store.writeAndFlush(_themeKey, themePreference.name);
      await _store.writeAndFlush(_themeColorKey, themeColorPreference.encode());
      await _store.writeAndFlush(_localeKey, localePreference.name);
      await _store.writeAndFlush(
        _navigationStyleKey,
        navigationStylePreference.name,
      );
      await _store.writeAndFlush(_hapticsKey, hapticsEnabled.toString());
      await _store.writeAndFlush(
        _currencyFractionStyleKey,
        currencyFractionStyle.name,
      );
      await _store.writeAndFlush(_moneyUnitStyleKey, moneyUnitStyle.name);
      await _store.writeAndFlush(
        _hideSingleCurrencyUnitKey,
        hideUnitInSingleCurrency.toString(),
      );
      await _store.writeAndFlush(_fabActionKey, fabActionMode.name);
      await _store.writeAndFlush(
        _defaultAccountKey,
        jsonEncode(nextDefaultAccounts),
      );
      await _store.writeAndFlush(
        _autoSuggestKey,
        autoSuggestEnabled.toString(),
      );
      await _store.writeAndFlush(
        _runningBalanceKey,
        showRunningBalance.toString(),
      );
      await _store.writeAndFlush(_numberPadLayoutKey, numberPadLayout.name);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }

    _themePreference = themePreference;
    _themeColorPreference = themeColorPreference;
    _localePreference = localePreference;
    _navigationStylePreference = navigationStylePreference;
    _hapticsEnabled = hapticsEnabled;
    _syncHaptics();
    _currencyFractionStyle = currencyFractionStyle;
    amount_format.currencyFractionStyle = currencyFractionStyle;
    _moneyUnitStyle = moneyUnitStyle;
    _hideUnitInSingleCurrency = hideUnitInSingleCurrency;
    _fabActionMode = fabActionMode;
    _defaultAccountIds
      ..clear()
      ..addAll(nextDefaultAccounts);
    _autoSuggestEnabled = autoSuggestEnabled;
    _showRunningBalance = showRunningBalance;
    _numberPadLayout = numberPadLayout;
    themePreferenceListenable.value = themePreference;
    themeColorPreferenceListenable.value = themeColorPreference;
    localePreferenceListenable.value = localePreference;
    navigationStylePreferenceListenable.value = navigationStylePreference;
    notifyListeners();
    return true;
  }

  /// AI 对话记账的连接配置（请求地址/API Key/模型）。设备本地偏好，不进 JSON
  /// 备份、初始化保留（API Key 明文存本机）。
  AiSettings get aiSettings => _aiSettings;

  void setAiSettings(AiSettings settings) {
    if (_aiSettings == settings) {
      return;
    }
    _aiSettings = settings;
    if (_aiCapabilityProfile?.matches(settings) == false ||
        !settings.isConfigured) {
      setAiCapabilityProfile(null);
    }
    if (settings.isConfigured ||
        settings.baseUrl.isNotEmpty ||
        settings.apiKey.isNotEmpty ||
        settings.model.isNotEmpty) {
      _store.write(_aiSettingsKey, settings.encode());
    } else {
      _store.delete(_aiSettingsKey);
    }
    notifyListeners();
  }

  /// Persists the AI connection editor draft before publishing it in memory.
  Future<bool> saveAiSettingsDraft(
    AiSettings settings, {
    AiCapabilityProfile? detectedProfile,
  }) async {
    try {
      if (settings.isConfigured ||
          settings.baseUrl.isNotEmpty ||
          settings.apiKey.isNotEmpty ||
          settings.model.isNotEmpty) {
        await _store.writeAndFlush(_aiSettingsKey, settings.encode());
      } else {
        await _store.deleteAndFlush(_aiSettingsKey);
      }
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }

    _aiSettings = settings;
    final nextProfile = detectedProfile?.matches(settings) == true
        ? detectedProfile
        : _aiCapabilityProfile?.matches(settings) == true
        ? _aiCapabilityProfile
        : null;
    setAiCapabilityProfile(nextProfile);
    notifyListeners();
    return true;
  }

  AiCapabilityProfile? get aiCapabilityProfile => _aiCapabilityProfile;

  /// 保存不含密钥的 AI 能力缓存；仅更新窄粒度 notifier。
  void setAiCapabilityProfile(AiCapabilityProfile? profile) {
    if (_aiCapabilityProfile == profile) return;
    _aiCapabilityProfile = profile;
    if (profile == null) {
      _store.delete(_aiCapabilitiesKey);
    } else {
      _store.write(_aiCapabilitiesKey, profile.encode());
    }
    aiCapabilityListenable.value = profile;
  }

  /// 用户是否已同意隐私政策与用户协议（首启动前为 false）。
  bool get onboardingCompleted => _onboardingCompleted;

  /// 标记新用户引导已完成（只走一次，初始化数据不清除）。
  void completeOnboarding() {
    if (_onboardingCompleted) {
      return;
    }
    _onboardingCompleted = true;
    _store.write(_onboardingKey, 'true');
    notifyListeners();
  }

  bool get privacyConsentAccepted => _privacyConsentAccepted;

  /// 记录用户已同意隐私政策与用户协议。一经同意即持久化，重启后不再询问。
  Future<bool> acceptPrivacyConsent() async {
    if (_privacyConsentAccepted) {
      return true;
    }
    try {
      await _store.writeAndFlush(_privacyConsentKey, 'true');
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _privacyConsentAccepted = true;
    notifyListeners();
    return true;
  }

  /// 当前应用锁配置（含锁类型、加盐哈希、生物识别开关）。
  AppLockConfig get appLockConfig => _appLockConfig;

  /// 是否已启用应用锁（PIN 或图案）。
  bool get appLockEnabled => _appLockConfig.enabled;

  /// 当前锁类型。
  AppLockKind get appLockKind => _appLockConfig.kind;

  /// 是否开启了生物识别快捷解锁（仅在已启用应用锁时有意义）。
  bool get biometricUnlockEnabled =>
      _appLockConfig.enabled && _appLockConfig.biometricEnabled;

  /// 设置或修改应用锁密钥（PIN 数字串或图案点序列）。生成新盐并落库，不存明文。
  Future<bool> setAppLock({
    required AppLockKind kind,
    required String secret,
  }) async {
    assert(kind != AppLockKind.none, 'setAppLock 不能用于关闭应用锁');
    final next = AppLockConfig.fromSecret(
      kind: kind,
      secret: secret,
      biometricEnabled: _appLockConfig.biometricEnabled,
    );
    try {
      await _store.writeAndFlush(_appLockKey, jsonEncode(next.toJson()));
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _appLockConfig = next;
    notifyListeners();
    onAppLockChanged?.call(_appLockConfig.enabled);
    return true;
  }

  /// 校验输入的密钥是否匹配当前应用锁。
  bool verifyAppLock(String input) => _appLockConfig.verify(input);

  /// 关闭应用锁（同时关闭生物识别）。
  Future<bool> disableAppLock() async {
    if (!_appLockConfig.enabled) {
      return true;
    }
    try {
      await _store.deleteAndFlush(_appLockKey);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _appLockConfig = const AppLockConfig.none();
    notifyListeners();
    onAppLockChanged?.call(false);
    return true;
  }

  /// 开关生物识别快捷解锁。仅在已启用应用锁时生效。
  Future<bool> setBiometricUnlockEnabled(bool enabled) async {
    if (!_appLockConfig.enabled || _appLockConfig.biometricEnabled == enabled) {
      return _appLockConfig.enabled;
    }
    final next = _appLockConfig.copyWith(biometricEnabled: enabled);
    try {
      await _store.writeAndFlush(_appLockKey, jsonEncode(next.toJson()));
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _appLockConfig = next;
    notifyListeners();
    return true;
  }

  void toggleAssetAccountViewMode() {
    _assetAccountViewMode = _assetAccountViewMode == AssetAccountViewMode.group
        ? AssetAccountViewMode.type
        : AssetAccountViewMode.group;
    _store.write(_assetViewModeKey, _assetAccountViewMode.name);
    notifyListeners();
  }

  /// Saves the asset page's appearance and ordering as one explicit editor
  /// submission. Orders are scoped to the active book and both view modes;
  /// unrelated books retain their existing preferences.
  Future<bool> saveAssetDisplayDraft({
    required AssetAccountViewMode viewMode,
    required String coverUrl,
    required Map<AssetAccountViewMode, List<String>> sectionOrders,
    required Map<AssetAccountViewMode, Map<String, List<String>>> accountOrders,
    required Set<String> collapsedSections,
  }) async {
    final activeAccountIds = accounts.map((account) => account.id).toSet();
    for (final mode in AssetAccountViewMode.values) {
      final sectionIds = sectionOrders[mode];
      final bySection = accountOrders[mode];
      if (sectionIds == null ||
          bySection == null ||
          sectionIds.toSet().length != sectionIds.length) {
        return false;
      }
      for (final order in bySection.values) {
        if (order.toSet().length != order.length ||
            order.any((id) => !activeAccountIds.contains(id))) {
          return false;
        }
      }
    }

    final nextCollapsedSections = <String>{..._collapsedAssetSections}
      ..removeWhere((key) => key.startsWith('$_activeBookId:'));
    for (final key in collapsedSections) {
      final separator = key.indexOf(':');
      if (separator <= 0 || separator == key.length - 1) {
        return false;
      }
      final mode = key.substring(0, separator);
      if (!AssetAccountViewMode.values.any((item) => item.name == mode)) {
        return false;
      }
      nextCollapsedSections.add('$_activeBookId:$key');
    }

    final nextSectionOrders = Map<String, List<String>>.fromEntries(
      _assetSectionOrders.entries.map(
        (entry) => MapEntry(entry.key, List<String>.of(entry.value)),
      ),
    );
    final nextAccountOrders = Map<String, List<String>>.fromEntries(
      _assetAccountOrders.entries.map(
        (entry) => MapEntry(entry.key, List<String>.of(entry.value)),
      ),
    );
    for (final mode in AssetAccountViewMode.values) {
      nextSectionOrders[_assetSectionOrderKeyForMode(_activeBookId, mode)] =
          List<String>.of(sectionOrders[mode]!);
      final prefix = '$_activeBookId:${mode.name}:';
      nextAccountOrders.removeWhere((key, _) => key.startsWith(prefix));
      for (final entry in accountOrders[mode]!.entries) {
        nextAccountOrders[_assetSectionKey(_activeBookId, mode, entry.key)] =
            List<String>.of(entry.value);
      }
    }

    final normalizedCover = coverUrl.trim();
    final previous = <String, String?>{
      _assetCoverKey: _store.read(_assetCoverKey),
      _assetViewModeKey: _store.read(_assetViewModeKey),
      _assetAccountOrderKey: _store.read(_assetAccountOrderKey),
      _assetSectionOrderKey: _store.read(_assetSectionOrderKey),
      _assetSectionCollapsedKey: _store.read(_assetSectionCollapsedKey),
    };
    try {
      if (normalizedCover.isEmpty) {
        await _store.deleteAndFlush(_assetCoverKey);
      } else {
        await _store.writeAndFlush(_assetCoverKey, normalizedCover);
      }
      await _store.writeAndFlush(_assetViewModeKey, viewMode.name);
      await _store.writeAndFlush(
        _assetAccountOrderKey,
        jsonEncode(nextAccountOrders),
      );
      await _store.writeAndFlush(
        _assetSectionOrderKey,
        jsonEncode(nextSectionOrders),
      );
      await _store.writeAndFlush(
        _assetSectionCollapsedKey,
        jsonEncode(nextCollapsedSections.toList()),
      );
    } catch (error, stackTrace) {
      for (final entry in previous.entries) {
        try {
          if (entry.value == null) {
            await _store.deleteAndFlush(entry.key);
          } else {
            await _store.writeAndFlush(entry.key, entry.value!);
          }
        } catch (_) {
          // The original error is reported below; rollback is best-effort.
        }
      }
      _handlePersistError(error, stackTrace);
      return false;
    }

    _assetAccountViewMode = viewMode;
    _assetCoverUrl = normalizedCover;
    _assetAccountOrders
      ..clear()
      ..addAll(nextAccountOrders);
    _assetSectionOrders
      ..clear()
      ..addAll(nextSectionOrders);
    _collapsedAssetSections
      ..clear()
      ..addAll(nextCollapsedSections);
    notifyListeners();
    return true;
  }

  bool isAssetSectionCollapsed({
    required AssetAccountViewMode mode,
    required String sectionId,
  }) {
    return _collapsedAssetSections.contains(
      _assetSectionKey(_activeBookId, mode, sectionId),
    );
  }

  void toggleAssetSectionCollapsed({
    required AssetAccountViewMode mode,
    required String sectionId,
  }) {
    final key = _assetSectionKey(_activeBookId, mode, sectionId);
    if (!_collapsedAssetSections.add(key)) {
      _collapsedAssetSections.remove(key);
    }
    _persistAssetSectionCollapsed();
    notifyListeners();
  }

  List<Account> sortedAccountsForAssetSection({
    required AssetAccountViewMode mode,
    required String sectionId,
    required Iterable<Account> accounts,
  }) {
    final sorted = accounts.toList();
    final order =
        _assetAccountOrders[_assetSectionKey(_activeBookId, mode, sectionId)];
    if (order == null || order.isEmpty) {
      sorted.sort(_defaultAccountCompare);
      return sorted;
    }
    final orderIndex = <String, int>{
      for (final item in order.indexed) item.$2: item.$1,
    };
    sorted.sort((a, b) {
      final aIndex = orderIndex[a.id];
      final bIndex = orderIndex[b.id];
      if (aIndex != null && bIndex != null) {
        return aIndex.compareTo(bIndex);
      }
      if (aIndex != null) {
        return -1;
      }
      if (bIndex != null) {
        return 1;
      }
      return _defaultAccountCompare(a, b);
    });
    return sorted;
  }

  void reorderAssetAccounts({
    required AssetAccountViewMode mode,
    required String sectionId,
    required List<Account> accounts,
    required int oldIndex,
    required int newIndex,
  }) {
    if (oldIndex < 0 ||
        oldIndex >= accounts.length ||
        newIndex < 0 ||
        newIndex >= accounts.length) {
      return;
    }
    final next = accounts.toList();
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex, moved);
    _assetAccountOrders[_assetSectionKey(_activeBookId, mode, sectionId)] = next
        .map((account) => account.id)
        .toList();
    _persistAssetAccountOrders();
    notifyListeners();
  }

  List<T> sortedAssetSections<T>({
    required AssetAccountViewMode mode,
    required List<T> sections,
    required String Function(T section) idOf,
  }) {
    final sorted = sections.toList();
    final order =
        _assetSectionOrders[_assetSectionOrderKeyForMode(_activeBookId, mode)];
    if (order == null || order.isEmpty) {
      return sorted;
    }
    final orderIndex = <String, int>{
      for (final item in order.indexed) item.$2: item.$1,
    };
    sorted.sort((a, b) {
      final aIndex = orderIndex[idOf(a)];
      final bIndex = orderIndex[idOf(b)];
      if (aIndex != null && bIndex != null) {
        return aIndex.compareTo(bIndex);
      }
      if (aIndex != null) {
        return -1;
      }
      if (bIndex != null) {
        return 1;
      }
      return 0;
    });
    return sorted;
  }

  void reorderAssetSections<T>({
    required AssetAccountViewMode mode,
    required List<T> sections,
    required String Function(T section) idOf,
    required int oldIndex,
    required int newIndex,
  }) {
    if (oldIndex < 0 ||
        oldIndex >= sections.length ||
        newIndex < 0 ||
        newIndex > sections.length) {
      return;
    }
    final next = sections.toList();
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex.clamp(0, next.length).toInt(), moved);
    _assetSectionOrders[_assetSectionOrderKeyForMode(_activeBookId, mode)] =
        next.map(idOf).toList();
    _persistAssetSectionOrders();
    notifyListeners();
  }

  /// 页面的面板配置(含关闭项),顺序即渲染顺序。
  List<PagePanelSetting> panelSettings(PanelPageKind page) {
    return List<PagePanelSetting>.unmodifiable(_pagePanels[page]!);
  }

  /// 页面当前开启的面板 id,按渲染顺序返回。
  List<String> enabledPanelIds(PanelPageKind page) {
    return _pagePanels[page]!
        .where((item) => item.enabled)
        .map((item) => item.id)
        .toList(growable: false);
  }

  /// 开关面板;为避免页面变空,最后一个开启的面板不允许关闭,返回 false。
  bool setPanelEnabled(PanelPageKind page, String panelId, bool enabled) {
    final panels = _pagePanels[page]!;
    final index = panels.indexWhere((item) => item.id == panelId);
    if (index == -1 || panels[index].enabled == enabled) {
      return true;
    }
    if (!enabled && panels.where((item) => item.enabled).length <= 1) {
      return false;
    }
    panels[index] = panels[index].copyWith(enabled: enabled);
    _persistPagePanels(page);
    notifyListeners();
    return true;
  }

  /// 恢复页面面板为默认顺序并全部开启。
  void resetPanels(PanelPageKind page) {
    _pagePanels[page] = _defaultPanelSettings(page.specs);
    _persistPagePanels(page);
    notifyListeners();
  }

  void reorderPanels(PanelPageKind page, int oldIndex, int newIndex) {
    final panels = _pagePanels[page]!;
    if (oldIndex < 0 ||
        oldIndex >= panels.length ||
        newIndex < 0 ||
        newIndex > panels.length) {
      return;
    }
    final moved = panels.removeAt(oldIndex);
    panels.insert(newIndex.clamp(0, panels.length).toInt(), moved);
    _persistPagePanels(page);
    notifyListeners();
  }

  Future<bool> savePanelSettingsDraft(
    PanelPageKind page,
    List<PagePanelSetting> panels,
  ) async {
    final normalized = _normalizePanelSettings(panels, page.specs);
    try {
      await _store.writeAndFlush(
        _panelsKeyFor(page),
        jsonEncode(normalized.map((item) => item.toJson()).toList()),
      );
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _pagePanels[page] = normalized;
    notifyListeners();
    return true;
  }

  // 交易列表始终维护 occurredAt 倒序;同一时刻用 id 决出稳定顺序。
  VoidCallback? onEntryAdded;

  void addEntry(LedgerEntry entry) {
    _entries.insert(0, entry);
    _entries.sort(_compareEntriesLatestFirst);
    _persistEntries();
    notifyListeners();
    onEntryAdded?.call();
  }

  /// 统一的交易聚合保存校验失败出口：记录隐私友好的错误码后返回结果。
  ///
  /// 只记录错误码和底层 ledger code，不记录金额、备注、分类/账户/标签名称或 id。
  EntrySaveValidationFailure _entrySaveValidationFailure(
    EntryValidationCode code, {
    LedgerDataValidationCode? ledgerCode,
  }) {
    _logger?.warning(
      'Entry save validation failed: ${code.name}'
      '${ledgerCode == null ? '' : ' (ledger: ${ledgerCode.name})'}',
      source: 'entry_save',
    );
    return EntrySaveValidationFailure(code);
  }

  /// Atomically persists an entry together with its refunds and attachments.
  ///
  /// [entry.refundedBaseAmount] is ignored and derived again from the settled
  /// refunds, preventing an editor's stale entry snapshot from overwriting the
  /// controller-managed cache.
  Future<EntrySaveResult> saveEntryAggregateDraftResult({
    required LedgerEntry entry,
    required bool isNew,
    List<LedgerEntry> refunds = const <LedgerEntry>[],
    List<Attachment> attachments = const <Attachment>[],
    String? rememberRateCurrencyCode,
    double? rememberRateToBase,
    DateTime? rememberRateEffectiveDate,
  }) async {
    final currentIndex = _entries.indexWhere((item) => item.id == entry.id);
    if ((isNew && currentIndex != -1) || (!isNew && currentIndex == -1)) {
      return _entrySaveValidationFailure(EntryValidationCode.staleDraft);
    }
    if (!isNew && _entries[currentIndex].bookId != entry.bookId) {
      return _entrySaveValidationFailure(EntryValidationCode.staleDraft);
    }
    final book = ledgerBooks
        .where((item) => item.id == entry.bookId)
        .firstOrNull;
    if (book == null || !_validEntryCurrencyAmounts(entry, book)) {
      return _entrySaveValidationFailure(EntryValidationCode.invalidAmounts);
    }
    // 分类按账本隔离：交易/退款只能引用自己账本的分类。跨账本引用会被展示层回退成
    // 「已删除分类」，还会污染另一个账本的分类笔数，所以在写入前拦下。
    bool categoryInBook(String categoryId, String bookId) =>
        categoryId.isEmpty ||
        _categories.any(
          (category) => category.id == categoryId && category.bookId == bookId,
        );
    if (!categoryInBook(entry.categoryId, entry.bookId)) {
      return _entrySaveValidationFailure(
        EntryValidationCode.categoryOutOfScope,
      );
    }
    // 标签与分类同一口径：交易/退款只能引用自己账本里**已存在**的标签。跨账本 id 会被
    // 展示层从标签表里解析出别的账本的标签名，悬空 id 则是一条无效引用，两者都在写入前
    // 拦下（载入/导入期的存量由 `_healTagData` 清理）。
    bool tagInBook(String tagId, String bookId) =>
        _tags.any((tag) => tag.id == tagId && tag.bookId == bookId);
    if (entry.tagIds.any((tagId) => !tagInBook(tagId, entry.bookId))) {
      return _entrySaveValidationFailure(EntryValidationCode.tagOutOfScope);
    }
    if (refunds.any(
      (refund) =>
          refund.type != EntryType.refund ||
          refund.refundOf != entry.id ||
          refund.bookId != entry.bookId ||
          refund.currencyCode != entry.currencyCode ||
          refund.amount <= 0 ||
          !categoryInBook(refund.categoryId, refund.bookId) ||
          refund.tagIds.any((tagId) => !tagInBook(tagId, refund.bookId)) ||
          !_validEntryCurrencyAmounts(refund, book),
    )) {
      return _entrySaveValidationFailure(EntryValidationCode.invalidRefund);
    }
    if (attachments.any((attachment) => attachment.entryId != entry.id)) {
      return _entrySaveValidationFailure(
        EntryValidationCode.invalidAttachments,
      );
    }
    final refundTotal = refunds.fold<int>(
      0,
      (total, refund) => total + refund.amount,
    );
    if (entry.type != EntryType.expense && refunds.isNotEmpty ||
        refundTotal > entry.amount) {
      return _entrySaveValidationFailure(
        EntryValidationCode.refundExceedsExpense,
      );
    }

    final existingEntryIds = _entries.map((item) => item.id).toSet();
    final hasNewEntry =
        isNew || refunds.any((refund) => !existingEntryIds.contains(refund.id));
    final nextEntries = <LedgerEntry>[];
    for (final current in _entries) {
      if (current.id == entry.id) {
        nextEntries.add(entry.copyWith(refundedBaseAmount: 0));
      } else if (current.type == EntryType.refund &&
          current.refundOf == entry.id) {
        continue;
      } else {
        nextEntries.add(current);
      }
    }
    if (isNew) {
      nextEntries.add(entry.copyWith(refundedBaseAmount: 0));
    }
    nextEntries.addAll(refunds);

    final settledByExpense = <String, int>{};
    for (final current in nextEntries) {
      if (current.isSettledRefund && current.refundOf != null) {
        settledByExpense[current.refundOf!] =
            (settledByExpense[current.refundOf!] ?? 0) + current.baseAmount;
      }
    }
    for (var i = 0; i < nextEntries.length; i++) {
      final current = nextEntries[i];
      if (current.type != EntryType.expense) {
        continue;
      }
      final refundedBaseAmount = clampMinorUnits(
        settledByExpense[current.id] ?? 0,
        0,
        current.baseAmount,
      );
      nextEntries[i] = current.copyWith(refundedBaseAmount: refundedBaseAmount);
    }
    final aggregateEntries = nextEntries
        .where(
          (current) => current.id == entry.id || current.refundOf == entry.id,
        )
        .toList(growable: false);
    final aggregateIssue = validateLedgerEntries(
      books: <LedgerBook>[book],
      accounts: _accounts.where((account) => account.bookId == book.id),
      entries: aggregateEntries,
      allowMissingAccounts: !isNew,
    );
    if (aggregateIssue != null) {
      final code =
          aggregateIssue.code == LedgerDataValidationCode.invalidRefund ||
              aggregateIssue.code ==
                  LedgerDataValidationCode.refundExceedsExpense ||
              aggregateIssue.code == LedgerDataValidationCode.staleRefundCache
          ? EntryValidationCode.invalidRefund
          : EntryValidationCode.invalidAmounts;
      return _entrySaveValidationFailure(code, ledgerCode: aggregateIssue.code);
    }
    nextEntries.sort(_compareEntriesLatestFirst);

    final nextAttachmentIds = <String>{
      for (final attachment in attachments) attachment.id,
    };
    final removedAttachmentIds = <String>[
      for (final attachment in _attachments)
        if (attachment.entryId == entry.id &&
            !nextAttachmentIds.contains(attachment.id))
          attachment.id,
    ];
    final nextAttachments = <Attachment>[
      for (final attachment in _attachments)
        if (attachment.entryId != entry.id) attachment,
      ...attachments,
    ];
    List<ExchangeRate>? nextRates;
    if (rememberRateCurrencyCode != null ||
        rememberRateToBase != null ||
        rememberRateEffectiveDate != null) {
      if (rememberRateCurrencyCode == null ||
          rememberRateToBase == null ||
          rememberRateEffectiveDate == null) {
        return _entrySaveValidationFailure(
          EntryValidationCode.invalidRememberedRate,
        );
      }
      final code = rememberRateCurrencyCode.trim().toUpperCase();
      final baseCode = book.baseCurrencyCode.toUpperCase();
      if (book.currencySetupStatus != CurrencySetupStatus.confirmed ||
          !CurrencyCatalog.isSupported(code) ||
          code == baseCode ||
          !isValidExchangeRate(rememberRateToBase)) {
        return _entrySaveValidationFailure(
          EntryValidationCode.invalidRememberedRate,
        );
      }
      final effectiveDate = dateOnly(rememberRateEffectiveDate);
      final existingIndex = _exchangeRates.indexWhere(
        (rate) =>
            rate.bookId == entry.bookId &&
            rate.baseCurrencyCode == baseCode &&
            rate.currencyCode == code &&
            currencyDateKey(rate.effectiveDate) ==
                currencyDateKey(effectiveDate),
      );
      final now = DateTime.now();
      final existing = existingIndex == -1
          ? null
          : _exchangeRates[existingIndex];
      final candidate = ExchangeRate(
        id: existing?.id ?? _generateId('rate'),
        bookId: entry.bookId,
        baseCurrencyCode: baseCode,
        currencyCode: code,
        effectiveDate: effectiveDate,
        rateToBase: rememberRateToBase,
        source: ExchangeRateSource.manual,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
      );
      nextRates = List<ExchangeRate>.of(_exchangeRates);
      if (existingIndex == -1) {
        nextRates.add(candidate);
      } else {
        nextRates[existingIndex] = candidate;
      }
    }
    try {
      await _repository.saveEntryAggregate(
        entries: nextEntries,
        attachments: nextAttachments,
        exchangeRates: nextRates,
      );
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return const EntrySavePersistenceFailure();
    }

    _entries
      ..clear()
      ..addAll(nextEntries);
    _attachments
      ..clear()
      ..addAll(nextAttachments);
    if (nextRates != null) {
      _exchangeRates
        ..clear()
        ..addAll(nextRates);
    }
    // 行列已提交成功，这时才删除被移除附件的文件；失败时文件保留、由孤儿回收兜底。
    if (removedAttachmentIds.isNotEmpty) {
      await _attachmentStore.deleteMany(removedAttachmentIds);
    }
    _markWidgetProjectionChanged();
    notifyListeners();
    if (hasNewEntry) {
      onEntryAdded?.call();
    }
    return const EntrySaveSuccess();
  }

  /// 兼容既有调用点的 bool 入口；新页面优先使用 [saveEntryAggregateDraftResult]
  /// 获取稳定的校验失败原因。
  Future<bool> saveEntryAggregateDraft({
    required LedgerEntry entry,
    required bool isNew,
    List<LedgerEntry> refunds = const <LedgerEntry>[],
    List<Attachment> attachments = const <Attachment>[],
    String? rememberRateCurrencyCode,
    double? rememberRateToBase,
    DateTime? rememberRateEffectiveDate,
  }) async {
    final result = await saveEntryAggregateDraftResult(
      entry: entry,
      isNew: isNew,
      refunds: refunds,
      attachments: attachments,
      rememberRateCurrencyCode: rememberRateCurrencyCode,
      rememberRateToBase: rememberRateToBase,
      rememberRateEffectiveDate: rememberRateEffectiveDate,
    );
    return result.isSuccess;
  }

  bool _validEntryCurrencyAmounts(LedgerEntry entry, LedgerBook book) {
    bool positive(int? value) => value != null && value > 0;
    bool nonNegative(int value) => value >= 0;
    Account? accountFor(String? id) {
      if (id == null || id.isEmpty) return null;
      return _accounts
          .where(
            (account) => account.id == id && account.bookId == entry.bookId,
          )
          .firstOrNull;
    }

    final code = entry.currencyCode.toUpperCase();
    if (!CurrencyCatalog.isSupported(code) ||
        !positive(entry.amount) ||
        !nonNegative(entry.fee)) {
      return false;
    }
    final account = accountFor(entry.accountId);
    final toAccount = accountFor(entry.toAccountId);
    if (entry.accountId.isEmpty) {
      if (entry.accountAmount != null) return false;
    } else if (!positive(entry.accountAmount)) {
      return false;
    }
    if (entry.toAccountId == null || entry.toAccountId!.isEmpty) {
      if (entry.toAccountAmount != null) return false;
    } else if (!positive(entry.toAccountAmount)) {
      return false;
    }
    if (entry.type == EntryType.transfer) {
      if (entry.baseAmount != 0 ||
          entry.accountId.isEmpty &&
              (entry.toAccountId == null || entry.toAccountId!.isEmpty) ||
          account != null && code != account.currencyCode ||
          entry.accountId.isEmpty &&
              toAccount != null &&
              code != toAccount.currencyCode) {
        return false;
      }
    } else if (!positive(entry.baseAmount) || entry.toAccountId != null) {
      return false;
    }
    if (entry.type != EntryType.transfer && entry.fee != 0) {
      return false;
    }
    return true;
  }

  /// 解析 CSV 文本并把交易导入当前账本；匹配不到的账户/分类按名称新建。
  /// 返回导入计划（含成功笔数与逐行错误）供 UI 反馈。解析失败抛 [FormatException]。
  Future<ImportPlan> importTransactionsFromCsv(String content) async {
    final rows = parseCsv(content);
    final plan = buildImportPlan(
      rows: rows,
      bookId: _activeBookId,
      existingAccounts: accounts,
      existingCategories: categories,
      now: DateTime.now(),
      baseCurrencyCode: activeBook.baseCurrencyCode,
      exchangeRates: exchangeRates,
      existingTags: tags,
      seedEnglish: _seedEnglish,
    );
    if (plan.entries.isNotEmpty) {
      final applied = await applyImportEntries(
        entries: plan.entries,
        candidateAccounts: plan.newAccounts,
        candidateCategories: plan.newCategories,
        candidateTags: plan.newTags,
      );
      if (!applied) {
        throw const FormatException('CSV 数据无法导入');
      }
    }
    return plan;
  }

  /// 仅解析所选平台账单为导入计划，**不落库**——供导入预览页展示、让用户
  /// 排除/编辑后再确认。解析失败抛 [FormatException]。
  ImportPlan parsePlatformImport(
    ImportPlatform platform,
    Uint8List bytes, {
    Map<String, double> rateOverrides = const <String, double>{},
  }) {
    return buildPlatformImportPlan(
      platform: platform,
      bytes: bytes,
      bookId: _activeBookId,
      existingAccounts: accounts,
      existingCategories: categories,
      now: DateTime.now(),
      baseCurrencyCode: activeBook.baseCurrencyCode,
      exchangeRates: exchangeRates,
      rateOverrides: rateOverrides,
      seedEnglish: _seedEnglish,
    );
  }

  /// [parsePlatformImport] 的后台 isolate 版本：供导入页使用。
  ///
  /// 解析本身是纯函数，入参只有字节与模型列表；放在 UI isolate 上会在
  /// GBK/UTF-16 解码、xlsx 解压和逐行正则时冻结页面。测试与小数据仍可直接用
  /// 同步版本，避免在 widget fake-async 里等待真实 isolate。
  Future<ImportPlan> parsePlatformImportAsync(
    ImportPlatform platform,
    Uint8List bytes, {
    Map<String, double> rateOverrides = const <String, double>{},
  }) {
    final bookId = _activeBookId;
    final existingAccounts = accounts;
    final existingCategories = categories;
    final now = DateTime.now();
    final baseCurrencyCode = activeBook.baseCurrencyCode;
    final rates = exchangeRates;
    final seedEnglish = _seedEnglish;
    return Isolate.run(
      () => buildPlatformImportPlan(
        platform: platform,
        bytes: bytes,
        bookId: bookId,
        existingAccounts: existingAccounts,
        existingCategories: existingCategories,
        now: now,
        baseCurrencyCode: baseCurrencyCode,
        exchangeRates: rates,
        rateOverrides: rateOverrides,
        seedEnglish: seedEnglish,
      ),
    );
  }

  /// 只把平台账单**解码成强类型记录**（可能放后台 isolate）。
  ///
  /// 这是导入流程里唯一昂贵的一步（xlsx 解压、GBK/UTF-16 解码、逐行正则）；
  /// 后续建账户/分类/计划是纯内存操作，用户补完缺失汇率后只重建计划、不重新
  /// 解码文件（旧实现会在补汇率后把整份文件再解析一次）。
  Future<ParsedImport> parsePlatformImportRecordsAsync(
    ImportPlatform platform,
    Uint8List bytes,
  ) {
    return Isolate.run(() => parsePlatformBytes(platform, bytes));
  }

  /// 用已解码记录构建导入计划（内存操作，可重复调用）。
  ///
  /// 只读 Controller 快照；不落库。补完 [rateOverrides] 后在页面侧重建计划时，
  /// 交易候选 id 会重新生成——预览页拿到的是最终计划，不会混用两次构建的 id。
  ImportPlan buildPlatformImportPlanFromParsed(
    ParsedImport parsed, {
    Map<String, double> rateOverrides = const <String, double>{},
  }) {
    return buildImportPlanFromRecords(
      parsed: applyImportRateOverrides(parsed, rateOverrides),
      bookId: _activeBookId,
      existingAccounts: accounts,
      existingCategories: categories,
      now: DateTime.now(),
      baseCurrencyCode: activeBook.baseCurrencyCode,
      exchangeRates: exchangeRates,
      seedEnglish: _seedEnglish,
    );
  }

  /// 落库用户在导入预览页确认（可能已筛选/编辑）的交易子集。
  /// [candidateAccounts]/[candidateCategories] 为解析计划里待新建的账户/分类，
  /// 这里只创建被保留交易**实际引用到**、且当前尚不存在的那些，避免建出用不上的
  /// 空账户/空分类。空交易列表直接返回、不写库。
  Future<bool> applyImportEntries({
    required List<LedgerEntry> entries,
    required List<Account> candidateAccounts,
    required List<Category> candidateCategories,
    List<Tag> candidateTags = const <Tag>[],
    Set<String> alwaysCreateAccountIds = const <String>{},
    List<ExchangeRate> candidateExchangeRates = const <ExchangeRate>[],
  }) async {
    if (entries.isEmpty && alwaysCreateAccountIds.isEmpty) {
      return false;
    }
    final importIssue = validateLedgerEntries(
      books: ledgerBooks,
      accounts: <Account>[..._accounts, ...candidateAccounts],
      entries: entries,
    );
    if (importIssue != null) {
      _logger?.warning(
        'Import validation failed: ${importIssue.code.name}',
        source: 'import',
      );
      return false;
    }
    final referencedAccountIds = <String>{};
    final referencedCategoryIds = <String>{};
    final referencedTagIds = <String>{};
    for (final entry in entries) {
      if (entry.accountId.isNotEmpty) {
        referencedAccountIds.add(entry.accountId);
      }
      final toAccountId = entry.toAccountId;
      if (toAccountId != null && toAccountId.isNotEmpty) {
        referencedAccountIds.add(toAccountId);
      }
      if (entry.categoryId.isNotEmpty) {
        referencedCategoryIds.add(entry.categoryId);
      }
      referencedTagIds.addAll(entry.tagIds);
    }
    final existingAccountIds = _accounts.map((account) => account.id).toSet();
    final newAccounts = candidateAccounts
        .where(
          (account) =>
              (referencedAccountIds.contains(account.id) ||
                  alwaysCreateAccountIds.contains(account.id)) &&
              !existingAccountIds.contains(account.id),
        )
        .toList();
    final existingCategoryIds = _categories
        .map((category) => category.id)
        .toSet();
    final newCategories = candidateCategories
        .where(
          (category) =>
              referencedCategoryIds.contains(category.id) &&
              !existingCategoryIds.contains(category.id),
        )
        .toList();
    // 分类映射后，子分类的 parentId 可能指向一个「被映射到现有分类、自身不再新建」的
    // 父候选。这里把这类悬空 parentId 一并保留创建，避免子分类挂到不存在的父上（由
    // _healCategoryData 兜底重挂顶级，但优先按候选补建父级更贴近用户来源层级）。
    final createdCategoryIds = newCategories.map((c) => c.id).toSet();
    for (var i = 0; i < newCategories.length; i++) {
      final parentId = newCategories[i].parentId;
      if (parentId != null &&
          !createdCategoryIds.contains(parentId) &&
          !existingCategoryIds.contains(parentId)) {
        final parent = candidateCategories
            .where((c) => c.id == parentId)
            .firstOrNull;
        if (parent != null) {
          newCategories.add(parent);
          createdCategoryIds.add(parent.id);
        }
      }
    }
    final existingTagIds = _tags.map((tag) => tag.id).toSet();
    final newTags = candidateTags
        .where(
          (tag) =>
              referencedTagIds.contains(tag.id) &&
              !existingTagIds.contains(tag.id),
        )
        .toList();
    final existingRateKeys = _exchangeRates
        .map(
          (rate) =>
              '${rate.bookId}:${rate.currencyCode}:${currencyDateKey(rate.effectiveDate)}',
        )
        .toSet();
    final newRates = <ExchangeRate>[];
    for (final rate in candidateExchangeRates) {
      final key =
          '${rate.bookId}:${rate.currencyCode}:${currencyDateKey(rate.effectiveDate)}';
      if (rate.bookId == _activeBookId &&
          rate.baseCurrencyCode == activeBook.baseCurrencyCode &&
          rate.currencyCode != rate.baseCurrencyCode &&
          CurrencyCatalog.isSupported(rate.currencyCode) &&
          isValidExchangeRate(rate.rateToBase) &&
          existingRateKeys.add(key)) {
        newRates.add(rate);
      }
    }

    // 名称去首尾空格：候选账户经预览页改名后可能带空格，与 addAccount 同规则。
    final normalizedAccounts = newAccounts
        .map(
          (account) => _normalizeAccountCurrencyAmounts(
            account.copyWith(name: account.name.trim()),
          ),
        )
        .toList(growable: false);
    final nextAccounts = <Account>[..._accounts, ...normalizedAccounts];
    var nextCategories = List<Category>.of(_categories);
    if (newCategories.isNotEmpty) {
      // 目标账本还没有分类时先播种默认集，再追加导入新建的分类。
      nextCategories = withSeededBookCategories(
        nextCategories,
        bookIds: <String>[for (final book in _ledgerBooks) book.id],
        english: _seedEnglish,
        nextId: () => _generateId('category'),
      );
      nextCategories.addAll(newCategories);
    }
    final nextTags = <Tag>[..._tags, ...newTags];
    final nextRates = <ExchangeRate>[..._exchangeRates, ...newRates];
    final nextEntries = <LedgerEntry>[..._entries, ...entries]
      ..sort(_compareEntriesLatestFirst);
    final oldAccounts = List<Account>.of(_accounts);
    final oldCategories = List<Category>.of(_categories);
    final oldTags = List<Tag>.of(_tags);
    final oldRates = List<ExchangeRate>.of(_exchangeRates);
    final oldEntries = List<LedgerEntry>.of(_entries);
    var saved = false;
    try {
      _accounts
        ..clear()
        ..addAll(nextAccounts);
      _categories
        ..clear()
        ..addAll(nextCategories);
      _tags
        ..clear()
        ..addAll(nextTags);
      _exchangeRates
        ..clear()
        ..addAll(nextRates);
      _entries
        ..clear()
        ..addAll(nextEntries);
      // 导入数据里的旧式单标量退款（如一木账单的「退款」列）迁成关联退款条目、
      // 并重算净额缓存，使余额/统计当场即正确（不必等下次载入自愈）。
      _syncRefundData();
      saved = await _runTrackedWrite(
        () => _repository.replaceAllLedgerData(_ledgerDataSnapshot()),
      );
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
    }
    if (!saved) {
      _accounts
        ..clear()
        ..addAll(oldAccounts);
      _categories
        ..clear()
        ..addAll(oldCategories);
      _tags
        ..clear()
        ..addAll(oldTags);
      _exchangeRates
        ..clear()
        ..addAll(oldRates);
      _entries
        ..clear()
        ..addAll(oldEntries);
      await _collectAttachmentOrphans();
      return false;
    }
    _markWidgetProjectionChanged();
    notifyListeners();
    // 导入也新增了交易：触发自动备份与小组件刷新，与手动记账一致。
    onEntryAdded?.call();
    return true;
  }

  void updateEntry(LedgerEntry entry) {
    final index = _entries.indexWhere((item) => item.id == entry.id);
    if (index == -1) {
      return;
    }
    _entries[index] = entry;
    _entries.sort(_compareEntriesLatestFirst);
    _persistEntries();
    notifyListeners();
  }

  /// 标记 / 取消标记支出为「待报销」。仅支出有效。
  void setEntryReimbursable(String entryId, bool reimbursable) {
    final index = _entries.indexWhere((item) => item.id == entryId);
    if (index == -1 || _entries[index].type != EntryType.expense) {
      return;
    }
    _entries[index] = _entries[index].copyWith(reimbursable: reimbursable);
    _persistEntries();
    notifyListeners();
  }

  /// 标记 / 取消标记支出为「不计入预算」。仅支出有效。
  ///
  /// 只改预算口径，不动账户余额与收支统计；预算派生数值随后续
  /// `notifyListeners()` 重建。
  void setEntryExcludedFromBudget(String entryId, bool excluded) {
    final index = _entries.indexWhere((item) => item.id == entryId);
    if (index == -1 || _entries[index].type != EntryType.expense) {
      return;
    }
    _entries[index] = _entries[index].copyWith(excludedFromBudget: excluded);
    _persistEntries();
    notifyListeners();
  }

  LedgerEntry? _entryOrNull(String id) {
    for (final entry in _entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  /// 某笔支出下的退款条目（到账优先、发起其次的时间倒序）。含待到账。
  List<LedgerEntry> refundsForEntry(String expenseId) {
    final list = _entries
        .where((e) => e.type == EntryType.refund && e.refundOf == expenseId)
        .toList();
    list.sort((a, b) {
      final ad = a.settledAt ?? a.occurredAt;
      final bd = b.settledAt ?? b.occurredAt;
      return bd.compareTo(ad);
    });
    return List<LedgerEntry>.unmodifiable(list);
  }

  /// 当前账本所有「待到账」退款（发起日倒序），用于「待退款」清单页。
  List<LedgerEntry> get pendingRefunds {
    final list = _entries
        .where((e) => e.bookId == _activeBookId && e.isPendingRefund)
        .toList();
    list.sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    return List<LedgerEntry>.unmodifiable(list);
  }

  /// 某笔支出已挂的退款总额（含待到账），用于「剩余可退」与超额拦截。
  int refundedTotalFor(String expenseId) {
    var sum = 0;
    for (final e in _entries) {
      if (e.type == EntryType.refund && e.refundOf == expenseId) {
        sum += e.amount;
      }
    }
    return sum;
  }

  /// 某笔支出「剩余可退」额 = 原金额 − 已挂退款（含待到账），钳到 `[0, amount]`，
  /// 并按原币 minor unit 归一化。决策 D：禁止超额，退款上限为原金额。
  int remainingRefundable(String expenseId) {
    final expense = _entryOrNull(expenseId);
    if (expense == null || expense.type != EntryType.expense) return 0;
    return remainingRefundableAmount(expense, _entries);
  }

  /// 给某笔支出添加一笔退款。金额自动截到「剩余可退」（决策 D：禁止超额）。
  /// [settledAt] 为 null 表示「待到账」（不进余额 / 净额，只进待退款清单）。
  /// 返回实际记入的退款条目；金额 ≤ 0 或支出不存在时返回 null。
  LedgerEntry? addRefund({
    required String expenseId,
    required int amount,
    required String accountId,
    required DateTime initiatedAt,
    DateTime? settledAt,
    String note = '',
    int? accountAmount,
    int? baseAmount,
    ConversionSource? conversionSource,
  }) {
    final expense = _entryOrNull(expenseId);
    if (expense == null || expense.type != EntryType.expense) return null;
    final capped = clampMinorUnits(
      amount,
      0,
      remainingRefundableAmount(expense, _entries),
    );
    if (capped <= 0) return null;
    final book = _ledgerBooks
        .where((book) => book.id == expense.bookId)
        .firstOrNull;
    if (book == null) return null;
    final normalizedAmount = capped;
    final resolvedBaseAmount =
        baseAmount ??
        (expense.amount <= 0
            ? 0
            : proratedMinorUnits(
                expense.baseAmount,
                normalizedAmount,
                expense.amount,
              ));
    final account = accountId.isEmpty
        ? null
        : _accounts
              .where(
                (account) =>
                    account.id == accountId && account.bookId == expense.bookId,
              )
              .firstOrNull;
    int? resolvedAccountAmount;
    if (account != null) {
      if (accountAmount != null) {
        resolvedAccountAmount = accountAmount;
      } else if (account.id == expense.accountId &&
          expense.accountAmount != null) {
        resolvedAccountAmount = expense.amount <= 0
            ? null
            : proratedMinorUnits(
                expense.accountAmount!,
                normalizedAmount,
                expense.amount,
              );
      } else if (account.currencyCode == book.baseCurrencyCode) {
        resolvedAccountAmount = resolvedBaseAmount;
      } else {
        final converted = convertCurrencyAmount(
          amount: normalizedAmount,
          sourceCurrencyCode: expense.currencyCode,
          targetCurrencyCode: account.currencyCode,
          baseCurrencyCode: book.baseCurrencyCode,
          bookId: expense.bookId,
          date: initiatedAt,
          rates: _exchangeRates,
        );
        if (converted is! ConvertedCurrencyAmount) return null;
        resolvedAccountAmount = converted.amount;
      }
    } else if (accountId.isNotEmpty) {
      // Keep compatibility with an already-deleted account reference while
      // still requiring an explicit actual amount for new cross-currency data.
      resolvedAccountAmount = accountAmount ?? normalizedAmount;
    }
    final refund = LedgerEntry(
      id: _generateId('entry'),
      bookId: expense.bookId,
      type: EntryType.refund,
      amount: normalizedAmount,
      currencyCode: expense.currencyCode,
      accountAmount: resolvedAccountAmount,
      baseAmount: resolvedBaseAmount,
      conversionSource:
          conversionSource ??
          (expense.currencyCode == book.baseCurrencyCode &&
                  (account == null ||
                      account.currencyCode == book.baseCurrencyCode)
              ? ConversionSource.identity
              : ConversionSource.rateTable),
      categoryId: expense.categoryId,
      accountId: accountId,
      note: note,
      occurredAt: initiatedAt,
      refundOf: expenseId,
      settledAt: settledAt,
    );
    _entries.add(refund);
    _entries.sort(_compareEntriesLatestFirst);
    _syncRefundCache(); // 重算原支出净额缓存
    _persistEntries();
    notifyListeners();
    onEntryAdded?.call();
    return refund;
  }

  /// 更新一笔退款（金额/到账账户/发起日期/备注/到账状态）。
  /// 金额自动截到「剩余可退（不含本笔旧值）」，防止超额。
  void updateRefund(LedgerEntry refund) {
    final index = _entries.indexWhere(
      (e) => e.id == refund.id && e.type == EntryType.refund,
    );
    if (index == -1) return;
    final expenseId = refund.refundOf ?? _entries[index].refundOf;
    final expense = expenseId == null ? null : _entryOrNull(expenseId);
    final cap = expense == null || expense.type != EntryType.expense
        ? refund.amount
        : remainingRefundableAmount(
            expense,
            _entries,
            excludeRefundId: refund.id,
          );
    _entries[index] = refund.copyWith(
      amount: clampMinorUnits(refund.amount, 0, cap),
    );
    _entries.sort(_compareEntriesLatestFirst);
    _syncRefundCache();
    _persistEntries();
    notifyListeners();
  }

  /// 标记退款「已到账」（传到账日期）或改回「待到账」（传 null）。
  void setRefundSettled(String refundId, DateTime? settledAt) {
    final index = _entries.indexWhere(
      (e) => e.id == refundId && e.type == EntryType.refund,
    );
    if (index == -1) return;
    _entries[index] = _entries[index].copyWith(
      settledAt: settledAt,
      clearSettledAt: settledAt == null,
    );
    _syncRefundCache();
    _persistEntries();
    notifyListeners();
  }

  /// 删除一笔退款条目（原支出净额缓存随之恢复）。
  Future<bool> deleteRefund(String refundId) async {
    final index = _entries.indexWhere(
      (e) => e.id == refundId && e.type == EntryType.refund,
    );
    if (index == -1) return false;
    final nextEntries = _entriesWithSyncedRefundCache(
      _entries.where((entry) => entry.id != refundId),
    )..sort(_compareEntriesLatestFirst);
    final nextAttachments = _attachments
        .where((attachment) => attachment.entryId != refundId)
        .toList();
    final saved = await _runTrackedWrite(
      () => _repository.saveEntryAggregate(
        entries: nextEntries,
        attachments: nextAttachments,
      ),
    );
    if (!saved) {
      return false;
    }
    _entries
      ..clear()
      ..addAll(nextEntries);
    _attachments
      ..clear()
      ..addAll(nextAttachments);
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  void addLedgerBook(String name, {String? baseCurrencyCode}) {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      return;
    }
    final code = (baseCurrencyCode ?? activeBook.baseCurrencyCode)
        .toUpperCase();
    if (!CurrencyCatalog.isSupported(code)) return;
    final now = DateTime.now();
    final book = LedgerBook(
      id: _generateId('book'),
      name: trimmedName,
      createdAt: now,
      isDefault: false,
      baseCurrencyCode: code,
      currencySetupStatus: CurrencySetupStatus.confirmed,
    );
    _ledgerBooks.add(book);
    // 新账本自带一份内置默认分类（分类属于账本；标签由用户按需新建）。
    _categories.addAll(_seedCategoriesFor(book.id));
    _activeBookId = book.id;
    _persistLedgerBooks();
    _persistCategories();
    _store.write(_activeBookKey, _activeBookId);
    notifyListeners();
  }

  void renameLedgerBook(String bookId, String name) {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      return;
    }
    final index = _ledgerBooks.indexWhere((book) => book.id == bookId);
    if (index == -1) {
      return;
    }
    _ledgerBooks[index] = _ledgerBooks[index].copyWith(name: trimmedName);
    _persistLedgerBooks();
    notifyListeners();
  }

  /// 空账本可直接改变本位币；已有财务数据时必须新建账本，不能换算历史数字。
  Future<bool> changeEmptyLedgerBookBaseCurrency(
    String bookId,
    String currencyCode,
  ) async {
    final code = currencyCode.trim().toUpperCase();
    final bookIndex = _ledgerBooks.indexWhere((book) => book.id == bookId);
    if (bookIndex == -1 ||
        !CurrencyCatalog.isSupported(code) ||
        ledgerBookHasFinancialData(bookId)) {
      return false;
    }
    final current = _ledgerBooks[bookIndex];
    final nextBooks = List<LedgerBook>.of(_ledgerBooks)
      ..[bookIndex] = current.copyWith(
        baseCurrencyCode: code,
        currencySetupStatus: CurrencySetupStatus.confirmed,
      );
    final nextAccounts = <Account>[
      for (final account in _accounts)
        account.bookId == bookId
            ? account.copyWith(currencyCode: code)
            : account,
    ];
    final nextRates = <ExchangeRate>[
      for (final rate in _exchangeRates)
        if (rate.bookId != bookId) rate,
    ];
    try {
      await _repository.replaceAllLedgerData(
        _ledgerDataSnapshot(
          books: nextBooks,
          accounts: nextAccounts,
          exchangeRates: nextRates,
        ),
      );
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _ledgerBooks
      ..clear()
      ..addAll(nextBooks);
    _accounts
      ..clear()
      ..addAll(nextAccounts);
    _exchangeRates
      ..clear()
      ..addAll(nextRates);
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  /// 首版旧账本的一次性“重解释”：所有数字保持不变，只把它们的币种标签从
  /// 迁移占位 CNY 改为用户确认的币种。全部核心表在同一 SQLite 事务内替换。
  Future<bool> reinterpretLegacyLedgerBookCurrency(
    String bookId,
    String currencyCode,
  ) async {
    final code = currencyCode.trim().toUpperCase();
    final bookIndex = _ledgerBooks.indexWhere((book) => book.id == bookId);
    if (bookIndex == -1 ||
        _ledgerBooks[bookIndex].currencySetupStatus !=
            CurrencySetupStatus.legacyUnconfirmed ||
        !CurrencyCatalog.isSupported(code)) {
      return false;
    }
    final nextBooks = List<LedgerBook>.of(_ledgerBooks)
      ..[bookIndex] = _ledgerBooks[bookIndex].copyWith(
        baseCurrencyCode: code,
        currencySetupStatus: CurrencySetupStatus.confirmed,
      );
    final nextAccounts = <Account>[
      for (final account in _accounts)
        account.bookId == bookId
            ? account.copyWith(currencyCode: code)
            : account,
    ];
    final nextEntries = <LedgerEntry>[
      for (final entry in _entries)
        if (entry.bookId != bookId)
          entry
        else
          entry.copyWith(
            currencyCode: code,
            accountAmount: entry.accountId.isEmpty ? null : entry.amount,
            clearAccountAmount: entry.accountId.isEmpty,
            toAccountAmount: entry.toAccountId?.isNotEmpty == true
                ? entry.amount
                : null,
            clearToAccountAmount: entry.toAccountId?.isNotEmpty != true,
            baseAmount: entry.type == EntryType.transfer ? 0 : entry.amount,
            conversionSource: ConversionSource.legacy,
          ),
    ];
    final nextRecurringRules = <RecurringRule>[
      for (final rule in _recurringRules)
        if (rule.bookId != bookId)
          rule
        else
          rule.copyWith(
            currencyCode: code,
            accountAmount: rule.accountId.isEmpty ? null : rule.amount,
            clearAccountAmount: rule.accountId.isEmpty,
            toAccountAmount: rule.toAccountId?.isNotEmpty == true
                ? rule.amount
                : null,
            clearToAccountAmount: rule.toAccountId?.isNotEmpty != true,
            baseAmount: rule.type == EntryType.transfer ? 0 : rule.amount,
            ratePolicy: RecurringRatePolicy.fixedAmounts,
          ),
    ];
    final nextRates = <ExchangeRate>[
      for (final rate in _exchangeRates)
        if (rate.bookId != bookId) rate,
    ];
    try {
      await _repository.replaceAllLedgerData(
        _ledgerDataSnapshot(
          books: nextBooks,
          accounts: nextAccounts,
          entries: nextEntries,
          recurringRules: nextRecurringRules,
          exchangeRates: nextRates,
        ),
      );
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _ledgerBooks
      ..clear()
      ..addAll(nextBooks);
    _accounts
      ..clear()
      ..addAll(nextAccounts);
    _entries
      ..clear()
      ..addAll(nextEntries);
    _recurringRules
      ..clear()
      ..addAll(nextRecurringRules);
    _exchangeRates
      ..clear()
      ..addAll(nextRates);
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  void switchLedgerBook(String bookId) {
    if (!_ledgerBooks.any((book) => book.id == bookId)) {
      return;
    }
    _activeBookId = bookId;
    _store.write(_activeBookKey, _activeBookId);
    notifyListeners();
  }

  Future<bool> deleteLedgerBook(String bookId) async {
    final book = _ledgerBooks.where((item) => item.id == bookId).firstOrNull;
    if (book == null || book.isDefault) {
      return false;
    }
    final removedEntryIds = _entries
        .where((entry) => entry.bookId == bookId)
        .map((entry) => entry.id)
        .toSet();
    final nextBooks = _ledgerBooks
        .where((item) => item.id != bookId)
        .toList(growable: false);
    final nextAccounts = _accounts
        .where((item) => item.bookId != bookId)
        .toList(growable: false);
    final nextGroups = _accountGroups
        .where((item) => item.bookId != bookId)
        .toList(growable: false);
    final nextCategories = _categories
        .where((item) => item.bookId != bookId)
        .toList(growable: false);
    final nextTags = _tags
        .where((item) => item.bookId != bookId)
        .toList(growable: false);
    final nextEntries = _entries
        .where((item) => item.bookId != bookId)
        .toList(growable: false);
    final nextRules = _recurringRules
        .where((item) => item.bookId != bookId)
        .toList(growable: false);
    final nextRates = _exchangeRates
        .where((item) => item.bookId != bookId)
        .toList(growable: false);
    final nextAttachments = _attachments
        .where((item) => !removedEntryIds.contains(item.entryId))
        .toList(growable: false);
    final nextMonthlyBudgets = Map<String, int>.of(_monthlyBudgets)
      ..removeWhere((key, _) => key.startsWith('$bookId:'));
    final nextCategoryBudgets = Map<String, int>.of(_categoryBudgets)
      ..removeWhere((key, _) => key.startsWith('$bookId:'));
    final nextDailyBudgets = Map<String, int>.of(_dailyBudgets)..remove(bookId);
    final nextDefaultAccountIds = Map<String, String>.of(_defaultAccountIds)
      ..remove(bookId);
    final nextBudgetCycleStartDays = Map<String, int>.of(_budgetCycleStartDays)
      ..remove(bookId);
    final nextCollapsed = _collapsedAssetSections.where(
      (key) => !key.startsWith('$bookId:'),
    );
    final nextAccountOrders = <String, List<String>>{
      for (final entry in _assetAccountOrders.entries)
        if (!entry.key.startsWith('$bookId:'))
          entry.key: List<String>.of(entry.value),
    };
    final nextSectionOrders = <String, List<String>>{
      for (final entry in _assetSectionOrders.entries)
        if (!entry.key.startsWith('$bookId:'))
          entry.key: List<String>.of(entry.value),
    };
    final nextActiveBookId = _activeBookId == bookId
        ? defaultLedgerBookId
        : _activeBookId;
    final saved = await _runTrackedWrite(
      () => _repository.replaceAllLedgerData(
        LedgerDataSnapshot(
          books: nextBooks,
          accounts: nextAccounts,
          accountGroups: nextGroups,
          categories: nextCategories,
          tags: nextTags,
          attachments: nextAttachments,
          entries: nextEntries,
          recurringRules: nextRules,
          monthlyBudgets: nextMonthlyBudgets,
          categoryBudgets: nextCategoryBudgets,
          dailyBudgets: nextDailyBudgets,
          exchangeRates: nextRates,
        ),
      ),
    );
    if (!saved) {
      return false;
    }

    _ledgerBooks
      ..clear()
      ..addAll(nextBooks);
    _accounts
      ..clear()
      ..addAll(nextAccounts);
    _accountGroups
      ..clear()
      ..addAll(nextGroups);
    _categories
      ..clear()
      ..addAll(nextCategories);
    _tags
      ..clear()
      ..addAll(nextTags);
    _entries
      ..clear()
      ..addAll(nextEntries);
    _recurringRules
      ..clear()
      ..addAll(nextRules);
    _exchangeRates
      ..clear()
      ..addAll(nextRates);
    _attachments
      ..clear()
      ..addAll(nextAttachments);
    _monthlyBudgets
      ..clear()
      ..addAll(nextMonthlyBudgets);
    _categoryBudgets
      ..clear()
      ..addAll(nextCategoryBudgets);
    _dailyBudgets
      ..clear()
      ..addAll(nextDailyBudgets);
    _defaultAccountIds
      ..clear()
      ..addAll(nextDefaultAccountIds);
    _budgetCycleStartDays
      ..clear()
      ..addAll(nextBudgetCycleStartDays);
    _collapsedAssetSections
      ..clear()
      ..addAll(nextCollapsed);
    _assetAccountOrders
      ..clear()
      ..addAll(nextAccountOrders);
    _assetSectionOrders
      ..clear()
      ..addAll(nextSectionOrders);
    _activeBookId = nextActiveBookId;
    _persistDefaultAccounts();
    _persistBudgetCycleStartDays();
    if (_activeBookId != _store.read(_activeBookKey)) {
      _store.write(_activeBookKey, _activeBookId);
    }
    _persistAssetSectionCollapsed();
    _persistAssetAccountOrders();
    _persistAssetSectionOrders();
    await _collectAttachmentOrphans();
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  int entryCountForBook(String bookId) {
    return _entries.where((entry) => entry.bookId == bookId).length;
  }

  Future<bool> deleteEntry(String entryId) {
    // 删支出时级联删除挂它的退款条目；删退款时由 _syncRefundData 恢复原支出净额缓存。
    return _deleteEntryIds(<String>{entryId});
  }

  /// 批量删除交易（连同关联退款条目与附件级联清理）。
  Future<bool> deleteEntries(Set<String> entryIds) {
    if (entryIds.isEmpty) {
      return Future<bool>.value(false);
    }
    return _deleteEntryIds(entryIds);
  }

  Set<String> _withDependentRefundIds(Set<String> entryIds) {
    final refundIds = _entries
        .where(
          (e) =>
              e.type == EntryType.refund &&
              e.refundOf != null &&
              entryIds.contains(e.refundOf),
        )
        .map((e) => e.id)
        .toSet();
    return <String>{...entryIds, ...refundIds};
  }

  Future<bool> _deleteEntryIds(Set<String> entryIds) async {
    final removeIds = _withDependentRefundIds(entryIds);
    if (!_entries.any((entry) => removeIds.contains(entry.id))) {
      return false;
    }
    final nextEntries = _entriesWithSyncedRefundCache(
      _entries.where((entry) => !removeIds.contains(entry.id)),
    )..sort(_compareEntriesLatestFirst);
    final nextAttachments = _attachments
        .where((attachment) => !removeIds.contains(attachment.entryId))
        .toList();
    final removedAttachmentIds = _attachments
        .where((attachment) => removeIds.contains(attachment.entryId))
        .map((attachment) => attachment.id)
        .toList(growable: false);
    final saved = await _runTrackedWrite(
      () => _repository.saveEntryAggregate(
        entries: nextEntries,
        attachments: nextAttachments,
      ),
    );
    if (!saved) {
      return false;
    }
    _entries
      ..clear()
      ..addAll(nextEntries);
    _attachments
      ..clear()
      ..addAll(nextAttachments);
    if (removedAttachmentIds.isNotEmpty) {
      try {
        await _attachmentStore.deleteMany(removedAttachmentIds);
      } catch (error, stackTrace) {
        // 元数据已删；文件删除失败由下次冷启动的孤儿回收兜底。
        _logger?.error(
          '删除交易附件文件失败',
          source: 'attachments',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  /// 批量改分类：只改与目标分类同类型的交易（类型不符的跳过）。返回改动数量。
  int setEntriesCategory(Set<String> entryIds, String categoryId) {
    final category = _categories.where((c) => c.id == categoryId).firstOrNull;
    if (category == null || entryIds.isEmpty) {
      return 0;
    }
    var changed = 0;
    for (var i = 0; i < _entries.length; i++) {
      final entry = _entries[i];
      // 目标分类必须与该交易的账本一致（分类按账本隔离后的写入守卫）。
      if (entryIds.contains(entry.id) &&
          entry.bookId == category.bookId &&
          entry.type == category.type) {
        _entries[i] = entry.copyWith(categoryId: categoryId);
        changed += 1;
      }
    }
    if (changed > 0) {
      _persistEntries();
      notifyListeners();
    }
    return changed;
  }

  List<LedgerEntry>? _safeBatchAccountEntries(Set<String> entryIds) {
    if (entryIds.isEmpty) {
      return null;
    }
    final selected = _entries
        .where(
          (entry) =>
              entry.bookId == _activeBookId && entryIds.contains(entry.id),
        )
        .toList();
    if (selected.length != entryIds.length) {
      return null;
    }
    for (final entry in selected) {
      final source = _accounts
          .where(
            (account) =>
                account.id == entry.accountId && account.bookId == entry.bookId,
          )
          .firstOrNull;
      if (source == null || entry.accountAmount == null) {
        // “无账户”或悬空账户没有可直接搬到新账户的实际账户金额。
        return null;
      }
    }
    return selected;
  }

  /// 批量改账户只能在账户币种不变时复用冻结的 accountAmount/baseAmount。
  /// 跨币种、无账户或转入账户冲突都必须逐笔编辑，不能静默猜汇率/结算金额。
  List<Account> batchAccountChangeCandidates(Set<String> entryIds) {
    final selected = _safeBatchAccountEntries(entryIds);
    if (selected == null) {
      return const <Account>[];
    }
    final sourceCurrencies = <String>{
      for (final entry in selected)
        _accounts
            .firstWhere(
              (account) =>
                  account.id == entry.accountId &&
                  account.bookId == entry.bookId,
            )
            .currencyCode,
    };
    if (sourceCurrencies.length != 1) {
      return const <Account>[];
    }
    final currencyCode = sourceCurrencies.single;
    final forbiddenTransferTargets = <String>{
      for (final entry in selected)
        if (entry.type == EntryType.transfer && entry.toAccountId != null)
          entry.toAccountId!,
    };
    return List<Account>.unmodifiable(
      accounts.where(
        (account) =>
            !account.hidden &&
            account.currencyCode == currencyCode &&
            !forbiddenTransferTargets.contains(account.id),
      ),
    );
  }

  Future<BatchAccountChangeResult> setEntriesAccount(
    Set<String> entryIds,
    String accountId,
  ) async {
    final target = _accounts
        .where(
          (account) =>
              account.id == accountId &&
              account.bookId == _activeBookId &&
              !account.hidden,
        )
        .firstOrNull;
    if (target == null) {
      return const BatchAccountChangeResult(
        status: BatchAccountChangeStatus.invalidTarget,
      );
    }
    final selected = _safeBatchAccountEntries(entryIds);
    if (selected == null ||
        selected.any((entry) {
          final source = _accounts.firstWhere(
            (account) =>
                account.id == entry.accountId && account.bookId == entry.bookId,
          );
          return source.currencyCode != target.currencyCode ||
              entry.type == EntryType.transfer &&
                  entry.toAccountId == target.id;
        })) {
      return const BatchAccountChangeResult(
        status: BatchAccountChangeStatus.unsafeSelection,
      );
    }

    final changedIds = <String>{
      for (final entry in selected)
        if (entry.accountId != target.id) entry.id,
    };
    if (changedIds.isEmpty) {
      return const BatchAccountChangeResult(
        status: BatchAccountChangeStatus.success,
      );
    }
    final nextEntries = <LedgerEntry>[
      for (final entry in _entries)
        changedIds.contains(entry.id)
            ? entry.copyWith(accountId: target.id)
            : entry,
    ];
    final saved = await _runTrackedWrite(
      () => _repository.saveEntries(nextEntries),
    );
    if (!saved) {
      return const BatchAccountChangeResult(
        status: BatchAccountChangeStatus.persistenceFailure,
      );
    }
    _entries
      ..clear()
      ..addAll(nextEntries);
    _markWidgetProjectionChanged();
    notifyListeners();
    return BatchAccountChangeResult(
      status: BatchAccountChangeStatus.success,
      changed: changedIds.length,
    );
  }

  bool _isAccountCurrencyAllowed(Account account) {
    final book = _ledgerBooks
        .where((item) => item.id == account.bookId)
        .firstOrNull;
    return book != null &&
        CurrencyCatalog.isSupported(account.currencyCode) &&
        (book.currencySetupStatus == CurrencySetupStatus.confirmed ||
            account.currencyCode == book.baseCurrencyCode);
  }

  /// 金额以账户币种 minor unit 整数存储，构造时无需再做小数归一化；保留入口
  /// 以便名称等轻量规范化统一走同一路径。
  Account _normalizeAccountCurrencyAmounts(Account account) => account;

  void addAccount(Account account) {
    if (!_isAccountCurrencyAllowed(account)) return;
    // 名称统一去首尾空格（与 addAccountGroup、导入侧 plan_builder 同规则）。
    _accounts.add(
      _normalizeAccountCurrencyAmounts(
        account.copyWith(name: account.name.trim()),
      ),
    );
    _persistAccounts();
    notifyListeners();
  }

  /// 编辑页提交新账户：只有 SQLite 写入成功后才更新内存并通知 UI。
  Future<bool> addAccountDraft(Account account) async {
    if (!_isAccountCurrencyAllowed(account)) return false;
    final normalized = _normalizeAccountCurrencyAmounts(
      account.copyWith(name: account.name.trim()),
    );
    final next = <Account>[..._accounts, normalized];
    try {
      await _repository.saveAccounts(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _accounts.add(normalized);
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  void updateAccount(Account account) {
    final index = _accounts.indexWhere((item) => item.id == account.id);
    if (index == -1) {
      return;
    }
    final current = _accounts[index];
    if (!_isAccountCurrencyAllowed(account) ||
        (current.currencyCode != account.currencyCode &&
            accountCurrencyLocked(current))) {
      return;
    }
    _accounts[index] = _normalizeAccountCurrencyAmounts(
      account.copyWith(name: account.name.trim()),
    );
    _persistAccounts();
    notifyListeners();
  }

  /// 编辑页提交已有账户：只有 SQLite 写入成功后才替换内存快照。
  Future<bool> saveAccountDraft(Account account) async {
    final index = _accounts.indexWhere((item) => item.id == account.id);
    if (index == -1) {
      return false;
    }
    final current = _accounts[index];
    if (!_isAccountCurrencyAllowed(account) ||
        (current.currencyCode != account.currencyCode &&
            accountCurrencyLocked(current))) {
      return false;
    }
    final normalized = _normalizeAccountCurrencyAmounts(
      account.copyWith(name: account.name.trim()),
    );
    final next = List<Account>.of(_accounts)..[index] = normalized;
    try {
      await _repository.saveAccounts(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _accounts[index] = normalized;
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  /// 删除账户。成功返回被停用的周期规则数，落库失败/账户仍有流水时返回 null。
  Future<int?> deleteAccount(String accountId) {
    return _deleteAccount(accountId, deleteRelatedEntries: false);
  }

  /// 删除账户及其相关交易。成功返回被停用的周期规则数，失败返回 null。
  Future<int?> deleteAccountAndRelatedEntries(String accountId) {
    return _deleteAccount(accountId, deleteRelatedEntries: true);
  }

  Future<int?> _deleteAccount(
    String accountId, {
    required bool deleteRelatedEntries,
  }) async {
    if (!_accounts.any((account) => account.id == accountId)) {
      return null;
    }
    final directlyRelatedIds = _entries
        .where((entry) => entryTouchesAccount(entry, accountId))
        .map((entry) => entry.id)
        .toSet();
    if (!deleteRelatedEntries && directlyRelatedIds.isNotEmpty) {
      return null;
    }
    final removeIds = deleteRelatedEntries
        ? _withDependentRefundIds(directlyRelatedIds)
        : const <String>{};

    var affected = 0;
    final nextRules = <RecurringRule>[];
    for (final rule in _recurringRules) {
      final hitsFrom = rule.accountId == accountId;
      final hitsTo = rule.toAccountId == accountId;
      if (!hitsFrom && !hitsTo) {
        nextRules.add(rule);
        continue;
      }
      nextRules.add(
        rule.copyWith(
          active: false,
          accountId: hitsFrom ? '' : null,
          clearToAccountId: hitsTo,
        ),
      );
      affected++;
    }
    final nextAccounts = _accounts
        .where((account) => account.id != accountId)
        .toList();
    final nextEntries = _entriesWithSyncedRefundCache(
      _entries.where((entry) => !removeIds.contains(entry.id)),
    )..sort(_compareEntriesLatestFirst);
    final nextAttachments = _attachments
        .where((attachment) => !removeIds.contains(attachment.entryId))
        .toList();
    final removedAttachmentIds = _attachments
        .where((attachment) => removeIds.contains(attachment.entryId))
        .map((attachment) => attachment.id)
        .toList(growable: false);
    final nextOrders = <String, List<String>>{
      for (final entry in _assetAccountOrders.entries)
        entry.key: entry.value.where((id) => id != accountId).toList(),
    };
    final nextDefaults = Map<String, String>.of(_defaultAccountIds)
      ..removeWhere((_, id) => id == accountId);

    final saved = await _runTrackedWrite(
      () => _repository.replaceAllLedgerData(
        _ledgerDataSnapshot(
          accounts: nextAccounts,
          attachments: nextAttachments,
          entries: nextEntries,
          recurringRules: nextRules,
        ),
      ),
    );
    if (!saved) {
      return null;
    }

    _accounts
      ..clear()
      ..addAll(nextAccounts);
    _entries
      ..clear()
      ..addAll(nextEntries);
    _attachments
      ..clear()
      ..addAll(nextAttachments);
    _recurringRules
      ..clear()
      ..addAll(nextRules);
    _assetAccountOrders
      ..clear()
      ..addAll(nextOrders);
    _defaultAccountIds
      ..clear()
      ..addAll(nextDefaults);
    if (removedAttachmentIds.isNotEmpty) {
      try {
        await _attachmentStore.deleteMany(removedAttachmentIds);
      } catch (error, stackTrace) {
        _logger?.error(
          '删除账户附件文件失败',
          source: 'attachments',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
    await _persistAccountDeletionPreferences();
    _markWidgetProjectionChanged();
    notifyListeners();
    return affected;
  }

  Future<void> _persistAccountDeletionPreferences() async {
    try {
      await _store.writeAndFlush(
        _assetAccountOrderKey,
        jsonEncode(_assetAccountOrders),
      );
      if (_defaultAccountIds.isEmpty) {
        await _store.deleteAndFlush(_defaultAccountKey);
      } else {
        await _store.writeAndFlush(
          _defaultAccountKey,
          jsonEncode(_defaultAccountIds),
        );
      }
    } catch (error, stackTrace) {
      // SQLite 权威删除已成功；KV 只保存排序/默认账户，失败时记录并提示，下一次
      // 载入会按现存账户自愈，不回滚已经完成的核心数据删除。
      _handlePersistError(error, stackTrace);
    }
  }

  bool adjustAccountBalance(
    Account account,
    int targetBalance, {
    String note = '余额调整',
  }) {
    final currentBalance = accountBalance(account);
    final difference = targetBalance - currentBalance;
    if (difference == 0) {
      return false;
    }
    final now = DateTime.now();
    final book = _ledgerBooks
        .where((item) => item.id == account.bookId)
        .firstOrNull;
    if (book == null) return false;
    final rate = rateToBaseAt(
      bookId: account.bookId,
      baseCurrencyCode: book.baseCurrencyCode,
      currencyCode: account.currencyCode,
      date: now,
      rates: _exchangeRates,
    );
    if (rate == null) return false;
    final baseAmount = convertMinorUnitsByRate(
      amount: difference.abs(),
      sourceCurrencyCode: account.currencyCode,
      targetCurrencyCode: book.baseCurrencyCode,
      rate: rate,
    );
    _entries.insert(
      0,
      LedgerEntry(
        id: _generateId('entry'),
        bookId: account.bookId,
        type: difference > 0 ? EntryType.income : EntryType.expense,
        amount: difference.abs(),
        currencyCode: account.currencyCode,
        accountAmount: difference.abs(),
        baseAmount: baseAmount,
        conversionSource: account.currencyCode == book.baseCurrencyCode
            ? ConversionSource.identity
            : ConversionSource.rateTable,
        // 系统分类按账本各有一条：取该账户所属账本的那条（缺失则补建）。
        categoryId: _ensureBalanceAdjustCategoryId(
          account.bookId,
          difference > 0 ? EntryType.income : EntryType.expense,
        ),
        accountId: account.id,
        note: note,
        occurredAt: now,
      ),
    );
    _entries.sort(_compareEntriesLatestFirst);
    _persistEntries();
    notifyListeners();
    // 余额调整也生成了一笔交易：触发自动备份与小组件刷新。
    onEntryAdded?.call();
    return true;
  }

  /// 不生成交易,直接调整初始余额,使当前余额等于目标值。
  void rebaseAccountBalance(Account account, int targetBalance) {
    final currentBalance = accountBalance(account);
    final difference = targetBalance - currentBalance;
    if (difference == 0) {
      return;
    }
    final index = _accounts.indexWhere((item) => item.id == account.id);
    if (index == -1) {
      return;
    }
    _accounts[index] = _accounts[index].copyWith(
      initialBalance: _accounts[index].initialBalance + difference,
    );
    _persistAccounts();
    notifyListeners();
  }

  /// 在当前账本新增分类。传入 [parentId] 则创建为该分类的子分类（多级分类）；
  /// 子分类的类型强制继承父分类，[type] 仅在创建顶级分类时生效。
  void addCategory({
    required EntryType type,
    required String label,
    required String iconCode,
    String? parentId,
  }) {
    final trimmedLabel = label.trim();
    if (trimmedLabel.isEmpty) {
      return;
    }
    final bookId = _activeBookId;
    var resolvedType = type;
    if (parentId != null) {
      final parent = _categories
          .where(
            (category) => category.id == parentId && category.bookId == bookId,
          )
          .firstOrNull;
      if (parent == null) {
        return;
      }
      // 子分类类型必须与父分类一致。
      resolvedType = parent.type;
    }
    // 同一账本、同一父级下已存在同名同类型分类则不重复创建（避免增殖出重复同名分类，
    // 也避免触犯分类唯一约束；名称按归一化比较，容忍大小写/空白/全半角差异）。
    final normalized = normalizedCategoryLabel(trimmedLabel);
    final duplicate = _categories.any(
      (category) =>
          category.bookId == bookId &&
          category.type == resolvedType &&
          category.parentId == parentId &&
          normalizedCategoryLabel(category.label) == normalized,
    );
    if (duplicate) {
      return;
    }
    _categories.add(
      Category(
        id: _generateId('category'),
        bookId: bookId,
        label: trimmedLabel,
        type: resolvedType,
        iconCode: iconCode,
        parentId: parentId,
      ),
    );
    _persistCategories();
    notifyListeners();
  }

  /// 移动分类到新的父分类下（[newParentId] 为 null 表示移到顶级）。
  /// 拦截：非当前账本、系统分类、指向自身、成环（移到自己的后代下）、跨类型/跨账本。
  bool moveCategory(String categoryId, String? newParentId) {
    if (categoryId == newParentId) {
      return false;
    }
    final index = _categories.indexWhere((c) => c.id == categoryId);
    if (index == -1) {
      return false;
    }
    final category = _categories[index];
    if (category.bookId != _activeBookId || category.isBalanceAdjust) {
      return false;
    }
    if (category.parentId == newParentId) {
      return false;
    }
    if (newParentId != null) {
      final parent = _categories.where((c) => c.id == newParentId).firstOrNull;
      if (parent == null ||
          parent.bookId != category.bookId ||
          parent.type != category.type) {
        return false;
      }
      // 不能移动到自己的后代之下，否则会成环。
      if (isDescendantOf(_categories, newParentId, categoryId)) {
        return false;
      }
    }
    // 从原位置摘出并追加到末尾，成为新父级下的最后一个同级。
    _categories.removeAt(index);
    _categories.add(category.copyWith(parentId: newParentId));
    _persistCategories();
    notifyListeners();
    return true;
  }

  Future<RenameResult> renameCategory(String categoryId, String label) async {
    final trimmedLabel = label.trim();
    if (trimmedLabel.isEmpty) {
      return RenameResult.invalid;
    }
    final index = _categories.indexWhere(
      (category) =>
          category.id == categoryId && category.bookId == _activeBookId,
    );
    if (index == -1) {
      return RenameResult.invalid;
    }
    final current = _categories[index];
    final normalized = normalizedCategoryLabel(trimmedLabel);
    final duplicate = _categories.any(
      (category) =>
          category.id != categoryId &&
          category.bookId == current.bookId &&
          category.type == current.type &&
          category.parentId == current.parentId &&
          normalizedCategoryLabel(category.label) == normalized,
    );
    if (duplicate) {
      return RenameResult.duplicate;
    }
    final next = List<Category>.of(_categories)
      ..[index] = current.copyWith(label: trimmedLabel);
    try {
      await _repository.saveCategories(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return RenameResult.persistenceFailure;
    }
    _categories
      ..clear()
      ..addAll(next);
    notifyListeners();
    return RenameResult.success;
  }

  void updateCategoryIcon(String categoryId, String iconCode) {
    final index = _categories.indexWhere(
      (category) =>
          category.id == categoryId && category.bookId == _activeBookId,
    );
    if (index == -1) {
      return;
    }
    _categories[index] = _categories[index].copyWith(iconCode: iconCode);
    _persistCategories();
    notifyListeners();
  }

  /// 在同一父级（[parentId] 为 null 即顶级）的兄弟分类间重排。
  /// 仅在这些兄弟节点占据的全局位置上做置换，不影响其余分类与各自子树。
  void reorderCategories(
    EntryType type,
    String? parentId,
    int oldIndex,
    int newIndex,
  ) {
    final positions = <int>[];
    for (var i = 0; i < _categories.length; i++) {
      final category = _categories[i];
      if (category.bookId == _activeBookId &&
          category.type == type &&
          category.parentId == parentId) {
        positions.add(i);
      }
    }
    if (oldIndex < 0 ||
        oldIndex >= positions.length ||
        newIndex < 0 ||
        newIndex > positions.length) {
      return;
    }
    final siblings = <Category>[for (final p in positions) _categories[p]];
    final moved = siblings.removeAt(oldIndex);
    siblings.insert(newIndex.clamp(0, siblings.length), moved);
    for (var k = 0; k < positions.length; k++) {
      _categories[positions[k]] = siblings[k];
    }
    _persistCategories();
    notifyListeners();
  }

  /// Persists a complete category ordering draft after the user explicitly
  /// saves sorting mode. [orderedIds] 是**当前账本**分类 id 的全集：分类属于
  /// 账本，管理页只能编辑当前账本，别的账本的顺序不受影响。Category fields are
  /// read from the current controller snapshot so a stale editor cannot
  /// overwrite a rename or icon change.
  Future<bool> saveCategoryOrderDraft(List<String> orderedIds) async {
    final bookCategories = _categories
        .where((category) => category.bookId == _activeBookId)
        .toList(growable: false);
    final currentIds = <String>{
      for (final category in bookCategories) category.id,
    };
    if (orderedIds.length != bookCategories.length ||
        orderedIds.toSet().length != orderedIds.length ||
        !orderedIds.toSet().containsAll(currentIds)) {
      return false;
    }
    final byId = <String, Category>{
      for (final category in bookCategories) category.id: category,
    };
    // 其它账本的分类保持原顺序；全量列表写回（saveCategories 的契约是
    // 「落库后该表内容 == 传入列表」）。
    final next = <Category>[
      for (final category in _categories)
        if (category.bookId != _activeBookId) category,
      for (final id in orderedIds) byId[id]!,
    ];
    try {
      await _repository.saveCategories(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _categories
      ..clear()
      ..addAll(next);
    notifyListeners();
    return true;
  }

  Future<bool> deleteCategory(String categoryId) async {
    final category = _categories
        .where((item) => item.id == categoryId)
        .firstOrNull;
    if (category == null ||
        category.bookId != _activeBookId ||
        category.isBalanceAdjust) {
      return false;
    }
    if (categoryUsageCount(categoryId) > 0) {
      return false;
    }
    // 仍被周期规则引用时不能删除，否则规则到期会生成悬空分类的交易。
    if (categoryUsedByRecurringRule(categoryId)) {
      return false;
    }
    // 有子分类时不能直接删除，需先移动或删除子分类。
    if (hasChildren(_categories, categoryId)) {
      return false;
    }
    if (categoriesForType(category.type).length <= 1) {
      return false;
    }
    final nextCategories = _categories
        .where((item) => item.id != categoryId)
        .toList();
    // 清理该分类在各账本/月份下的分类预算，避免残留孤儿键。
    final nextCategoryBudgets = Map<String, int>.of(_categoryBudgets)
      ..removeWhere((key, _) => key.endsWith(':$categoryId'));
    final saved = await _runTrackedWrite(
      () => _repository.replaceAllLedgerData(
        _ledgerDataSnapshot(
          categories: nextCategories,
          categoryBudgets: nextCategoryBudgets,
        ),
      ),
    );
    if (!saved) {
      return false;
    }
    _categories
      ..clear()
      ..addAll(nextCategories);
    _categoryBudgets
      ..clear()
      ..addAll(nextCategoryBudgets);
    notifyListeners();
    return true;
  }

  int categoryUsageCount(String categoryId) {
    // 笔数只算当前账本：分类属于账本，别的账本用没用过与这里无关
    // （删除/合并的判定也据此，避免被另一个账本锁死）。
    return _entries
        .where(
          (entry) =>
              entry.bookId == _activeBookId && entry.categoryId == categoryId,
        )
        .length;
  }

  /// 该分类及其全部子分类合计引用的交易笔数。用于分类管理列表展示笔数，
  /// 使「大类」也能反映记在子类下的消费（避免只记子类时大类恒显示 0 笔的困惑）。
  int categoryUsageCountInTree(String categoryId) {
    final ids = <String>{categoryId, ...descendantIds(categories, categoryId)};
    return _entries
        .where(
          (entry) =>
              entry.bookId == _activeBookId && ids.contains(entry.categoryId),
        )
        .length;
  }

  /// 是否有周期规则正引用该分类（含尚未生成过任何交易的规则）。
  bool categoryUsedByRecurringRule(String categoryId) {
    return _recurringRules.any((rule) => rule.categoryId == categoryId);
  }

  /// 引用该分类的周期规则数（用于 UI 提示）。
  int categoryRecurringRuleCount(String categoryId) {
    return _recurringRules
        .where((rule) => rule.categoryId == categoryId)
        .length;
  }

  /// 把 [sourceId] 分类合并到 [targetId]：其全部交易与周期规则改指向 [targetId]，
  /// 随后删除 [sourceId]（连同其分类预算）。用于统一同义分类（如「交通出行」并入「交通」）。
  ///
  /// 返回被改动的交易笔数；无法合并时返回 -1（源受保护 / 源或目标不存在 / 类型不一致 /
  /// 源与目标相同 / 源仍有子分类 / 目标是源的后代）。源有子分类时应先移动或删除子分类。
  Future<int> mergeCategoryInto(String sourceId, String targetId) async {
    if (sourceId == targetId) {
      return -1;
    }
    final source = _categories.where((c) => c.id == sourceId).firstOrNull;
    final target = _categories.where((c) => c.id == targetId).firstOrNull;
    if (source == null || target == null) {
      return -1;
    }
    if (source.bookId != _activeBookId ||
        target.bookId != source.bookId ||
        source.isBalanceAdjust ||
        source.type != target.type) {
      return -1;
    }
    // 源有子分类无法整体合并（会孤立子树）；目标是源的后代同理不允许。
    if (hasChildren(_categories, sourceId) ||
        isDescendantOf(_categories, targetId, sourceId)) {
      return -1;
    }
    final changed = _entries
        .where((entry) => entry.categoryId == sourceId)
        .length;
    final nextEntries = <LedgerEntry>[
      for (final entry in _entries)
        entry.categoryId == sourceId
            ? entry.copyWith(categoryId: targetId)
            : entry,
    ];
    final nextRules = <RecurringRule>[
      for (final rule in _recurringRules)
        rule.categoryId == sourceId
            ? rule.copyWith(categoryId: targetId)
            : rule,
    ];
    final nextCategories = _categories
        .where((category) => category.id != sourceId)
        .toList();
    // 清理源分类的分类预算，避免残留孤儿键。
    final nextCategoryBudgets = Map<String, int>.of(_categoryBudgets)
      ..removeWhere((key, _) => key.endsWith(':$sourceId'));
    final saved = await _runTrackedWrite(
      () => _repository.replaceAllLedgerData(
        _ledgerDataSnapshot(
          categories: nextCategories,
          entries: nextEntries,
          recurringRules: nextRules,
          categoryBudgets: nextCategoryBudgets,
        ),
      ),
    );
    if (!saved) {
      return -1;
    }
    _entries
      ..clear()
      ..addAll(nextEntries);
    _recurringRules
      ..clear()
      ..addAll(nextRules);
    _categories
      ..clear()
      ..addAll(nextCategories);
    _categoryBudgets
      ..clear()
      ..addAll(nextCategoryBudgets);
    notifyListeners();
    return changed;
  }

  // ---- 标签 ----

  /// 在当前账本新增标签。名称去重（忽略首尾空白，区分大小写），已存在则返回其 id。
  String? addTag(String label) {
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final existing = _tags
        .where((tag) => tag.bookId == _activeBookId && tag.label == trimmed)
        .firstOrNull;
    if (existing != null) {
      return existing.id;
    }
    final tag = Tag(
      id: _generateId('tag'),
      bookId: _activeBookId,
      label: trimmed,
    );
    _tags.add(tag);
    _persistTags();
    notifyListeners();
    return tag.id;
  }

  Future<RenameResult> renameTag(String tagId, String label) async {
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      return RenameResult.invalid;
    }
    final index = _tags.indexWhere(
      (tag) => tag.id == tagId && tag.bookId == _activeBookId,
    );
    if (index == -1) {
      return RenameResult.invalid;
    }
    final duplicate = _tags.any(
      (tag) =>
          tag.id != tagId &&
          tag.bookId == _activeBookId &&
          tag.label == trimmed,
    );
    if (duplicate) {
      return RenameResult.duplicate;
    }
    final next = List<Tag>.of(_tags)
      ..[index] = _tags[index].copyWith(label: trimmed);
    try {
      await _repository.saveTags(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return RenameResult.persistenceFailure;
    }
    _tags
      ..clear()
      ..addAll(next);
    notifyListeners();
    return RenameResult.success;
  }

  /// 在当前账本的标签之间重排。标签属于账本，[oldIndex]/[newIndex] 是**当前账本
  /// 列表内**的位置；只在全量列表里对当前账本的行做置换，别的账本不受影响。
  void reorderTags(int oldIndex, int newIndex) {
    final positions = <int>[];
    for (var i = 0; i < _tags.length; i++) {
      if (_tags[i].bookId == _activeBookId) {
        positions.add(i);
      }
    }
    if (oldIndex < 0 ||
        oldIndex >= positions.length ||
        newIndex < 0 ||
        newIndex > positions.length) {
      return;
    }
    final siblings = <Tag>[for (final position in positions) _tags[position]];
    final moved = siblings.removeAt(oldIndex);
    siblings.insert(newIndex.clamp(0, siblings.length), moved);
    for (var i = 0; i < positions.length; i++) {
      _tags[positions[i]] = siblings[i];
    }
    _persistTags();
    notifyListeners();
  }

  /// Persists the tag order only after sorting mode is explicitly saved.
  /// [orderedIds] 是**当前账本**标签 id 的全集；其它账本的顺序保持不变。
  Future<bool> saveTagOrderDraft(List<String> orderedIds) async {
    final bookTags = _tags
        .where((tag) => tag.bookId == _activeBookId)
        .toList(growable: false);
    final currentIds = <String>{for (final tag in bookTags) tag.id};
    if (orderedIds.length != bookTags.length ||
        orderedIds.toSet().length != orderedIds.length ||
        !orderedIds.toSet().containsAll(currentIds)) {
      return false;
    }
    final byId = <String, Tag>{for (final tag in bookTags) tag.id: tag};
    final next = <Tag>[
      for (final tag in _tags)
        if (tag.bookId != _activeBookId) tag,
      for (final id in orderedIds) byId[id]!,
    ];
    try {
      await _repository.saveTags(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _tags
      ..clear()
      ..addAll(next);
    notifyListeners();
    return true;
  }

  /// 删除当前账本的标签，并从**该账本**交易的 tagIds 中移除引用。
  /// 别的账本的同名标签与引用完全不受影响。
  Future<bool> deleteTag(String tagId) async {
    final index = _tags.indexWhere(
      (tag) => tag.id == tagId && tag.bookId == _activeBookId,
    );
    if (index == -1) {
      return false;
    }
    final nextTags = List<Tag>.of(_tags)..removeAt(index);
    final nextEntries = <LedgerEntry>[
      for (final entry in _entries)
        if (entry.bookId == _activeBookId && entry.tagIds.contains(tagId))
          entry.copyWith(
            tagIds: entry.tagIds.where((id) => id != tagId).toList(),
          )
        else
          entry,
    ];
    final saved = await _runTrackedWrite(
      () => _repository.replaceAllLedgerData(
        _ledgerDataSnapshot(tags: nextTags, entries: nextEntries),
      ),
    );
    if (!saved) {
      return false;
    }
    _tags
      ..clear()
      ..addAll(nextTags);
    _entries
      ..clear()
      ..addAll(nextEntries);
    notifyListeners();
    return true;
  }

  Future<bool> addAccountGroup(String name) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      return false;
    }
    final next = <AccountGroup>[
      ..._accountGroups,
      AccountGroup(
        id: _generateId('group'),
        bookId: _activeBookId,
        name: trimmedName,
        sortOrder: accountGroups.length,
      ),
    ];
    final saved = await _runTrackedWrite(
      () => _repository.saveAccountGroups(next),
    );
    if (!saved) {
      return false;
    }
    _accountGroups
      ..clear()
      ..addAll(next);
    notifyListeners();
    return true;
  }

  Future<bool> renameAccountGroup(String groupId, String name) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      return false;
    }
    final index = _accountGroups.indexWhere((group) => group.id == groupId);
    if (index == -1) {
      return false;
    }
    final next = List<AccountGroup>.of(_accountGroups);
    next[index] = next[index].copyWith(name: trimmedName);
    final saved = await _runTrackedWrite(
      () => _repository.saveAccountGroups(next),
    );
    if (!saved) {
      return false;
    }
    _accountGroups
      ..clear()
      ..addAll(next);
    notifyListeners();
    return true;
  }

  Future<bool> deleteAccountGroup(String groupId) async {
    if (!_accountGroups.any((group) => group.id == groupId)) {
      return false;
    }
    final grouped = <String, List<AccountGroup>>{};
    for (final group in _accountGroups.where((group) => group.id != groupId)) {
      grouped.putIfAbsent(group.bookId, () => <AccountGroup>[]).add(group);
    }
    final nextGroups = <AccountGroup>[];
    for (final groups in grouped.values) {
      groups.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      nextGroups.addAll(
        groups.indexed.map((item) => item.$2.copyWith(sortOrder: item.$1)),
      );
    }
    final nextAccounts = <Account>[
      for (final account in _accounts)
        account.groupId == groupId
            ? account.copyWith(groupId: ungroupedAccountGroupId)
            : account,
    ];
    final saved = await _runTrackedWrite(
      () => _repository.replaceAllLedgerData(
        _ledgerDataSnapshot(accounts: nextAccounts, accountGroups: nextGroups),
      ),
    );
    if (!saved) {
      return false;
    }
    _accountGroups
      ..clear()
      ..addAll(nextGroups);
    _accounts
      ..clear()
      ..addAll(nextAccounts);
    notifyListeners();
    return true;
  }

  void reorderAccountGroup(int oldIndex, int newIndex) {
    final groups = accountGroups.toList();
    final otherGroups = _accountGroups
        .where((group) => group.bookId != _activeBookId)
        .toList();
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    final moved = groups.removeAt(oldIndex);
    groups.insert(newIndex, moved);
    _accountGroups
      ..clear()
      ..addAll(otherGroups)
      ..addAll(
        groups.indexed.map((item) => item.$2.copyWith(sortOrder: item.$1)),
      );
    _persistAccountGroups();
    notifyListeners();
  }

  /// Persists the active book's account-group order after explicit save.
  Future<bool> saveAccountGroupOrderDraft(List<String> orderedIds) async {
    final current = accountGroups;
    final currentIds = current.map((group) => group.id).toSet();
    if (orderedIds.length != current.length ||
        orderedIds.toSet().length != orderedIds.length ||
        !orderedIds.toSet().containsAll(currentIds)) {
      return false;
    }
    final byId = <String, AccountGroup>{
      for (final group in current) group.id: group,
    };
    final nextActive = <AccountGroup>[
      for (final item in orderedIds.indexed)
        byId[item.$2]!.copyWith(sortOrder: item.$1),
    ];
    final next = <AccountGroup>[
      for (final group in _accountGroups)
        if (group.bookId != _activeBookId) group,
      ...nextActive,
    ];
    try {
      await _repository.saveAccountGroups(next);
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _accountGroups
      ..clear()
      ..addAll(next);
    notifyListeners();
    return true;
  }

  void updateProfile(UserProfile profile) {
    _profile = profile;
    _store.write(_profileKey, jsonEncode(profile.toJson()));
    notifyListeners();
  }

  /// 个人资料编辑页的显式提交；KV 写入成功后才替换 Controller 快照。
  Future<bool> saveProfileDraft(UserProfile profile) async {
    try {
      await _store.writeAndFlush(_profileKey, jsonEncode(profile.toJson()));
    } catch (error, stackTrace) {
      _handlePersistError(error, stackTrace);
      return false;
    }
    _profile = profile;
    notifyListeners();
    return true;
  }

  void setAssetCoverUrl(String value) {
    _assetCoverUrl = value.trim();
    if (_assetCoverUrl.isEmpty) {
      _store.delete(_assetCoverKey);
    } else {
      _store.write(_assetCoverKey, _assetCoverUrl);
    }
    notifyListeners();
  }

  /// 清空账目并恢复默认数据。只有 SQLite 原子整替成功后才更新内存和 KV；
  /// 失败时保持当前数据和界面状态，调用方必须把 false 当作失败处理。
  Future<bool> resetAllData() async {
    final nextBooks = List<LedgerBook>.of(_seedLedgerBooks);
    final nextAccounts = List<Account>.of(defaultAccounts);
    final nextGroups = List<AccountGroup>.of(defaultAccountGroups);
    final nextCategories = _seedCategoriesFor(defaultLedgerBookId);
    final saved = await _runTrackedWrite(
      () => _repository.replaceAllLedgerData(
        LedgerDataSnapshot(
          books: nextBooks,
          accounts: nextAccounts,
          accountGroups: nextGroups,
          categories: nextCategories,
          tags: const <Tag>[],
          attachments: const <Attachment>[],
          entries: const <LedgerEntry>[],
          recurringRules: const <RecurringRule>[],
          monthlyBudgets: const <String, int>{},
          categoryBudgets: const <String, int>{},
          dailyBudgets: const <String, int>{},
          exchangeRates: const <ExchangeRate>[],
        ),
      ),
    );
    if (!saved) {
      return false;
    }

    _entries.clear();
    _accounts
      ..clear()
      ..addAll(nextAccounts);
    _accountGroups
      ..clear()
      ..addAll(nextGroups);
    _ledgerBooks
      ..clear()
      ..addAll(nextBooks);
    _categories
      ..clear()
      ..addAll(nextCategories);
    _tags.clear();
    _attachments.clear();
    _recurringRules.clear();
    _exchangeRates.clear();
    _monthlyBudgets.clear();
    _categoryBudgets.clear();
    _dailyBudgets.clear();
    _profile = _seedProfile;
    _themePreference = ThemePreference.system;
    _themeColorPreference = ThemeColorPreference.defaultValue;
    _navigationStylePreference = NavigationStylePreference.docked;
    _activeBookId = defaultLedgerBookId;
    _assetCoverUrl = '';
    _hapticsEnabled = true;
    _syncHaptics();
    _assetAccountViewMode = AssetAccountViewMode.type;
    _collapsedAssetSections.clear();
    _assetAccountOrders.clear();
    _assetSectionOrders.clear();
    _defaultAccountIds.clear();
    _budgetCycleStartDays.clear();
    _currencyFractionStyle = CurrencyFractionStyle.compact;
    amount_format.currencyFractionStyle = _currencyFractionStyle;
    for (final page in PanelPageKind.values) {
      _pagePanels[page] = _defaultPanelSettings(page.specs);
    }
    await _collectAttachmentOrphans();

    for (final key in <String>[
      _themeKey,
      _themeColorKey,
      _navigationStyleKey,
      _profileKey,
      _activeBookKey,
      _assetCoverKey,
      _hapticsKey,
      _assetViewModeKey,
      _assetSectionCollapsedKey,
      _assetAccountOrderKey,
      _assetSectionOrderKey,
      _homePanelsKey,
      _reportDailyPanelsKey,
      _reportMonthlyPanelsKey,
      _reportYearlyPanelsKey,
      _currencyFractionStyleKey,
      _legacyAmountFormatKey,
      _defaultAccountKey,
      _budgetCycleKey,
    ]) {
      try {
        await _store.deleteAndFlush(key);
      } catch (error, stackTrace) {
        // 账目已成功清空；偏好清空失败不改变权威数据。
        _handlePersistError(error, stackTrace);
      }
    }
    themePreferenceListenable.value = _themePreference;
    themeColorPreferenceListenable.value = _themeColorPreference;
    navigationStylePreferenceListenable.value = _navigationStylePreference;
    _markWidgetProjectionChanged();
    notifyListeners();
    return true;
  }

  String exportDataJson() {
    final payload = <String, Object?>{
      'app': 'verifin',
      // v6：所有金额改存 minor unit 整数（分/元/厘），不再用主单位 double。
      // v5：交易/退款到账日/周期规则日期改存「日历日键 + 当日秒偏移」，换时区不漂移。
      // v4：分类/标签带 bookId（账本内数据）。旧版备份仍可导入，见 importDataJson。
      'version': 6,
      'exportedAt': DateTime.now().toIso8601String(),
      'data': <String, Object?>{
        'ledgerBooks': _ledgerBooks.map((book) => book.toJson()).toList(),
        'activeBookId': _activeBookId,
        'entries': _entries.map((entry) => entry.toJson()).toList(),
        'accounts': _accounts.map((account) => account.toJson()).toList(),
        'accountGroups': _accountGroups.map((group) => group.toJson()).toList(),
        'categories': _categories.map((category) => category.toJson()).toList(),
        'tags': _tags.map((tag) => tag.toJson()).toList(),
        'attachments': _attachments.map((a) => a.toJson()).toList(),
        'recurringRules': _recurringRules.map((r) => r.toJson()).toList(),
        'exchangeRates': _exchangeRates.map((rate) => rate.toJson()).toList(),
        'monthlyBudgets': Map<String, int>.from(_monthlyBudgets),
        'categoryBudgets': Map<String, int>.from(_categoryBudgets),
        'dailyBudgets': Map<String, int>.from(_dailyBudgets),
        'budgetCycleStartDays': Map<String, int>.from(_budgetCycleStartDays),
        'profile': _profile.toJson(),
        'themePreference': _themePreference.name,
        'themeColor': jsonDecode(_themeColorPreference.encode()),
        'assetCoverUrl': _assetCoverUrl,
        'hapticsEnabled': _hapticsEnabled,
        'assetAccountViewMode': _assetAccountViewMode.name,
        'collapsedAssetSections': _collapsedAssetSections.toList(),
        'assetAccountOrders': _assetAccountOrders,
        'assetSectionOrders': _assetSectionOrders,
        'homePanels': _pagePanels[PanelPageKind.home]!
            .map((item) => item.toJson())
            .toList(),
        // 「月统计」沿用旧字段名，保证旧备份可读、语义不突变。
        'reportPanels': _pagePanels[PanelPageKind.reportsMonthly]!
            .map((item) => item.toJson())
            .toList(),
        'reportDailyPanels': _pagePanels[PanelPageKind.reportsDaily]!
            .map((item) => item.toJson())
            .toList(),
        'reportYearlyPanels': _pagePanels[PanelPageKind.reportsYearly]!
            .map((item) => item.toJson())
            .toList(),
        'defaultAccountIds': Map<String, String>.from(_defaultAccountIds),
        'fabActionMode': _fabActionMode.name,
        'currencyFractionStyle': amount_format.currencyFractionStyle.name,
        'moneyUnitStyle': _moneyUnitStyle.name,
        'hideUnitInSingleCurrency': _hideUnitInSingleCurrency,
        'autoSuggestEnabled': _autoSuggestEnabled,
        'showRunningBalance': _showRunningBalance,
        'homeTrendConfig': _homeTrendConfig.toJson(),
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// 把导入数据里的附件字节从暂存来源并入附件目录，返回按实际字节数校正的元数据。
  ///
  /// 必须在任何 DB 写入之前完成：读取或写入失败即抛 [FormatException]，整次导入中止，
  /// 现有数据保持不变。没有暂存来源（如仅测 JSON 结构）时原样返回元数据。
  Future<List<Attachment>> _materializeImportedAttachments(
    List<Attachment> attachments,
    Future<Uint8List> Function(String id)? readStagedAttachment,
  ) async {
    if (attachments.isEmpty || readStagedAttachment == null) {
      return attachments;
    }
    final result = <Attachment>[];
    final written = <String>[];
    final sourceIds = <String>{
      for (final attachment in attachments) attachment.id,
    };
    try {
      for (final attachment in attachments) {
        final Uint8List bytes;
        try {
          bytes = await readStagedAttachment(attachment.id);
        } catch (error) {
          _logger?.error('备份附件读取失败', source: 'import', error: error);
          throw const FormatException('备份附件缺失或损坏');
        }
        var targetId = attachment.id;
        if (_attachmentStore.existsSync(targetId)) {
          final sameBytes = await _hasSameBytes(targetId, bytes);
          if (sameBytes) {
            result.add(attachment.copyWith(byteSize: bytes.length));
            continue;
          }
          // 外部备份可能与现有附件发生 id 碰撞。附件 id 不参与账目引用，
          // 为导入数据分配新 id，避免覆盖当前文件后因落库失败无法回滚。
          do {
            targetId = _generateId('attachment');
          } while (sourceIds.contains(targetId) ||
              _attachmentStore.existsSync(targetId));
        }
        sourceIds.add(targetId);
        await _attachmentStore.writeBytes(targetId, bytes);
        written.add(targetId);
        result.add(attachment.copyWith(id: targetId, byteSize: bytes.length));
      }
    } catch (error) {
      await _attachmentStore.deleteMany(written);
      await _collectAttachmentOrphans();
      rethrow;
    }
    return result;
  }

  Future<bool> _hasSameBytes(String id, List<int> expected) async {
    try {
      final existing = await _attachmentStore.readBytes(id);
      if (existing.length != expected.length) {
        return false;
      }
      for (var index = 0; index < existing.length; index++) {
        if (existing[index] != expected[index]) {
          return false;
        }
      }
      return true;
    } catch (_) {
      // 读不到旧文件时保守地走新 id，当前元数据引用的字节保持不动。
      return false;
    }
  }

  /// 从明文导出 JSON 导入。**字节层的格式判定（zip/加密信封/明文）不在 controller**
  /// ——调用方先经 `BackupService.decodeBackupFile` / `decryptStreamToZip`（必要时
  /// `decryptEnvelope`）还原成明文 JSON 再传入，controller 只认 JSON。
  /// [readStagedAttachment] 提供备份里附件字节（zip 解包到暂存目录后按 id 读取）。
  /// 旧版内嵌 base64 的明文备份会在解包层先转成同样的暂存形态，因此这里只有一条路径。
  /// 附件字节先于任何 DB 写入落盘，读取/写入失败即中止导入、现有数据零改动。
  Future<void> importDataJson(
    String rawJson, {
    Future<Uint8List> Function(String id)? readStagedAttachment,
  }) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      // jsonDecode 的原始报错是英文（Unexpected character…），不能直接展示给用户。
      throw const FormatException('备份文件格式不正确');
    }
    if (decoded is! Map) {
      throw const FormatException('备份文件格式不正确');
    }
    final root = Map<String, Object?>.from(decoded);

    final rawVersion = root['version'];
    if (rawVersion != null && rawVersion is! num) {
      throw const FormatException('备份版本格式不正确');
    }
    final version = (rawVersion as num?)?.toInt() ?? 1;
    if (version < 1 || version > 6) {
      throw FormatException('不支持的备份版本：$version');
    }
    // v6 起金额存 minor unit 整数；v1–v5 是主单位 double，按各金额币种换算。
    final legacyAmounts = version < 6;

    // 防御性拦截加密信封：它带 `app:'verifin'` 但只有密文、无任何数据键，若直接
    // 往下走会被当成「空备份」用默认数据覆盖并清库。加密备份必须先解密再导入。
    if (root['enc'] != null || root.containsKey('cipher')) {
      throw const FormatException('这是加密备份，请先输入口令解密后再导入');
    }

    final dataValue = root['data'] ?? root;
    if (dataValue is! Map) {
      throw const FormatException('备份文件缺少数据内容');
    }
    final data = Map<String, Object?>.from(dataValue);

    // 只接受本应用的备份：必须至少含一个已知数据键。仅有 `app` 标记而无任何数据键
    // 的 JSON（如残缺/异常文件）一律拒绝，绝不在导入前清空/覆盖现有数据。
    final looksLikeVeriFinBackup = data.keys.any(_knownBackupDataKeys.contains);
    if (!looksLikeVeriFinBackup) {
      throw const FormatException('不是本应用的备份文件');
    }

    final importedBooks = _decodeModelList<LedgerBook>(
      data['ledgerBooks'],
      LedgerBook.fromJson,
    );
    final nextLedgerBooks = <LedgerBook>[
      ...(importedBooks.isEmpty ? _seedLedgerBooks : importedBooks),
    ];
    if (!nextLedgerBooks.any((book) => book.id == defaultLedgerBookId)) {
      nextLedgerBooks.insert(0, _seedLedgerBooks.first);
    }

    final importedActiveBookId = data['activeBookId'] as String?;
    final nextActiveBookId =
        importedActiveBookId != null &&
            nextLedgerBooks.any((book) => book.id == importedActiveBookId)
        ? importedActiveBookId
        : defaultLedgerBookId;

    // 账户先解码：旧备份的三层金额要按「来源账户币种 / 转入账户币种 / 账本本位币」
    // 分别换算，只看交易币种会在 JPY/KWD 等不同 minor unit 的账本里差 10/100/1000 倍。
    final nextAccounts = _decodeModelList<Account>(
      data['accounts'],
      (json) => Account.fromJson(json, legacyAmounts: legacyAmounts),
    );
    final accountCurrencies = <String, String>{
      for (final account in nextAccounts) account.id: account.currencyCode,
    };
    final bookBaseCurrencyCodes = <String, String>{
      for (final book in nextLedgerBooks) book.id: book.baseCurrencyCode,
    };
    String bookBaseCurrencyFor(Object? bookId) =>
        bookBaseCurrencyCodes[bookId as String? ?? ''] ?? defaultCurrencyCode;
    var nextEntries = _decodeModelList<LedgerEntry>(data['entries'], (json) {
      if (!legacyAmounts) {
        return LedgerEntry.fromJson(json);
      }
      final accountId = json['accountId'] as String?;
      final toAccountId = json['toAccountId'] as String?;
      return LedgerEntry.fromJson(
        json,
        legacyAmounts: true,
        accountCurrencyCode: accountCurrencies[accountId],
        toAccountCurrencyCode: accountCurrencies[toAccountId],
        baseCurrencyCode: bookBaseCurrencyFor(json['bookId']),
      );
    });
    final nextAccountGroups = _decodeModelList<AccountGroup>(
      data['accountGroups'],
      AccountGroup.fromJson,
    );
    final importedCategories = _decodeModelList<Category>(
      data['categories'],
      Category.fromJson,
    );
    final importedTags = _decodeModelList<Tag>(data['tags'], Tag.fromJson);
    var nextCategories = importedCategories;
    var nextTags = importedTags;
    final importedAttachments = _decodeModelList<Attachment>(
      data['attachments'],
      Attachment.fromJson,
    );
    final importedEntryIds = <String>{
      for (final entry in nextEntries) entry.id,
    };
    final importedAttachmentIds = <String>{};
    for (final attachment in importedAttachments) {
      if (!isValidAttachmentId(attachment.id) ||
          !importedAttachmentIds.add(attachment.id) ||
          attachment.entryId.isEmpty ||
          !importedEntryIds.contains(attachment.entryId) ||
          attachment.byteSize < 0) {
        throw const FormatException('备份附件元数据不合法');
      }
    }
    var nextAttachments = importedAttachments;
    var nextRecurringRules = _decodeModelList<RecurringRule>(
      data['recurringRules'],
      (json) {
        if (!legacyAmounts) {
          return RecurringRule.fromJson(json);
        }
        final accountId = json['accountId'] as String?;
        final toAccountId = json['toAccountId'] as String?;
        return RecurringRule.fromJson(
          json,
          legacyAmounts: true,
          accountCurrencyCode: accountCurrencies[accountId],
          toAccountCurrencyCode: accountCurrencies[toAccountId],
          baseCurrencyCode: bookBaseCurrencyFor(json['bookId']),
        );
      },
    );
    final nextExchangeRates = _decodeModelList<ExchangeRate>(
      data['exchangeRates'],
      ExchangeRate.fromJson,
    );
    final nextMonthlyBudgets = _bookScopedBudgets(
      _decodeBudgets(
        data['monthlyBudgets'],
        bookBaseCurrencyCodes: bookBaseCurrencyCodes,
        legacyAmounts: legacyAmounts,
      ),
    );
    var nextCategoryBudgets = _bookScopedBudgets(
      _decodeBudgets(
        data['categoryBudgets'],
        bookBaseCurrencyCodes: bookBaseCurrencyCodes,
        legacyAmounts: legacyAmounts,
      ),
    );

    final nextBookIds = <String>[for (final book in nextLedgerBooks) book.id];
    // v4 起分类/标签带 bookId；更早的备份里它们是全局的，必须展开成每个账本一份并把
    // 引用改写到副本 id（详见 legacy_book_scope.dart 的取舍说明）。
    if (version < 4) {
      final expansion = expandLegacyScopedRecords(
        bookIds: nextBookIds,
        categories: importedCategories,
        tags: importedTags,
        nextId: _generateId,
      );
      nextCategories = expansion.categories;
      nextTags = expansion.tags;
      nextEntries = <LedgerEntry>[
        for (final entry in nextEntries)
          entry.copyWith(
            categoryId:
                expansion.categoryIdFor(entry.bookId, entry.categoryId) ??
                entry.categoryId,
            tagIds: <String>[
              for (final id in entry.tagIds)
                expansion.tagIdFor(entry.bookId, id) ?? id,
            ],
          ),
      ];
      nextRecurringRules = <RecurringRule>[
        for (final rule in nextRecurringRules)
          rule.copyWith(
            categoryId:
                expansion.categoryIdFor(rule.bookId, rule.categoryId) ??
                rule.categoryId,
          ),
      ];
      nextCategoryBudgets = expansion.rewriteCategoryBudgetKeys(
        nextCategoryBudgets,
      );
    }
    // 每个账本都要有分类：备份完全没带分类、或某个账本一条都没有时播种默认集。
    nextCategories = withSeededBookCategories(
      nextCategories,
      bookIds: nextBookIds,
      english: _seedEnglish,
      nextId: () => _generateId('category'),
    );
    nextEntries.sort(_compareEntriesLatestFirst);
    // 按日预算键是纯 bookId（无日期前缀），无需 _bookScopedBudgets 迁移。
    final nextDailyBudgets = _decodeBudgets(
      data['dailyBudgets'],
      bookBaseCurrencyCodes: bookBaseCurrencyCodes,
      legacyAmounts: legacyAmounts,
    );
    // 预算周期起始日（键为 bookId）：旧备份缺键回落空表（= 全部自然月）。
    final rawBudgetCycles = data['budgetCycleStartDays'];
    final nextBudgetCycleStartDays = <String, int>{
      if (rawBudgetCycles is Map)
        for (final entry in rawBudgetCycles.entries)
          if (entry.value is num)
            entry.key.toString(): clampBudgetCycleStartDay(
              (entry.value as num).toInt(),
            ),
    };

    final profileValue = data['profile'];
    final nextProfile = profileValue is Map
        ? UserProfile.fromJson(Map<String, Object?>.from(profileValue))
        : _seedProfile;
    final nextThemePreference = ThemePreference.fromStorage(
      data['themePreference'] as String?,
    );
    final nextThemeColorPreference = ThemeColorPreference.fromStorage(
      data['themeColor'] is Map
          ? jsonEncode(data['themeColor'])
          : data['themeColor'] as String?,
    );
    final nextAssetCoverUrl = data['assetCoverUrl'] as String? ?? '';
    final nextHapticsEnabled = data['hapticsEnabled'] as bool? ?? true;
    final nextAssetAccountViewMode = AssetAccountViewMode.fromStorage(
      data['assetAccountViewMode'] as String?,
    );
    final nextCollapsedAssetSections = _decodeStringSet(
      data['collapsedAssetSections'],
    );
    final nextAssetAccountOrders = _decodeStringListMap(
      data['assetAccountOrders'],
    );
    final nextAssetSectionOrders = _decodeStringListMap(
      data['assetSectionOrders'],
    );
    // 旧备份没有面板字段,归一化会补全默认开启的面板。
    final nextHomePanels = _normalizePanelSettings(
      _decodeModelList<PagePanelSetting>(
        data['homePanels'],
        PagePanelSetting.fromJson,
      ),
      homePanelSpecs,
    );
    // 月统计沿用旧的 `reportPanels` 字段；其余看板 Tab 的字段是新增的，
    // 旧备份缺字段时归一化为该 Tab 的默认目录。
    final nextReportMonthlyPanels = _normalizePanelSettings(
      _decodeModelList<PagePanelSetting>(
        data['reportPanels'],
        PagePanelSetting.fromJson,
      ),
      reportMonthlyPanelSpecs,
    );
    final nextReportDailyPanels = _normalizePanelSettings(
      _decodeModelList<PagePanelSetting>(
        data['reportDailyPanels'],
        PagePanelSetting.fromJson,
      ),
      reportDailyPanelSpecs,
    );
    final nextReportYearlyPanels = _normalizePanelSettings(
      _decodeModelList<PagePanelSetting>(
        data['reportYearlyPanels'],
        PagePanelSetting.fromJson,
      ),
      reportYearlyPanelSpecs,
    );
    // 以下 4 项是设备偏好，缺键（旧备份）回落默认，与 theme/haptics 等同一套「整替」语义。
    final rawDefaultAccounts = data['defaultAccountIds'];
    final nextDefaultAccountIds = <String, String>{
      if (rawDefaultAccounts is Map)
        for (final entry in rawDefaultAccounts.entries)
          entry.key.toString(): entry.value.toString(),
    };
    final nextFabActionMode = FabActionMode.fromStorage(
      data['fabActionMode'] as String?,
    );
    // 旧备份只有 `amountForceTwoDecimals`（布尔）时按「标准精度 / 精简尾零」重解释。
    final nextCurrencyFractionStyle = data.containsKey('currencyFractionStyle')
        ? CurrencyFractionStyle.fromStorage(
            data['currencyFractionStyle'] as String?,
          )
        : (data['amountForceTwoDecimals'] as bool? ?? false)
        ? CurrencyFractionStyle.standard
        : CurrencyFractionStyle.compact;
    final nextMoneyUnitStyle = MoneyUnitStyle.fromStorage(
      data['moneyUnitStyle'] as String?,
    );
    final nextHideUnitInSingleCurrency =
        data['hideUnitInSingleCurrency'] as bool? ?? true;
    // 旧备份没有这个键：按「功能一直是开着的」还原，不因恢复备份而静默关掉。
    final nextAutoSuggestEnabled = data['autoSuggestEnabled'] as bool? ?? true;
    // 旧备份没有这个键：默认关闭，保持旧行为。
    final nextShowRunningBalance = data['showRunningBalance'] as bool? ?? false;
    final homeTrendValue = data['homeTrendConfig'];
    final nextHomeTrendConfig = homeTrendValue is Map
        ? HomeTrendConfig.fromJson(Map<String, dynamic>.from(homeTrendValue))
        : HomeTrendConfig.defaults;

    _validateImportedCurrencyData(
      books: nextLedgerBooks,
      accounts: nextAccounts,
      entries: nextEntries,
      recurringRules: nextRecurringRules,
      exchangeRates: nextExchangeRates,
      monthlyBudgets: nextMonthlyBudgets,
      categoryBudgets: nextCategoryBudgets,
      dailyBudgets: nextDailyBudgets,
    );
    final ledgerIssue = validateLedgerEntries(
      books: nextLedgerBooks,
      accounts: nextAccounts,
      entries: nextEntries,
      allowMissingAccounts: true,
    );
    if (ledgerIssue != null &&
        ledgerIssue.code != LedgerDataValidationCode.staleRefundCache) {
      throw FormatException('账目关联或金额不合法：${ledgerIssue.code.name}');
    }
    nextAttachments = await _materializeImportedAttachments(
      importedAttachments,
      readStagedAttachment,
    );

    final oldBooks = List<LedgerBook>.of(_ledgerBooks);
    final oldAccounts = List<Account>.of(_accounts);
    final oldGroups = List<AccountGroup>.of(_accountGroups);
    final oldCategories = List<Category>.of(_categories);
    final oldTags = List<Tag>.of(_tags);
    final oldAttachments = List<Attachment>.of(_attachments);
    final oldEntries = List<LedgerEntry>.of(_entries);
    final oldRules = List<RecurringRule>.of(_recurringRules);
    final oldRates = List<ExchangeRate>.of(_exchangeRates);
    final oldMonthlyBudgets = Map<String, int>.of(_monthlyBudgets);
    final oldCategoryBudgets = Map<String, int>.of(_categoryBudgets);
    final oldDailyBudgets = Map<String, int>.of(_dailyBudgets);
    final oldBudgetCycleStartDays = Map<String, int>.of(_budgetCycleStartDays);
    final oldActiveBookId = _activeBookId;
    final oldProfile = _profile;
    final oldThemePreference = _themePreference;
    final oldThemeColorPreference = _themeColorPreference;
    final oldAssetCoverUrl = _assetCoverUrl;
    final oldHapticsEnabled = _hapticsEnabled;
    final oldAssetAccountViewMode = _assetAccountViewMode;
    final oldCollapsedAssetSections = Set<String>.of(_collapsedAssetSections);
    final oldAssetAccountOrders = <String, List<String>>{
      for (final entry in _assetAccountOrders.entries)
        entry.key: List<String>.of(entry.value),
    };
    final oldAssetSectionOrders = <String, List<String>>{
      for (final entry in _assetSectionOrders.entries)
        entry.key: List<String>.of(entry.value),
    };
    final oldPagePanels = <PanelPageKind, List<PagePanelSetting>>{
      for (final entry in _pagePanels.entries)
        entry.key: List<PagePanelSetting>.of(entry.value),
    };
    final oldDefaultAccountIds = Map<String, String>.of(_defaultAccountIds);
    final oldFabActionMode = _fabActionMode;
    final oldCurrencyFractionStyle = _currencyFractionStyle;
    final oldMoneyUnitStyle = _moneyUnitStyle;
    final oldHideUnitInSingleCurrency = _hideUnitInSingleCurrency;
    final oldAutoSuggestEnabled = _autoSuggestEnabled;
    final oldShowRunningBalance = _showRunningBalance;
    final oldHomeTrendConfig = _homeTrendConfig;

    // 账目集合的版本切换只允许发生在「同步段」：自愈是纯内存同步操作，先算出
    // 最终快照，再把账目集合恢复成旧值，只有 SQLite 整替成功后才换成新快照。
    // 这样 await 期间不存在「新账目已在内存、库还没提交」的窗口，备份/小组件
    // 等异步读取看到的始终是一致状态。
    void restoreLedgerState() {
      _ledgerBooks
        ..clear()
        ..addAll(oldBooks);
      _activeBookId = oldActiveBookId;
      _entries
        ..clear()
        ..addAll(oldEntries);
      _accounts
        ..clear()
        ..addAll(oldAccounts);
      _accountGroups
        ..clear()
        ..addAll(oldGroups);
      _categories
        ..clear()
        ..addAll(oldCategories);
      _tags
        ..clear()
        ..addAll(oldTags);
      _attachments
        ..clear()
        ..addAll(oldAttachments);
      _recurringRules
        ..clear()
        ..addAll(oldRules);
      _exchangeRates
        ..clear()
        ..addAll(oldRates);
      _monthlyBudgets
        ..clear()
        ..addAll(oldMonthlyBudgets);
      _categoryBudgets
        ..clear()
        ..addAll(oldCategoryBudgets);
      _dailyBudgets
        ..clear()
        ..addAll(oldDailyBudgets);
      _budgetCycleStartDays
        ..clear()
        ..addAll(oldBudgetCycleStartDays);
      _normalizeGroupOrder();
    }

    void applyLedgerSnapshot(LedgerDataSnapshot snapshot) {
      _ledgerBooks
        ..clear()
        ..addAll(snapshot.books);
      _entries
        ..clear()
        ..addAll(snapshot.entries);
      _accounts
        ..clear()
        ..addAll(snapshot.accounts);
      _accountGroups
        ..clear()
        ..addAll(snapshot.accountGroups);
      _categories
        ..clear()
        ..addAll(snapshot.categories);
      _tags
        ..clear()
        ..addAll(snapshot.tags);
      _attachments
        ..clear()
        ..addAll(snapshot.attachments);
      _recurringRules
        ..clear()
        ..addAll(snapshot.recurringRules);
      _exchangeRates
        ..clear()
        ..addAll(snapshot.exchangeRates);
      _monthlyBudgets
        ..clear()
        ..addAll(snapshot.monthlyBudgets);
      _categoryBudgets
        ..clear()
        ..addAll(snapshot.categoryBudgets);
      _dailyBudgets
        ..clear()
        ..addAll(snapshot.dailyBudgets);
      _normalizeGroupOrder();
    }

    try {
      _ledgerBooks
        ..clear()
        ..addAll(nextLedgerBooks);
      _activeBookId = nextActiveBookId;
      _entries
        ..clear()
        ..addAll(nextEntries);
      _accounts
        ..clear()
        ..addAll(nextAccounts);
      _accountGroups
        ..clear()
        ..addAll(nextAccountGroups);
      _normalizeGroupOrder();
      _categories
        ..clear()
        ..addAll(nextCategories);
      _tags
        ..clear()
        ..addAll(nextTags);
      _attachments
        ..clear()
        ..addAll(nextAttachments);
      _recurringRules
        ..clear()
        ..addAll(nextRecurringRules);
      _exchangeRates
        ..clear()
        ..addAll(nextExchangeRates);
      _monthlyBudgets
        ..clear()
        ..addAll(nextMonthlyBudgets);
      _categoryBudgets
        ..clear()
        ..addAll(nextCategoryBudgets);
      _dailyBudgets
        ..clear()
        ..addAll(nextDailyBudgets);
      _budgetCycleStartDays
        ..clear()
        ..addAll(nextBudgetCycleStartDays);
      _profile = nextProfile;
      _themePreference = nextThemePreference;
      _themeColorPreference = nextThemeColorPreference;
      _assetCoverUrl = nextAssetCoverUrl;
      _hapticsEnabled = nextHapticsEnabled;
      _syncHaptics();
      _assetAccountViewMode = nextAssetAccountViewMode;
      _collapsedAssetSections
        ..clear()
        ..addAll(nextCollapsedAssetSections);
      _assetAccountOrders
        ..clear()
        ..addAll(nextAssetAccountOrders);
      _assetSectionOrders
        ..clear()
        ..addAll(nextAssetSectionOrders);
      _pagePanels[PanelPageKind.home] = nextHomePanels;
      _pagePanels[PanelPageKind.reportsDaily] = nextReportDailyPanels;
      _pagePanels[PanelPageKind.reportsMonthly] = nextReportMonthlyPanels;
      _pagePanels[PanelPageKind.reportsYearly] = nextReportYearlyPanels;
      _defaultAccountIds
        ..clear()
        ..addAll(nextDefaultAccountIds);
      _fabActionMode = nextFabActionMode;
      _currencyFractionStyle = nextCurrencyFractionStyle;
      amount_format.currencyFractionStyle = nextCurrencyFractionStyle;
      _moneyUnitStyle = nextMoneyUnitStyle;
      _hideUnitInSingleCurrency = nextHideUnitInSingleCurrency;
      _autoSuggestEnabled = nextAutoSuggestEnabled;
      _showRunningBalance = nextShowRunningBalance;
      _homeTrendConfig = nextHomeTrendConfig;
      // 备份恢复零参照完整性校验，是「幽灵同名分类」与跨账本标签引用的唯一现实入口
      // （内部不一致的外部/异构/手改备份）；覆盖后跑一遍自愈，堵住这个入口。
      // 落库统一由下方 _persistAllLedgerData。
      _healCategoryData();
      // 退款自愈：把导入数据里的旧标量退款迁成关联退款条目并重算净额缓存。
      _syncRefundData();
      _healTagData();
      _healRecurringRules();
      final importedSnapshot = _ledgerDataSnapshot();
      // 预算周期起始日不进 LedgerDataSnapshot（属预算设置），自愈不回改它，
      // 但 await 前同样要先回到旧值，成功后再换入。
      final importedBudgetCycleStartDays = Map<String, int>.of(
        _budgetCycleStartDays,
      );
      // await 前回到旧的一致状态；成功后再整体换入自愈后的新快照。
      restoreLedgerState();
      final saved = await _runTrackedWrite(
        () => _repository.replaceAllLedgerData(importedSnapshot),
      );
      if (!saved) {
        throw StateError('备份保存失败');
      }
      applyLedgerSnapshot(importedSnapshot);
      _budgetCycleStartDays
        ..clear()
        ..addAll(importedBudgetCycleStartDays);
      _activeBookId = nextActiveBookId;
    } catch (error) {
      restoreLedgerState();
      _profile = oldProfile;
      _themePreference = oldThemePreference;
      _themeColorPreference = oldThemeColorPreference;
      _assetCoverUrl = oldAssetCoverUrl;
      _hapticsEnabled = oldHapticsEnabled;
      _syncHaptics();
      _assetAccountViewMode = oldAssetAccountViewMode;
      _collapsedAssetSections
        ..clear()
        ..addAll(oldCollapsedAssetSections);
      _assetAccountOrders
        ..clear()
        ..addAll(oldAssetAccountOrders);
      _assetSectionOrders
        ..clear()
        ..addAll(oldAssetSectionOrders);
      _pagePanels
        ..clear()
        ..addAll(oldPagePanels);
      _defaultAccountIds
        ..clear()
        ..addAll(oldDefaultAccountIds);
      _fabActionMode = oldFabActionMode;
      _currencyFractionStyle = oldCurrencyFractionStyle;
      amount_format.currencyFractionStyle = oldCurrencyFractionStyle;
      _moneyUnitStyle = oldMoneyUnitStyle;
      _hideUnitInSingleCurrency = oldHideUnitInSingleCurrency;
      _autoSuggestEnabled = oldAutoSuggestEnabled;
      _showRunningBalance = oldShowRunningBalance;
      _homeTrendConfig = oldHomeTrendConfig;
      await _collectAttachmentOrphans();
      rethrow;
    }
    _store.write(_activeBookKey, _activeBookId);
    _store.write(_profileKey, jsonEncode(_profile.toJson()));
    _store.write(_themeKey, _themePreference.name);
    _store.write(_themeColorKey, _themeColorPreference.encode());
    _store.write(_hapticsKey, _hapticsEnabled.toString());
    _store.write(_assetViewModeKey, _assetAccountViewMode.name);
    _persistAssetSectionCollapsed();
    _persistAssetAccountOrders();
    _persistAssetSectionOrders();
    for (final page in PanelPageKind.values) {
      _persistPagePanels(page);
    }
    _persistDefaultAccounts();
    _persistBudgetCycleStartDays();
    _store.write(_fabActionKey, _fabActionMode.name);
    _store.write(_currencyFractionStyleKey, _currencyFractionStyle.name);
    _store.delete(_legacyAmountFormatKey);
    _store.write(_moneyUnitStyleKey, _moneyUnitStyle.name);
    _store.write(
      _hideSingleCurrencyUnitKey,
      _hideUnitInSingleCurrency.toString(),
    );
    _store.write(_autoSuggestKey, _autoSuggestEnabled.toString());
    _store.write(_runningBalanceKey, _showRunningBalance.toString());
    _store.write(_homeTrendKey, _homeTrendConfig.encode());
    if (_assetCoverUrl.isEmpty) {
      _store.delete(_assetCoverKey);
    } else {
      _store.write(_assetCoverKey, _assetCoverUrl);
    }
    themePreferenceListenable.value = _themePreference;
    themeColorPreferenceListenable.value = _themeColorPreference;
    // 恢复后旧账本的附件文件已不被任何元数据引用，立即回收，
    // 不把可恢复的图片留到下次冷启动。
    await _collectAttachmentOrphans();
    _markWidgetProjectionChanged();
    notifyListeners();
  }

  void _validateImportedCurrencyData({
    required List<LedgerBook> books,
    required List<Account> accounts,
    required List<LedgerEntry> entries,
    required List<RecurringRule> recurringRules,
    required List<ExchangeRate> exchangeRates,
    required Map<String, int> monthlyBudgets,
    required Map<String, int> categoryBudgets,
    required Map<String, int> dailyBudgets,
  }) {
    void requireCurrency(String code, String field) {
      if (!CurrencyCatalog.isSupported(code)) {
        throw FormatException('$field 使用了不支持的币种：$code');
      }
    }

    /// 金额已是 minor unit 整数；只校验正负与零值。
    void requireAmount(
      int? value,
      String field, {
      bool positive = false,
      bool nonNegative = false,
    }) {
      if (value == null) return;
      if ((positive && value <= 0) || (nonNegative && value < 0)) {
        throw FormatException('$field 金额不合法');
      }
    }

    final booksById = <String, LedgerBook>{};
    for (final book in books) {
      if (book.id.isEmpty || booksById.containsKey(book.id)) {
        throw const FormatException('账本 id 为空或重复');
      }
      requireCurrency(book.baseCurrencyCode, '账本 ${book.id}');
      booksById[book.id] = book;
    }

    for (final account in accounts) {
      if (!booksById.containsKey(account.bookId)) {
        throw FormatException('账户 ${account.id} 引用了不存在的账本');
      }
      requireCurrency(account.currencyCode, '账户 ${account.id}');
      requireAmount(account.initialBalance, '账户 ${account.id} 初始余额');
      requireAmount(
        account.creditLimit,
        '账户 ${account.id} 信用额度',
        nonNegative: true,
      );
    }

    for (final entry in entries) {
      if (!booksById.containsKey(entry.bookId)) {
        throw FormatException('交易 ${entry.id} 引用了不存在的账本');
      }
      requireCurrency(entry.currencyCode, '交易 ${entry.id}');
      requireAmount(entry.amount, '交易 ${entry.id} 原币金额', positive: true);
      requireAmount(
        entry.accountAmount,
        '交易 ${entry.id} 账户金额',
        nonNegative: true,
      );
      requireAmount(
        entry.toAccountAmount,
        '交易 ${entry.id} 转入金额',
        nonNegative: true,
      );
      requireAmount(
        entry.baseAmount,
        '交易 ${entry.id} 本位币金额',
        nonNegative: true,
      );
      requireAmount(
        entry.refundedBaseAmount,
        '交易 ${entry.id} 已退款金额',
        nonNegative: true,
      );
      requireAmount(entry.fee, '交易 ${entry.id} 手续费', nonNegative: true);
    }

    for (final rule in recurringRules) {
      if (!booksById.containsKey(rule.bookId)) {
        throw FormatException('周期规则 ${rule.id} 引用了不存在的账本');
      }
      requireCurrency(rule.currencyCode, '周期规则 ${rule.id}');
      requireAmount(rule.amount, '周期规则 ${rule.id} 原币金额', positive: true);
      requireAmount(
        rule.accountAmount,
        '周期规则 ${rule.id} 账户金额',
        nonNegative: true,
      );
      requireAmount(
        rule.toAccountAmount,
        '周期规则 ${rule.id} 转入金额',
        nonNegative: true,
      );
      requireAmount(
        rule.baseAmount,
        '周期规则 ${rule.id} 本位币金额',
        nonNegative: true,
      );
    }

    final rateKeys = <String>{};
    for (final rate in exchangeRates) {
      final book = booksById[rate.bookId];
      if (book == null) {
        throw FormatException('汇率 ${rate.id} 引用了不存在的账本');
      }
      requireCurrency(rate.baseCurrencyCode, '汇率 ${rate.id} 本位币');
      requireCurrency(rate.currencyCode, '汇率 ${rate.id} 外币');
      if (rate.baseCurrencyCode != book.baseCurrencyCode ||
          rate.currencyCode == rate.baseCurrencyCode) {
        throw FormatException('汇率 ${rate.id} 的币种方向不合法');
      }
      if (!isValidExchangeRate(rate.rateToBase)) {
        throw FormatException('汇率 ${rate.id} 不合法');
      }
      final key =
          '${rate.bookId}:${rate.currencyCode}:${currencyDateKey(rate.effectiveDate)}';
      if (rate.id.isEmpty || !rateKeys.add(key)) {
        throw const FormatException('汇率 id 为空或同日记录重复');
      }
    }

    for (final item in <Map<String, int>>[
      monthlyBudgets,
      categoryBudgets,
      dailyBudgets,
    ]) {
      for (final entry in item.entries) {
        requireAmount(entry.value, '预算 ${entry.key}', nonNegative: true);
      }
    }
  }

  int accountBalance(Account account) {
    final cached = _accountBalanceCache ??= _computeAccountBalances();
    final value = cached[account.id];
    if (value != null) {
      return value;
    }
    // 不在当前账户集合里（如草稿账户）：退回逐条计算。
    var balance = account.initialBalance;
    for (final entry in _entries) {
      if (entry.bookId == account.bookId &&
          entryTouchesAccount(entry, account.id)) {
        balance += accountDeltaForEntry(entry, account.id);
      }
    }
    return balance;
  }

  /// 一次遍历算出全部账户余额，供 [accountBalance] 复用。
  ///
  /// 逐账户调用是 O(账户数 × 交易数)，而首页、资产页、个人页和桌面小组件每次
  /// 重建都要取一遍全部余额。结果按账户币种归一，缓存由 [_invalidateDerivedViews] 失效。
  Map<String, int> _computeAccountBalances() {
    final accountsById = <String, Account>{
      for (final account in _accounts) account.id: account,
    };
    final balances = <String, int>{
      for (final account in _accounts) account.id: account.initialBalance,
    };
    for (final entry in _entries) {
      final fromId = entry.accountId;
      if (fromId.isNotEmpty) {
        final account = accountsById[fromId];
        if (account != null && account.bookId == entry.bookId) {
          balances[fromId] =
              balances[fromId]! + accountDeltaForEntry(entry, fromId);
        }
      }
      final toId = entry.toAccountId;
      // 转出=转入时不重复计入：accountDeltaForEntry 已把两端的净额合并算好。
      if (toId != null && toId.isNotEmpty && toId != fromId) {
        final account = accountsById[toId];
        if (account != null && account.bookId == entry.bookId) {
          balances[toId] = balances[toId]! + accountDeltaForEntry(entry, toId);
        }
      }
    }
    return <String, int>{
      for (final account in _accounts) account.id: balances[account.id]!,
    };
  }

  /// 载入偏好类小数据（KV）。账目类数据由 [_loadFromRepository] 从 SQLite 载入。
}
