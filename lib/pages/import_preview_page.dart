import 'dart:convert';

import 'package:flutter/material.dart';

import '../app/app_theme.dart';
import '../app/backup/import/duplicate_detector.dart';
import '../app/backup/transaction_import.dart';
import '../app/common_widgets.dart';
import '../app/currency_math.dart';
import '../app/ledger_math.dart';
import '../app/models.dart';
import '../app/veri_fin_scope.dart';
import '../l10n/app_localizations.dart';
import 'entry_detail_page.dart';
import 'sheets.dart';

/// 导入预览页确认后返回的结果：最终要落库的交易，以及（可能被改名的）待新建
/// 账户 / 分类候选。落库时只创建其中被保留交易实际引用到的那些。
class ImportPreviewResult {
  const ImportPreviewResult({
    required this.entries,
    required this.candidateAccounts,
    required this.candidateCategories,
    this.candidateTags = const <Tag>[],
    this.alwaysCreateAccountIds = const <String>{},
    this.candidateExchangeRates = const <ExchangeRate>[],
  });

  final List<LedgerEntry> entries;
  final List<Account> candidateAccounts;
  final List<Category> candidateCategories;

  /// 解析计划里待新建的标签（可能已被改名 / 映射到现有标签）。落库时只创建被保留
  /// 交易实际引用到的那些。
  final List<Tag> candidateTags;

  /// 即便没有交易引用也要创建的候选账户 id（Tally 携带余额的账户）；已被用户映射到
  /// 现有账户的不在其中。
  final Set<String> alwaysCreateAccountIds;
  final List<ExchangeRate> candidateExchangeRates;
}

/// 账单导入预览页：解析后、落库前展示即将导入的交易（按日期分组），用户可逐条排除
/// / 编辑，也可在「导入账户 / 分类」映射区里把某个待新建的账户/分类整体改名或映射到
/// 现有条目（对所有引用它的交易一次性生效）。
class ImportPreviewPage extends StatefulWidget {
  const ImportPreviewPage({
    super.key,
    required this.plan,
    required this.sourceLabel,
  });

  final ImportPlan plan;
  final String sourceLabel;

  @override
  State<ImportPreviewPage> createState() => _ImportPreviewPageState();
}

class _ImportPreviewPageState extends State<ImportPreviewPage> {
  final EditorExitController _exitController = EditorExitController();
  String? _initialFingerprint;
  ImportPreviewResult? _savedResult;
  late final List<LedgerEntry> _entries = List<LedgerEntry>.of(
    widget.plan.entries,
  )..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));

  final Set<String> _excluded = <String>{};

  /// 与现有账目指纹相同、默认排除的导入条目。
  Set<String> _duplicateIds = <String>{};
  bool _duplicatesInitialized = false;

  // 映射：待新建账户/分类 id → 改后的名称（默认原名）。
  late final Map<String, String> _accountName = <String, String>{
    for (final account in widget.plan.newAccounts) account.id: account.name,
  };
  late final Map<String, String> _categoryName = <String, String>{
    for (final category in widget.plan.newCategories)
      category.id: category.label,
  };
  late final Map<String, String> _tagName = <String, String>{
    for (final tag in widget.plan.newTags) tag.id: tag.label,
  };
  // 映射：待新建账户/分类/标签 id → 映射到的现有条目 id（存在=映射，缺省=新建）。
  final Map<String, String> _accountMapTo = <String, String>{};
  final Map<String, String> _categoryMapTo = <String, String>{};
  final Map<String, String> _tagMapTo = <String, String>{};

  /// 导入预览按天分批渲染：账单可能有数千行，不能一次把全部分组建出来。
  static const int _groupBatchSize = 20;
  int _visibleGroupCount = _groupBatchSize;
  List<DateEntryGroup>? _cachedDisplayGroups;
  int? _cachedDisplaySignature;

  // 携带余额的来源（Tally）默认展开账户区，便于核对账户与余额；其余默认折叠。
  late bool _accountsExpanded = widget.plan.standaloneAccountIds.isNotEmpty;
  // 有「未分类」兜底候选（来源缺失分类的交易归入它）时默认展开分类映射区，
  // 提醒用户可把这批交易整体映射到具体分类，而不是导入后才发现一堆「未分类」。
  late bool _categoriesExpanded = widget.plan.newCategories.any(
    (category) => category.isUncategorized,
  );
  bool _tagsExpanded = false;
  bool _saveImportedRates = false;

  @override
  void initState() {
    super.initState();
    // 指纹必须在「疑似重复默认排除」之后才建立，否则首次 build 就会被判成
    // 有未保存修改（用户什么都没做，返回却弹确认）。
  }

  Iterable<LedgerEntry> get _rootEntries =>
      _entries.where((entry) => entry.type != EntryType.refund);

  bool _isIncluded(LedgerEntry entry) {
    if (entry.type == EntryType.refund) {
      final parentId = entry.refundOf;
      return parentId != null &&
          _rootEntries.any((root) => root.id == parentId) &&
          !_excluded.contains(parentId);
    }
    return !_excluded.contains(entry.id);
  }

  /// 某待新建账户导入后的余额 = 初始余额 + 该账户在**当前保留且编辑后**的待导入交易
  /// 中的增量合计。只算保留交易，与落库（`applyImportEntries` 同样只加入保留交易）
  /// 结果一致——排除或改金额后此处会随之更新，不再一直显示来源原始余额。
  int _accountResultingBalance(Account account) {
    var balance = account.initialBalance;
    for (final entry in _entries) {
      if (!_isIncluded(entry)) {
        continue;
      }
      balance += accountDeltaForEntry(entry, account.id);
    }
    return balance;
  }

  /// 该来源是否携带账户余额（Tally 等）：有独立账户即认为带余额，用于决定是否展示金额。
  bool get _hasAccountBalances => widget.plan.standaloneAccountIds.isNotEmpty;

  /// 会被创建的独立账户数（未映射到现有账户的）。
  int get _accountsToCreateCount => widget.plan.standaloneAccountIds
      .where((id) => !_accountMapTo.containsKey(id))
      .length;

  String _resolveAccountId(String id) => _accountMapTo[id] ?? id;
  String _resolveCategoryId(String id) => _categoryMapTo[id] ?? id;
  String _resolveTagId(String id) => _tagMapTo[id] ?? id;

  /// 待新建分类映射后的最终 parentId：父级被映射到现有分类时，子分类的 parentId 也
  /// 一并改指向该现有分类，避免子分类挂到一个不会被创建的父候选上。
  String? _resolvedParentId(String? parentId) =>
      parentId == null ? null : _resolveCategoryId(parentId);

  /// 把交易里对「待新建账户/分类/标签」的引用解析为最终 id（映射后）。
  LedgerEntry _resolved(LedgerEntry entry) {
    final toAccountId = entry.toAccountId;
    // 多个待新建标签可能被映射到同一现有标签，映射后去重。
    final tagIds = <String>[];
    for (final id in entry.tagIds.map(_resolveTagId)) {
      if (!tagIds.contains(id)) {
        tagIds.add(id);
      }
    }
    return entry.copyWith(
      accountId: _resolveAccountId(entry.accountId),
      categoryId: _resolveCategoryId(entry.categoryId),
      toAccountId: (toAccountId == null || toAccountId.isEmpty)
          ? toAccountId
          : _resolveAccountId(toAccountId),
      tagIds: tagIds,
    );
  }

  List<Account> _mergedAccounts(List<Account> existing) => <Account>[
    ...existing,
    ...widget.plan.newAccounts.map(
      (account) => account.copyWith(name: _accountName[account.id]),
    ),
  ];

  List<Category> _mergedCategories(List<Category> existing) => <Category>[
    ...existing,
    ...widget.plan.newCategories.map(
      (category) => category.copyWith(
        label: _categoryName[category.id],
        parentId: _resolvedParentId(category.parentId),
      ),
    ),
  ];

  void _toggle(LedgerEntry entry) {
    setState(() {
      if (_excluded.contains(entry.id)) {
        _excluded.remove(entry.id);
      } else {
        _excluded.add(entry.id);
      }
    });
  }

  void _selectAll() => setState(_excluded.clear);

  void _deselectAll() => setState(() {
    _excluded
      ..clear()
      ..addAll(_rootEntries.map((entry) => entry.id));
  });

  Future<void> _edit(
    LedgerEntry resolvedEntry,
    List<Account> accounts,
    List<Category> categories,
  ) async {
    final edited = await Navigator.of(context).push<LedgerEntry>(
      MaterialPageRoute<LedgerEntry>(
        builder: (_) => EntryDetailPage.draft(
          entry: resolvedEntry,
          extraAccounts: _mergedAccounts(accounts)
              .where(
                (account) =>
                    widget.plan.newAccounts.any((a) => a.id == account.id),
              )
              .toList(),
          extraCategories: _mergedCategories(categories)
              .where(
                (category) =>
                    widget.plan.newCategories.any((c) => c.id == category.id),
              )
              .toList(),
          // 待新建标签（可能已改名）传入草稿，令导入的标签能正确显示与勾选。
          extraTags: widget.plan.newTags
              .map((tag) => tag.copyWith(label: _tagName[tag.id]))
              .toList(),
        ),
      ),
    );
    if (edited == null || !mounted) {
      return;
    }
    setState(() {
      final index = _entries.indexWhere((item) => item.id == edited.id);
      if (index != -1) {
        _entries[index] = edited;
      }
    });
  }

  ImportPreviewResult _buildResult() {
    final included = _entries
        .where(_isIncluded)
        .map(_resolved)
        .toList(growable: false);
    return ImportPreviewResult(
      entries: included,
      candidateAccounts: widget.plan.newAccounts
          .map((account) => account.copyWith(name: _accountName[account.id]))
          .toList(),
      candidateCategories: widget.plan.newCategories
          .map(
            (category) => category.copyWith(
              label: _categoryName[category.id],
              parentId: _resolvedParentId(category.parentId),
            ),
          )
          .toList(),
      candidateTags: widget.plan.newTags
          .map((tag) => tag.copyWith(label: _tagName[tag.id]))
          .toList(),
      // 映射到现有账户的独立账户不再新建（交易已改指向现有账户）。
      alwaysCreateAccountIds: widget.plan.standaloneAccountIds
          .where((id) => !_accountMapTo.containsKey(id))
          .toSet(),
      candidateExchangeRates: _saveImportedRates
          ? <ExchangeRate>[
              for (final candidate in widget.plan.exchangeRateCandidates)
                if (candidate.entryIds.any(
                  (entryId) => included.any((entry) => entry.id == entryId),
                ))
                  candidate.rate,
            ]
          : const <ExchangeRate>[],
    );
  }

  Map<String, String> _sortedMap(Map<String, String> source) =>
      Map<String, String>.fromEntries(
        source.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
      );

  String get _draftFingerprint {
    final excluded = _excluded.toList()..sort();
    return jsonEncode(<String, Object?>{
      'entries': _entries.map((entry) => entry.toJson()).toList(),
      'excluded': excluded,
      'accountName': _sortedMap(_accountName),
      'categoryName': _sortedMap(_categoryName),
      'tagName': _sortedMap(_tagName),
      'accountMapTo': _sortedMap(_accountMapTo),
      'categoryMapTo': _sortedMap(_categoryMapTo),
      'tagMapTo': _sortedMap(_tagMapTo),
      'saveImportedRates': _saveImportedRates,
    });
  }

  bool get _isDirty => _draftFingerprint != _initialFingerprint;

  Future<void> _confirm() async {
    if (await _save() && mounted) {
      _exitController.exit(result: () => _savedResult);
    }
  }

  Future<bool> _save() async {
    final result = _buildResult();
    if (result.entries.isEmpty && result.alwaysCreateAccountIds.isEmpty) {
      return false;
    }
    _savedResult = result;
    return true;
  }

  Future<void> _showSkippedRows() {
    final l10n = AppLocalizations.of(context);
    final skipped = <({int line, String message})>[
      for (final error in widget.plan.errors)
        (line: error.line, message: error.message),
      for (final issue in widget.plan.conversionIssues)
        (line: issue.line, message: issue.message),
    ];
    final lines = skipped
        .take(20)
        .map((error) => l10n.lineError(error.line, error.message))
        .join('\n');
    final more = widget.plan.errorCount > 20
        ? '\n${l10n.moreLines(widget.plan.errorCount - 20)}'
        : '';
    return showSolidDialog<void>(
      context: context,
      builder: (dialogContext) => SolidDialog(
        title: l10n.importPreviewSkippedTitle,
        icon: Icons.warning_amber_rounded,
        tone: SolidDialogTone.warning,
        content: Text(
          '$lines$more',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
        ),
        actions: <SolidDialogAction>[
          SolidDialogAction(
            label: l10n.gotIt,
            kind: SolidDialogActionKind.primary,
            onPressed: (context) => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  // ── 账户映射 ────────────────────────────────────────────────
  Future<void> _pickAccountDecision(
    Account provisional,
    List<Account> existing,
  ) async {
    final l10n = AppLocalizations.of(context);
    final result = await showVeriModalSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _DecisionSheet(
        title: l10n.mappingAccountSheetTitle(_accountName[provisional.id]!),
        keepNewLabel: l10n.mappingKeepNewAccount,
        mapSectionLabel: l10n.mappingMapToExistingAccount,
        keepNewSelected: !_accountMapTo.containsKey(provisional.id),
        options: <_DecisionOption>[
          // 只允许映射到同币种账户：映射只替换 id、不重算 accountAmount /
          // baseAmount，异币种映射会把原币数字按目标币种静默解释。
          for (final account in existing.where(
            (a) => !a.hidden && a.currencyCode == provisional.currencyCode,
          ))
            _DecisionOption(
              id: account.id,
              label: account.name,
              leading: AccountIconBox(iconCode: account.iconCode, size: 26),
              selected: _accountMapTo[provisional.id] == account.id,
            ),
        ],
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() {
      if (result == _DecisionSheet.keepNewValue) {
        _accountMapTo.remove(provisional.id);
      } else {
        _accountMapTo[provisional.id] = result;
      }
    });
  }

  Future<void> _renameAccount(Account provisional) async {
    final name = await _promptName(
      title: AppLocalizations.of(context).mappingRenameAccount,
      initial: _accountName[provisional.id]!,
    );
    if (name == null || !mounted) {
      return;
    }
    setState(() {
      _accountName[provisional.id] = name;
      _accountMapTo.remove(provisional.id);
    });
  }

  // ── 分类映射 ────────────────────────────────────────────────
  Future<void> _pickCategoryDecision(
    Category provisional,
    List<Category> existing,
  ) async {
    final l10n = AppLocalizations.of(context);
    final result = await showVeriModalSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _DecisionSheet(
        title: l10n.mappingCategorySheetTitle(_categoryName[provisional.id]!),
        keepNewLabel: l10n.mappingKeepNewCategory,
        mapSectionLabel: l10n.mappingMapToExistingCategory,
        keepNewSelected: !_categoryMapTo.containsKey(provisional.id),
        options: <_DecisionOption>[
          for (final category in existing.where(
            (c) => c.type == provisional.type,
          ))
            _DecisionOption(
              id: category.id,
              label: category.label,
              leading: CategoryIconBox(
                iconCode: category.iconCode,
                color: Theme.of(context).colorScheme.primary,
                size: 26,
              ),
              selected: _categoryMapTo[provisional.id] == category.id,
            ),
        ],
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() {
      if (result == _DecisionSheet.keepNewValue) {
        _categoryMapTo.remove(provisional.id);
      } else {
        _categoryMapTo[provisional.id] = result;
      }
    });
  }

  Future<void> _renameCategory(Category provisional) async {
    final name = await _promptName(
      title: AppLocalizations.of(context).mappingRenameCategory,
      initial: _categoryName[provisional.id]!,
    );
    if (name == null || !mounted) {
      return;
    }
    setState(() {
      _categoryName[provisional.id] = name;
      _categoryMapTo.remove(provisional.id);
    });
  }

  // ── 标签映射 ────────────────────────────────────────────────
  Future<void> _pickTagDecision(Tag provisional, List<Tag> existing) async {
    final l10n = AppLocalizations.of(context);
    final result = await showVeriModalSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _DecisionSheet(
        title: l10n.mappingTagSheetTitle(_tagName[provisional.id]!),
        keepNewLabel: l10n.mappingKeepNewTag,
        mapSectionLabel: l10n.mappingMapToExistingTag,
        keepNewSelected: !_tagMapTo.containsKey(provisional.id),
        options: <_DecisionOption>[
          for (final tag in existing)
            _DecisionOption(
              id: tag.id,
              label: tag.label,
              leading: Icon(
                Icons.sell_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              selected: _tagMapTo[provisional.id] == tag.id,
            ),
        ],
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() {
      if (result == _DecisionSheet.keepNewValue) {
        _tagMapTo.remove(provisional.id);
      } else {
        _tagMapTo[provisional.id] = result;
      }
    });
  }

  Future<void> _renameTag(Tag provisional) async {
    final name = await _promptName(
      title: AppLocalizations.of(context).mappingRenameTag,
      initial: _tagName[provisional.id]!,
    );
    if (name == null || !mounted) {
      return;
    }
    setState(() {
      _tagName[provisional.id] = name;
      _tagMapTo.remove(provisional.id);
    });
  }

  Future<String?> _promptName({
    required String title,
    required String initial,
  }) {
    return showVeriTextInputDialog(
      context: context,
      title: title,
      label: AppLocalizations.of(context).mappingNewNameLabel,
      initialValue: initial,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = VeriFinScope.of(context);
    final existingAccounts = controller.accounts;
    final existingCategories = controller.categories;
    final accounts = _mergedAccounts(existingAccounts);
    final categories = _mergedCategories(existingCategories);

    // 账户/分类/标签映射会改变 _resolved 的结果；用低成本的签名缓存分组，
    // 避免勾选或滚动时反复 copyWith 整份账单。
    if (!_duplicatesInitialized) {
      _duplicatesInitialized = true;
      final duplicateAccounts = _mergedAccounts(existingAccounts);
      final duplicateCategories = _mergedCategories(existingCategories);
      _duplicateIds = findDuplicateImportEntryIds(
        imported: _rootEntries.map(_resolved),
        existing: controller.entries,
        accountNames: <String, String>{
          for (final account in duplicateAccounts) account.id: account.name,
        },
        categoryLabels: <String, String>{
          for (final category in duplicateCategories)
            category.id: category.label,
        },
      );
      _excluded.addAll(_duplicateIds);
      _initialFingerprint ??= _draftFingerprint;
    }
    _initialFingerprint ??= _draftFingerprint;

    final displaySignature = Object.hash(
      identityHashCode(_rootEntries),
      Object.hashAll(
        _accountMapTo.entries.map((item) => Object.hash(item.key, item.value)),
      ),
      Object.hashAll(
        _categoryMapTo.entries.map((item) => Object.hash(item.key, item.value)),
      ),
      Object.hashAll(
        _tagMapTo.entries.map((item) => Object.hash(item.key, item.value)),
      ),
    );
    if (_cachedDisplayGroups == null ||
        _cachedDisplaySignature != displaySignature) {
      _cachedDisplayGroups = groupEntriesByDate(
        _rootEntries.map(_resolved).toList(growable: false),
      );
      _cachedDisplaySignature = displaySignature;
    }
    final displayGroups = _cachedDisplayGroups!;
    final visibleDisplayGroups = displayGroups
        .take(_visibleGroupCount)
        .toList(growable: false);
    final selectedIds = _rootEntries
        .where(_isIncluded)
        .map((entry) => entry.id)
        .toSet();
    final includedCount = selectedIds.length;

    return UnsavedChangesGuard(
      isDirty: _isDirty,
      onSave: _save,
      popResult: () => _savedResult,
      exitController: _exitController,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: VeriHeader(
                  title: l10n.importPreviewTitle,
                  // 导入是写进当前账本的，标题里必须写清目标账本，否则多账本用户会存错地方。
                  subtitle:
                      '${widget.sourceLabel} · '
                      '${l10n.importPreviewTargetBook(controller.activeBook.name)}',
                  showBack: true,
                  actions: <Widget>[
                    if (_rootEntries.isNotEmpty)
                      HeaderTextAction(
                        label: includedCount == _rootEntries.length
                            ? l10n.importPreviewDeselectAll
                            : l10n.importPreviewSelectAll,
                        onPressed: includedCount == _rootEntries.length
                            ? _deselectAll
                            : _selectAll,
                      ),
                  ],
                ),
              ),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification.metrics.extentAfter < 800 &&
                        _visibleGroupCount < displayGroups.length) {
                      setState(() => _visibleGroupCount += _groupBatchSize);
                    }
                    return false;
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    children: <Widget>[
                      // 有交易或有跳过行时才显示交易汇总卡；纯账户导入时略去。
                      if (_rootEntries.isNotEmpty || widget.plan.errorCount > 0)
                        _SummaryCard(
                          included: includedCount,
                          total: _rootEntries.length,
                          skipped: widget.plan.errorCount,
                          onViewSkipped: _showSkippedRows,
                        ),
                      if (_duplicateIds.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        VeriCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                l10n.importDuplicatesTitle(
                                  _duplicateIds.length,
                                ),
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.importDuplicatesHint,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.6),
                                    ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () => setState(
                                    () => _excluded.removeAll(_duplicateIds),
                                  ),
                                  child: Text(l10n.importDuplicatesIncludeAll),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (widget
                          .plan
                          .exchangeRateCandidates
                          .isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        Card(
                          margin: EdgeInsets.zero,
                          child: SwitchListTile(
                            value: _saveImportedRates,
                            onChanged: (value) =>
                                setState(() => _saveImportedRates = value),
                            title: Text(l10n.importSaveExchangeRates),
                            subtitle: Text(l10n.importSaveExchangeRatesHint),
                          ),
                        ),
                      ],
                      if (widget.plan.newAccounts.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        _MappingCard(
                          title: l10n.importAccountMapping,
                          summary: _accountSummary(l10n),
                          expanded: _accountsExpanded,
                          onToggle: () => setState(
                            () => _accountsExpanded = !_accountsExpanded,
                          ),
                          rows: <Widget>[
                            for (final account in widget.plan.newAccounts)
                              _MappingRow(
                                source: account.name,
                                decision: _accountDecisionText(l10n, account),
                                keptNew: !_accountMapTo.containsKey(account.id),
                                // 携带余额的来源（Tally）展示每个账户导入后的余额，便于核对。
                                amountText: _hasAccountBalances
                                    ? formatUserMoney(
                                        _accountResultingBalance(account),
                                        account.currencyCode,
                                      )
                                    : null,
                                onRename: () => _renameAccount(account),
                                onTap: () => _pickAccountDecision(
                                  account,
                                  existingAccounts,
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (widget.plan.newCategories.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        _MappingCard(
                          title: l10n.importCategoryMapping,
                          summary: _categorySummary(l10n),
                          expanded: _categoriesExpanded,
                          onToggle: () => setState(
                            () => _categoriesExpanded = !_categoriesExpanded,
                          ),
                          rows: <Widget>[
                            for (final category in widget.plan.newCategories)
                              _MappingRow(
                                source: category.label,
                                decision: _categoryDecisionText(l10n, category),
                                keptNew: !_categoryMapTo.containsKey(
                                  category.id,
                                ),
                                onRename: () => _renameCategory(category),
                                onTap: () => _pickCategoryDecision(
                                  category,
                                  existingCategories,
                                ),
                              ),
                          ],
                        ),
                      ],
                      if (widget.plan.newTags.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 10),
                        _MappingCard(
                          title: l10n.importTagMapping,
                          summary: _tagSummary(l10n),
                          expanded: _tagsExpanded,
                          onToggle: () =>
                              setState(() => _tagsExpanded = !_tagsExpanded),
                          rows: <Widget>[
                            for (final tag in widget.plan.newTags)
                              _MappingRow(
                                source: tag.label,
                                decision: _tagDecisionText(l10n, tag),
                                keptNew: !_tagMapTo.containsKey(tag.id),
                                onRename: () => _renameTag(tag),
                                onTap: () =>
                                    _pickTagDecision(tag, controller.tags),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
                        child: Text(
                          l10n.importPreviewHint,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurface.withValues(alpha: 0.5),
                              ),
                        ),
                      ),
                      for (final group in visibleDisplayGroups) ...<Widget>[
                        DateGroupHeader(
                          date: group.date,
                          entries: group.entries,
                          baseCurrencyCode:
                              controller.activeBook.baseCurrencyCode,
                        ),
                        const SizedBox(height: 8),
                        Opacity(
                          // 全组被排除时整体淡化。
                          opacity:
                              group.entries.any(
                                (e) => selectedIds.contains(e.id),
                              )
                              ? 1
                              : 0.5,
                          child: TransactionListCard(
                            entries: group.entries,
                            accounts: accounts,
                            categories: categories,
                            baseCurrencyCode:
                                controller.activeBook.baseCurrencyCode,
                            // 草稿交易可能引用「待新建标签」的临时 id，合并现有 + 候选才能显示名字。
                            tags: <Tag>[
                              ...controller.tags,
                              ...widget.plan.newTags,
                            ],
                            selectionMode: true,
                            selectedIds: selectedIds,
                            onEntryTap: _toggle,
                            onEntryLongPress: (entry) => _edit(
                              entry,
                              existingAccounts,
                              existingCategories,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    // 有交易可导入、或有账户可创建（纯账户导入）时都可确认。
                    onPressed:
                        (includedCount == 0 && _accountsToCreateCount == 0)
                        ? null
                        : _confirm,
                    child: Text(
                      // 全部排除时按钮是禁用的；此时说清原因，而不是显示「只导入 0 个账户」。
                      includedCount == 0 && _accountsToCreateCount == 0
                          ? l10n.importPreviewNothingSelected
                          : includedCount == 0
                          ? l10n.importPreviewConfirmAccountsOnly(
                              _accountsToCreateCount,
                            )
                          : l10n.importPreviewConfirm(includedCount),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _accountDecisionText(AppLocalizations l10n, Account provisional) {
    final target = _accountMapTo[provisional.id];
    if (target != null) {
      final name = VeriFinScope.of(context).accounts
          .firstWhere((a) => a.id == target, orElse: () => provisional)
          .name;
      return l10n.mappingRowMapped(name);
    }
    final name = _accountName[provisional.id]!;
    return name == provisional.name
        ? l10n.mappingRowNew
        : l10n.mappingRowRenamed(name);
  }

  String _categoryDecisionText(AppLocalizations l10n, Category provisional) {
    final target = _categoryMapTo[provisional.id];
    if (target != null) {
      final label = VeriFinScope.of(context).categoryById(target).label;
      return l10n.mappingRowMapped(label);
    }
    final name = _categoryName[provisional.id]!;
    return name == provisional.label
        ? l10n.mappingRowNew
        : l10n.mappingRowRenamed(name);
  }

  String _tagDecisionText(AppLocalizations l10n, Tag provisional) {
    final target = _tagMapTo[provisional.id];
    if (target != null) {
      final label = VeriFinScope.of(
        context,
      ).tags.firstWhere((t) => t.id == target, orElse: () => provisional).label;
      return l10n.mappingRowMapped(label);
    }
    final name = _tagName[provisional.id]!;
    return name == provisional.label
        ? l10n.mappingRowNew
        : l10n.mappingRowRenamed(name);
  }

  String _accountSummary(AppLocalizations l10n) {
    final mapped = _accountMapTo.length;
    final keptNew = widget.plan.newAccounts.length - mapped;
    return l10n.mappingSummary(keptNew, mapped);
  }

  String _categorySummary(AppLocalizations l10n) {
    final mapped = _categoryMapTo.length;
    final keptNew = widget.plan.newCategories.length - mapped;
    return l10n.mappingSummary(keptNew, mapped);
  }

  String _tagSummary(AppLocalizations l10n) {
    final mapped = _tagMapTo.length;
    final keptNew = widget.plan.newTags.length - mapped;
    return l10n.mappingSummary(keptNew, mapped);
  }
}

/// 顶部汇总卡：将导入笔数 + 跳过行入口。
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.included,
    required this.total,
    required this.skipped,
    required this.onViewSkipped,
  });

  final int included;
  final int total;
  final int skipped;
  final VoidCallback onViewSkipped;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return VeriCard(
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              l10n.importPreviewSelectedOf(included, total),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          if (skipped > 0)
            ActionChip(
              avatar: Icon(
                Icons.error_outline,
                size: 16,
                color: veriSemantic(context, veriExpense),
              ),
              label: Text(l10n.importPreviewSkipped(skipped)),
              onPressed: onViewSkipped,
            ),
        ],
      ),
    );
  }
}

/// 可折叠的映射卡（导入账户 / 导入分类）。
class _MappingCard extends StatelessWidget {
  const _MappingCard({
    required this.title,
    required this.summary,
    required this.expanded,
    required this.onToggle,
    required this.rows,
  });

  final String title;
  final String summary;
  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return VeriCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            borderRadius: BorderRadius.circular(veriRadiusMd),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(13, 12, 10, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          summary,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurface.withValues(alpha: 0.55),
                              ),
                        ),
                      ],
                    ),
                  ),
                  Icon(expanded ? Icons.expand_less : Icons.expand_more),
                ],
              ),
            ),
          ),
          if (expanded) ...<Widget>[
            const Divider(height: 1),
            ...rows,
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

/// 映射区里的一行：来源名称 + 当前处理（新建 / 改名 / 映射到现有），可改名、可点开选择。
class _MappingRow extends StatelessWidget {
  const _MappingRow({
    required this.source,
    required this.decision,
    required this.keptNew,
    required this.onRename,
    required this.onTap,
    this.amountText,
  });

  final String source;
  final String decision;
  final bool keptNew;
  final VoidCallback onRename;
  final VoidCallback onTap;

  /// 可选：右侧展示的金额文案（如账户导入后的余额）。为空则不展示。
  final String? amountText;

  @override
  Widget build(BuildContext context) {
    final amount = amountText;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 8, 6, 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    source,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    decision,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                ],
              ),
            ),
            if (amount != null) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                amount,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              const SizedBox(width: 4),
            ],
            if (keptNew)
              IconButton(
                tooltip: AppLocalizations.of(context).mappingRenameTooltip,
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: onRename,
              ),
            const Icon(Icons.unfold_more, size: 18),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}

class _DecisionOption {
  const _DecisionOption({
    required this.id,
    required this.label,
    required this.leading,
    required this.selected,
  });

  final String id;
  final String label;
  final Widget leading;
  final bool selected;
}

/// 处理某个待新建账户/分类的选择弹窗：新建 或 映射到某个现有条目。
class _DecisionSheet extends StatelessWidget {
  const _DecisionSheet({
    required this.title,
    required this.keepNewLabel,
    required this.mapSectionLabel,
    required this.keepNewSelected,
    required this.options,
  });

  static const String keepNewValue = '__keep_new__';

  final String title;
  final String keepNewLabel;
  final String mapSectionLabel;
  final bool keepNewSelected;
  final List<_DecisionOption> options;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: Text(keepNewLabel),
              trailing: keepNewSelected
                  ? Icon(
                      Icons.check,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(context).pop(keepNewValue),
            ),
            if (options.isNotEmpty) ...<Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                child: Text(
                  mapSectionLabel,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ),
              for (final option in options)
                ListTile(
                  leading: option.leading,
                  title: Text(option.label),
                  trailing: option.selected
                      ? Icon(
                          Icons.check,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(context).pop(option.id),
                ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// 改名对话框。用 StatefulWidget 持有并在 [State.dispose]（路由完全移除、退出动画
/// 结束后才触发）里释放控制器，避免退出动画期间 TextField 用到已释放的控制器。
