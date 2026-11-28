import 'package:verifin/app/models.dart';
import 'package:verifin/data/ledger_repository.dart';

/// 纯内存仓储实现，供 widget / 控制器逻辑测试注入。
///
/// saveX 同步更新内部状态（返回已完成的 Future），因此不会引入真实异步 I/O，
/// 避免与 testWidgets 的 fake-async 冲突；同一实例在多个控制器间共享即模拟重启后
/// 从同一存储重新载入。
class InMemoryLedgerRepository implements LedgerRepository {
  List<LedgerEntry> _entries = <LedgerEntry>[];
  List<LedgerBook> _books = <LedgerBook>[];
  List<Account> _accounts = <Account>[];
  List<AccountGroup> _groups = <AccountGroup>[];
  List<Category> _categories = <Category>[];
  List<Tag> _tags = <Tag>[];
  List<Attachment> _attachments = <Attachment>[];
  List<RecurringRule> _recurringRules = <RecurringRule>[];
  List<ExchangeRate> _exchangeRates = <ExchangeRate>[];
  Map<String, int> _monthlyBudgets = <String, int>{};
  Map<String, int> _categoryBudgets = <String, int>{};
  Map<String, int> _dailyBudgets = <String, int>{};

  @override
  Future<List<LedgerEntry>> loadEntries() async =>
      List<LedgerEntry>.of(_entries);

  @override
  Future<void> saveEntries(List<LedgerEntry> entries) async {
    _entries = List<LedgerEntry>.of(entries);
  }

  @override
  Future<List<LedgerBook>> loadBooks() async => List<LedgerBook>.of(_books);

  @override
  Future<void> saveBooks(List<LedgerBook> books) async {
    _books = List<LedgerBook>.of(books);
  }

  @override
  Future<List<Account>> loadAccounts() async => List<Account>.of(_accounts);

  @override
  Future<void> saveAccounts(List<Account> accounts) async {
    _accounts = List<Account>.of(accounts);
  }

  @override
  Future<List<AccountGroup>> loadAccountGroups() async =>
      List<AccountGroup>.of(_groups);

  @override
  Future<void> saveAccountGroups(List<AccountGroup> groups) async {
    _groups = List<AccountGroup>.of(groups);
  }

  @override
  Future<List<Category>> loadCategories() async =>
      List<Category>.of(_categories);

  @override
  Future<void> saveCategories(List<Category> categories) async {
    _categories = List<Category>.of(categories);
  }

  @override
  Future<List<Tag>> loadTags() async => List<Tag>.of(_tags);

  @override
  Future<void> saveTags(List<Tag> tags) async {
    _tags = List<Tag>.of(tags);
  }

  @override
  Future<List<Attachment>> loadAttachments() async =>
      List<Attachment>.of(_attachments);

  @override
  Future<void> saveAttachments(List<Attachment> attachments) async {
    _attachments = List<Attachment>.of(attachments);
  }

  /// 内存实现没有旧版 base64 列，迁移相关方法按「无遗留数据」退化。
  @override
  Future<String?> loadAttachmentDataUrl(String id) async => null;

  @override
  Future<List<String>> attachmentIdsWithLegacyData() async => const <String>[];

  @override
  Future<void> clearAttachmentDataUrl(String id) async {}

  @override
  Future<bool> hasLegacyAttachmentColumn() async => false;

  @override
  Future<bool> dropLegacyAttachmentData() async => false;

  @override
  Future<void> saveEntryAggregate({
    required List<LedgerEntry> entries,
    required List<Attachment> attachments,
    List<ExchangeRate>? exchangeRates,
  }) async {
    _entries = List<LedgerEntry>.of(entries);
    _attachments = List<Attachment>.of(attachments);
    if (exchangeRates != null) {
      _exchangeRates = List<ExchangeRate>.of(exchangeRates);
    }
  }

  @override
  Future<List<RecurringRule>> loadRecurringRules() async =>
      List<RecurringRule>.of(_recurringRules);

  @override
  Future<void> saveRecurringRules(List<RecurringRule> rules) async {
    _recurringRules = List<RecurringRule>.of(rules);
  }

  @override
  Future<void> saveRecurringGeneration({
    required List<LedgerEntry> entries,
    required List<RecurringRule> recurringRules,
  }) async {
    _entries = List<LedgerEntry>.of(entries);
    _recurringRules = List<RecurringRule>.of(recurringRules);
  }

  @override
  Future<List<ExchangeRate>> loadExchangeRates() async =>
      List<ExchangeRate>.of(_exchangeRates);

  @override
  Future<void> saveExchangeRates(List<ExchangeRate> rates) async {
    _exchangeRates = List<ExchangeRate>.of(rates);
  }

  @override
  Future<Map<String, int>> loadMonthlyBudgets() async =>
      Map<String, int>.of(_monthlyBudgets);

  @override
  Future<void> saveMonthlyBudgets(Map<String, int> budgets) async {
    _monthlyBudgets = Map<String, int>.of(budgets);
  }

  @override
  Future<Map<String, int>> loadCategoryBudgets() async =>
      Map<String, int>.of(_categoryBudgets);

  @override
  Future<void> saveCategoryBudgets(Map<String, int> budgets) async {
    _categoryBudgets = Map<String, int>.of(budgets);
  }

  @override
  Future<Map<String, int>> loadDailyBudgets() async =>
      Map<String, int>.of(_dailyBudgets);

  @override
  Future<void> saveDailyBudgets(Map<String, int> budgets) async {
    _dailyBudgets = Map<String, int>.of(budgets);
  }

  @override
  Future<void> saveBudgetSettings({
    required Map<String, int> monthlyBudgets,
    required Map<String, int> categoryBudgets,
    required Map<String, int> dailyBudgets,
  }) async {
    _monthlyBudgets = Map<String, int>.of(monthlyBudgets);
    _categoryBudgets = Map<String, int>.of(categoryBudgets);
    _dailyBudgets = Map<String, int>.of(dailyBudgets);
  }

  @override
  Future<void> replaceAllLedgerData(LedgerDataSnapshot snapshot) async {
    _books = List<LedgerBook>.of(snapshot.books);
    _accounts = List<Account>.of(snapshot.accounts);
    _groups = List<AccountGroup>.of(snapshot.accountGroups);
    _categories = List<Category>.of(snapshot.categories);
    _tags = List<Tag>.of(snapshot.tags);
    _attachments = List<Attachment>.of(snapshot.attachments);
    _entries = List<LedgerEntry>.of(snapshot.entries);
    _recurringRules = List<RecurringRule>.of(snapshot.recurringRules);
    _exchangeRates = List<ExchangeRate>.of(snapshot.exchangeRates);
    _monthlyBudgets = Map<String, int>.of(snapshot.monthlyBudgets);
    _categoryBudgets = Map<String, int>.of(snapshot.categoryBudgets);
    _dailyBudgets = Map<String, int>.of(snapshot.dailyBudgets);
  }

  @override
  Future<bool> hasAnyData() async =>
      _entries.isNotEmpty ||
      _books.isNotEmpty ||
      _accounts.isNotEmpty ||
      _groups.isNotEmpty ||
      _categories.isNotEmpty ||
      _exchangeRates.isNotEmpty;
}
