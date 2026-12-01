import 'package:flutter/material.dart';

import '../app/entry_sheets.dart';
import '../app/models.dart';
import '../l10n/app_localizations.dart';
import 'sheets.dart';

/// 筛选「全部」哨兵：与真实分类/标签 id 区分，调用方映射回 null。
const String entryFilterAll = '__entry_filter_all__';

/// 分类筛选：底部层级选择器 + 「全部分类」。
///
/// 返回具体分类 id，或 [entryFilterAll] 表示清空；取消返回 null。
/// 调用方在 await 之后要自行 `mounted` 守卫。
Future<String?> pickEntryCategoryFilter(
  BuildContext context, {
  required List<Category> categories,
  required String? selectedId,
}) async {
  final l10n = AppLocalizations.of(context);
  final selected = await showCategoryPickerSheet(
    context,
    categories: categories,
    selectedId: selectedId ?? categoryPickerAll,
    title: l10n.filterCategoryTitle,
    allLabel: l10n.categoryAll,
  );
  if (selected == null) {
    return null;
  }
  return selected == categoryPickerAll ? entryFilterAll : selected;
}

/// 标签筛选：只列本账本已有标签 + 「全部标签」。
///
/// 账户报告只支持具体标签（不带「无标签 / 有标签」快捷项），因为「查看更多」
/// 需要把选择原样传给交易明细；快捷项留在交易明细页自己的筛选里。
Future<String?> pickEntryTagFilter(
  BuildContext context, {
  required List<Tag> tags,
  required String? selectedId,
}) async {
  final l10n = AppLocalizations.of(context);
  final labels = <String, String>{for (final tag in tags) tag.id: tag.label};
  return showOptionSheet<String>(
    context: context,
    title: l10n.filterTagTitle,
    values: <String>[entryFilterAll, for (final tag in tags) tag.id],
    selected: selectedId ?? entryFilterAll,
    labelOf: (value) =>
        value == entryFilterAll ? l10n.allTags : labels[value] ?? l10n.tagLabel,
  );
}
