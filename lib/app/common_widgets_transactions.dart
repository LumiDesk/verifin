part of 'common_widgets.dart';

// 交易展示域：交易行、日期分组、交易列表卡。

class TransactionTile extends StatelessWidget {
  const TransactionTile(
    this.entry, {
    super.key,
    required this.accounts,
    required this.categories,
    this.tags = const <Tag>[],
    this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.selected = false,
    this.showDate = false,
    this.baseCurrencyCode,
    this.runningBalance,
    this.moneyDisplay,
    this.categoryIndex,
    this.tagLabels,
  });

  final LedgerEntry entry;
  final List<Account> accounts;
  final List<Category> categories;

  /// 列表批量渲染时由父级构建一次的分类索引；单行使用时为 null，回退到
  /// [categories] 的线性查找。避免每行都重建整张 `id → Category` 表。
  final Map<String, Category>? categoryIndex;

  /// 同上，`tagId → label` 的批量索引。
  final Map<String, String>? tagLabels;

  /// 用于把 [LedgerEntry.tagIds] 解析成标签名在副行展示；为空则不显示标签。
  final List<Tag> tags;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// 多选模式：行首展示勾选圈，命中项高亮。
  final bool selectionMode;
  final bool selected;

  /// 副行时间是否按「今天只给时间、其余带日期」智能展示（[formatEntryStamp]）。
  /// 仅平铺、无日期分组头的列表（如首页「最近交易」）需要开；带分组头的列表
  /// 日期已在头部，保持关（默认）。
  final bool showDate;
  final String? baseCurrencyCode;
  final MoneyCodeDisplay? moneyDisplay;

  /// 该账户在这笔交易之后的余额（调用方按偏好决定是否传入）；为 null 时不显示。
  final int? runningBalance;

  /// 把 [LedgerEntry.tagIds] 按顺序解析成标签名（跳过找不到的）。
  List<String> _resolvedTagLabels() {
    if (entry.tagIds.isEmpty) {
      return const <String>[];
    }
    final byId =
        tagLabels ??
        (tags.isEmpty
            ? const <String, String>{}
            : <String, String>{for (final tag in tags) tag.id: tag.label});
    return entry.tagIds
        .map((id) => byId[id])
        .whereType<String>()
        .toList(growable: false);
  }

  /// 标签副行文案：最多展示前 2 个标签名（`#出差 #报销`），更多的收成 `+N`。
  /// 备注太长时整段会被 [TextOverflow.ellipsis] 截断，避免撑爆一行。
  static String _tagSuffix(List<String> labels) {
    const maxShown = 2;
    final shown = labels.take(maxShown).map((label) => '#$label').join(' ');
    final extra = labels.length - maxShown;
    return extra > 0 ? '$shown +$extra' : shown;
  }

  @override
  Widget build(BuildContext context) {
    final category =
        categoryIndex?[entry.categoryId] ??
        categoryById(entry.categoryId, categories);
    final noneLabel = AppLocalizations.of(context).noAccountLabel;
    final amountColor = colorForType(context, entry.type);
    final display = moneyDisplay ?? activeMoneyCodeDisplay;
    final amountText = switch (entry.type) {
      EntryType.expense => formatSignedMoney(
        -entry.amount,
        entry.currencyCode,
        display: display,
      ),
      EntryType.income || EntryType.refund => formatSignedMoney(
        entry.amount,
        entry.currencyCode,
        display: display,
      ),
      EntryType.transfer => formatMoney(
        entry.amount,
        entry.currencyCode,
        display: display,
      ),
    };
    // 空 accountId / null toAccountId 表示「无账户」，不能用 accountById（会误回退首个账户）。
    final fromName = accountDisplayName(accounts, entry.accountId, noneLabel);
    final accountLabel = entry.type == EntryType.transfer
        ? '$fromName → ${accountDisplayName(accounts, entry.toAccountId ?? '', noneLabel)}'
        : fromName;
    final fromAccount = _accountByExactId(accounts, entry.accountId);
    final toAccount = _accountByExactId(accounts, entry.toAccountId ?? '');
    final accountAmountText = entry.type == EntryType.transfer
        ? switch ((fromAccount, toAccount)) {
            (final from?, final to?)
                when entry.accountAmount != null &&
                    entry.toAccountAmount != null &&
                    // 同币种转账两端单位相同，整条换算副行都是重复信息
                    // （与下面非转账分支的 currencyCode 守卫同一口径）。
                    from.currencyCode != to.currencyCode =>
              '${formatMoney(entry.accountAmount!, from.currencyCode, display: preferredMoneyCodeDisplay)} → ${formatMoney(entry.toAccountAmount!, to.currencyCode, display: preferredMoneyCodeDisplay)}',
            _ => null,
          }
        : fromAccount != null &&
              entry.accountAmount != null &&
              fromAccount.currencyCode != entry.currencyCode
        ? formatMoney(
            entry.accountAmount!,
            fromAccount.currencyCode,
            display: preferredMoneyCodeDisplay,
          )
        : null;
    final baseAmountText =
        entry.type != EntryType.transfer &&
            baseCurrencyCode != null &&
            baseCurrencyCode != entry.currencyCode &&
            baseCurrencyCode != fromAccount?.currencyCode
        ? formatMoney(
            entry.baseAmount,
            baseCurrencyCode!,
            display: preferredMoneyCodeDisplay,
          )
        : null;
    final conversionText = <String>[
      ?accountAmountText,
      ?baseAmountText,
    ].join(' · ');
    // 分类层级：父级链（由近及远反转成「祖 · 父」）作淡色前缀，末级加粗单独渲染。
    // 无父（顶级 / 转账 / 悬空占位）时 ancestors 为空、不加前缀。
    final index = categoryIndex;
    final parentPrefix =
        (index == null
                ? ancestorIds(categories, entry.categoryId)
                : ancestorIdsFrom(index, entry.categoryId))
            .reversed
            .map(
              (id) => index?[id]?.label ?? categoryById(id, categories).label,
            )
            .join(' · ');
    // 副行时间：平铺列表（showDate）按今天/今年/往年智能展示，否则只给时分。
    final stamp = showDate
        ? formatEntryStamp(entry.occurredAt)
        : formatTime(entry.occurredAt);
    final resolvedTagLabels = _resolvedTagLabels();
    final runningBalanceText = runningBalance == null || fromAccount == null
        ? null
        : AppLocalizations.of(context).runningBalancePrefix(
            formatMoney(
              runningBalance!,
              fromAccount.currencyCode,
              display: display,
            ),
          );
    final subStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62),
    );

    return Material(
      color: selected
          ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.08)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(veriRadiusSm),
      child: InkWell(
        onTap: onTap,
        // 长按进入多选由下面的包装发触感；关掉 Material 自带的长按震动，
        // 否则「关闭触感反馈」后长按仍会震（它绕过应用内的统一闸门）。
        enableFeedback: false,
        onLongPress: onLongPress == null
            ? null
            : () {
                VeriHaptics.tap();
                onLongPress!();
              },
        borderRadius: BorderRadius.circular(veriRadiusSm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Row(
            children: <Widget>[
              if (selectionMode) ...<Widget>[
                Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 20,
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.3),
                ),
                const SizedBox(width: 10),
              ],
              CategoryIconBox(
                iconCode: category.iconCode,
                color: amountColor,
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        if (parentPrefix.isNotEmpty) ...<Widget>[
                          Flexible(
                            flex: 3,
                            child: Text(
                              parentPrefix,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          Text(
                            ' · ',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                        Flexible(
                          flex: 7,
                          child: Text(
                            category.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        // 与交易列表的报销筛选同一口径、互斥：还等着钱回来的显示
                        // 「待报销」，钱已经到账的显示「已到账」。
                        if (entry.reimbursable &&
                            !isZeroCurrencyAmount(
                              entry.netBaseAmount,
                              baseCurrencyCode ?? entry.currencyCode,
                            ))
                          _EntryBadge(
                            text: AppLocalizations.of(
                              context,
                            ).badgeReimbursable,
                            color: Theme.of(context).colorScheme.primary,
                          )
                        else if (entry.refundedAmount > 0)
                          _EntryBadge(
                            text: AppLocalizations.of(context).badgeRefunded,
                            color: veriSemantic(context, veriIncome),
                          ),
                        // 与报销徽标不同，这个标记与报销状态互不影响，可以同时出现。
                        // 用中性色：它是用户主动做的分类，不是需要关注的异常状态。
                        if (entry.type == EntryType.expense &&
                            entry.excludedFromBudget)
                          _EntryBadge(
                            text: AppLocalizations.of(
                              context,
                            ).excludedFromBudget,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: <Widget>[
                        // 大字号 + 窄屏时日期/时间本身也可能超出行宽；用 Flexible
                        // 让副行整体省略，而不是把右侧金额挤出屏幕。
                        Flexible(
                          child: Text(
                            stamp,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: subStyle,
                          ),
                        ),
                        if (entry.note.isNotEmpty) ...<Widget>[
                          Text(' · ', style: subStyle),
                          Flexible(
                            child: Text(
                              notePreview(entry.note),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: subStyle,
                            ),
                          ),
                        ],
                        if (runningBalanceText != null)
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                runningBalanceText,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: subStyle?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        if (resolvedTagLabels.isNotEmpty)
                          Flexible(
                            child: Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                _tagSuffix(resolvedTagLabels),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: subStyle?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: 0.7),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    amountText,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: amountColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.14),
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      accountLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.46),
                      ),
                    ),
                  ),
                  if (conversionText.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      conversionText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.42),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 交易行上的小徽标（待报销 / 已退款）。
class _EntryBadge extends StatelessWidget {
  const _EntryBadge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// 同一天的交易分组（按日期倒序展示交易列表时用）。
class DateEntryGroup {
  const DateEntryGroup({required this.date, required this.entries});

  final DateTime date;
  final List<LedgerEntry> entries;
}

/// 把交易按「occurredAt 的日期」分组，日期从新到旧。
List<DateEntryGroup> groupEntriesByDate(List<LedgerEntry> entries) {
  final groups = <DateTime, List<LedgerEntry>>{};
  for (final entry in entries) {
    final date = DateTime(
      entry.occurredAt.year,
      entry.occurredAt.month,
      entry.occurredAt.day,
    );
    groups.putIfAbsent(date, () => <LedgerEntry>[]).add(entry);
  }
  return groups.entries
      .map((entry) => DateEntryGroup(date: entry.key, entries: entry.value))
      .toList()
    ..sort((a, b) => b.date.compareTo(a.date));
}

/// 记录日期的统一展示：本年只给「几月几日」，非本年补全年份。
///
/// 交易列表分组头、交易详情、记账页的日期字段，以及退款、周期规则等所有展示
/// 「某条记录的日期」的地方都走这里——同一笔交易不该在列表里没有年份、在详情里
/// 又有（或反过来）。带期间上下文的日期标签（图表横轴、首页/看板的日标签、
/// 筛选栏的期间名）不适用，它们由所在期间说明年份。
String recordDateLabel(AppLocalizations l10n, DateTime date, {DateTime? now}) {
  final current = now ?? DateTime.now();
  return date.year == current.year
      ? l10n.dateMonthDay(date)
      : l10n.dateYearMonthDay(date);
}

/// 相对今天的日期说明（今天 / 昨天，其余为空）。
String relativeDay(AppLocalizations l10n, DateTime date) {
  final diff = calendarDaysBetween(date, DateTime.now());
  if (diff == 0) {
    return l10n.todayLabel;
  }
  if (diff == 1) {
    return l10n.yesterdayLabel;
  }
  return '';
}

/// 交易列表的日期分组小标题（日期 + 今天/昨天 + 当日合计）。
class DateGroupHeader extends StatelessWidget {
  const DateGroupHeader({
    super.key,
    required this.date,
    required this.entries,
    this.baseCurrencyCode,
  });

  final DateTime date;
  final List<LedgerEntry> entries;
  final String? baseCurrencyCode;

  @override
  Widget build(BuildContext context) {
    final dayTotal = entries.fold<int>(
      0,
      (sum, entry) => sum + signedAmount(entry),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '${recordDateLabel(AppLocalizations.of(context), date)}  ${relativeDay(AppLocalizations.of(context), date)}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.42),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            baseCurrencyCode == null
                ? formatSignedAmount(dayTotal)
                : formatSignedUserMoney(dayTotal, baseCurrencyCode!),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.35),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class TransactionListCard extends StatelessWidget {
  const TransactionListCard({
    super.key,
    required this.entries,
    required this.accounts,
    required this.categories,
    this.tags = const <Tag>[],
    this.onEntryTap,
    this.onEntryLongPress,
    this.selectionMode = false,
    this.selectedIds = const <String>{},
    this.showDate = false,
    this.baseCurrencyCode,
    this.balanceAfterEntry,
    this.moneyDisplay,
  });

  final List<LedgerEntry> entries;
  final List<Account> accounts;
  final List<Category> categories;

  /// 透传给 [TransactionTile] 解析标签名；为空则不显示标签。
  final List<Tag> tags;
  final ValueChanged<LedgerEntry>? onEntryTap;
  final ValueChanged<LedgerEntry>? onEntryLongPress;
  final bool selectionMode;
  final Set<String> selectedIds;

  /// 行内是否显示日期（[TransactionTile.showDate]）。没有日期分组头的平铺列表
  /// 需要开启，否则同一张卡里的交易看不出各自是哪一天。
  final bool showDate;
  final String? baseCurrencyCode;

  /// 交易 id → 该账户在这笔之后的余额；为 null 时行内不显示逐笔结余。
  final Map<String, int>? balanceAfterEntry;
  final MoneyCodeDisplay? moneyDisplay;

  @override
  Widget build(BuildContext context) {
    // 分类/标签只在卡片层建一次：账单可能有几千行，逐行建 Map 会把
    // 列表重建成本放大到 O(行数 × 分类数)。
    final categoryIndex = <String, Category>{
      for (final category in categories) category.id: category,
    };
    final tagLabels = <String, String>{
      for (final tag in tags) tag.id: tag.label,
    };
    return VeriCard(
      child: Column(
        children: <Widget>[
          for (final item in entries.indexed) ...<Widget>[
            TransactionTile(
              item.$2,
              accounts: accounts,
              categories: categories,
              tags: tags,
              selectionMode: selectionMode,
              selected: selectedIds.contains(item.$2.id),
              showDate: showDate,
              baseCurrencyCode: baseCurrencyCode,
              runningBalance: balanceAfterEntry?[item.$2.id],
              moneyDisplay: moneyDisplay,
              categoryIndex: categoryIndex,
              tagLabels: tagLabels,
              onTap: onEntryTap == null ? null : () => onEntryTap!(item.$2),
              onLongPress: onEntryLongPress == null
                  ? null
                  : () => onEntryLongPress!(item.$2),
            ),
            if (item.$1 != entries.length - 1)
              Divider(
                indent: 19,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.06),
              ),
          ],
        ],
      ),
    );
  }
}

/// 交易列表的**逐行懒加载 Sliver 版本**：外观与 [TransactionListCard] 完全一致
/// （同一张实色圆角卡 + 行间分割线），但行由 `SliverList.builder` 按需构建，
/// 不再把整段列表塞进一个 `Column`。超长平铺列表（筛选/搜索后不分组）用它，
/// 避免滑动到底部时把已翻过的上千行全部实例化。
class TransactionListSliver extends StatelessWidget {
  const TransactionListSliver({
    super.key,
    required this.entries,
    required this.accounts,
    required this.categories,
    this.tags = const <Tag>[],
    this.onEntryTap,
    this.onEntryLongPress,
    this.selectionMode = false,
    this.selectedIds = const <String>{},
    this.showDate = false,
    this.baseCurrencyCode,
    this.balanceAfterEntry,
    this.moneyDisplay,
  });

  final List<LedgerEntry> entries;
  final List<Account> accounts;
  final List<Category> categories;
  final List<Tag> tags;
  final ValueChanged<LedgerEntry>? onEntryTap;
  final ValueChanged<LedgerEntry>? onEntryLongPress;
  final bool selectionMode;
  final Set<String> selectedIds;
  final bool showDate;
  final String? baseCurrencyCode;
  final Map<String, int>? balanceAfterEntry;
  final MoneyCodeDisplay? moneyDisplay;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final categoryIndex = <String, Category>{
      for (final category in categories) category.id: category,
    };
    final tagLabels = <String, String>{
      for (final tag in tags) tag.id: tag.label,
    };
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: veriContentSurfaceColor(Theme.of(context).brightness),
        borderRadius: BorderRadius.circular(veriCardRadius),
        border: Border.all(
          color: (isDark ? Colors.white : veriInk).withValues(alpha: 0.045),
        ),
      ),
      sliver: SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        sliver: SliverList.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TransactionTile(
                  entry,
                  accounts: accounts,
                  categories: categories,
                  tags: tags,
                  selectionMode: selectionMode,
                  selected: selectedIds.contains(entry.id),
                  showDate: showDate,
                  baseCurrencyCode: baseCurrencyCode,
                  runningBalance: balanceAfterEntry?[entry.id],
                  moneyDisplay: moneyDisplay,
                  categoryIndex: categoryIndex,
                  tagLabels: tagLabels,
                  onTap: onEntryTap == null ? null : () => onEntryTap!(entry),
                  onLongPress: onEntryLongPress == null
                      ? null
                      : () => onEntryLongPress!(entry),
                ),
                if (index != entries.length - 1)
                  Divider(
                    indent: 19,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.06),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Account? _accountByExactId(List<Account> accounts, String id) {
  for (final account in accounts) {
    if (account.id == id) return account;
  }
  return null;
}
