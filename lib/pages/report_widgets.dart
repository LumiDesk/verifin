import 'package:flutter/material.dart';

import '../app/app_theme.dart';
import '../app/chart_painters.dart';
import '../app/common_widgets.dart';
import '../app/currency_math.dart';
import '../app/ledger_math.dart';
import '../app/models.dart';
import '../app/report_analysis.dart';
import '../app/veri_fin_scope.dart';
import '../l10n/app_localizations.dart';

enum _CategoryStatsRange { top5, all }

const String _categoryStatsOtherKey = '__category_stats_other__';

/// 一个分类环图分段。`key` 用聚合原始 key（分类 id）而不是显示对象，避免
/// 「已删除分类」占位或分类排序变化后选中项指向别的分类。
class _CategoryStatsSlice {
  const _CategoryStatsSlice({
    required this.key,
    required this.label,
    required this.amount,
    required this.percent,
    this.isOther = false,
  });

  final String key;
  final String label;
  final int amount;
  final double percent;
  final bool isOther;
}

List<_CategoryStatsSlice> _categoryStatsSlices({
  required List<ReportCategoryStat> stats,
  required int total,
  required _CategoryStatsRange range,
  required AppLocalizations l10n,
}) {
  if (total <= 0) {
    return const <_CategoryStatsSlice>[];
  }
  _CategoryStatsSlice sliceOf(ReportCategoryStat stat) => _CategoryStatsSlice(
    key: stat.categoryId,
    label: stat.category.label,
    amount: stat.amount,
    percent: stat.amount / total,
  );
  if (range == _CategoryStatsRange.all || stats.length <= 5) {
    return <_CategoryStatsSlice>[for (final stat in stats) sliceOf(stat)];
  }
  final otherAmount = stats
      .skip(5)
      .fold<int>(0, (sum, stat) => sum + stat.amount);
  return <_CategoryStatsSlice>[
    for (final stat in stats.take(5)) sliceOf(stat),
    if (otherAmount > 0)
      _CategoryStatsSlice(
        key: _categoryStatsOtherKey,
        label: l10n.othersLabel,
        amount: otherAmount,
        percent: otherAmount / total,
        isOther: true,
      ),
  ];
}

/// 分类构成卡：环图 + 前 5 / 全部切换 + 图例。
///
/// 取数复用 [reportCategoryStats]：按顶级分类归总、使用已到账退款冲减后的净额，
/// 不读取 `excludedFromBudget`——本卡与排行、收支摘要同属「实际支出」口径，
/// 预算执行卡才排除「不计入预算」的交易。
///
/// 看板月统计与账户报告共用。`entries` 必须是调用方已经按期间/筛选过滤好的
/// 流水；`currencyCode` 为空时沿用看板的无单位金额格式，非空时用
/// `formatUserMoney` 给账户报告补上本位币单位。
class CategoryCompositionCard extends StatefulWidget {
  const CategoryCompositionCard({
    super.key,
    required this.entries,
    required this.title,
    this.type = EntryType.expense,
    this.keyPrefix = 'category_stats',
    this.periodKey,
    this.currencyCode,
  });

  final List<LedgerEntry> entries;
  final String title;
  final EntryType type;

  /// 卡片内稳定 key 的前缀；同一屏只允许一个同前缀的卡。
  final String keyPrefix;

  /// 期间/筛选标识；变化时清空环图选中，避免中心留着上一期的分类。
  final Object? periodKey;

  /// 非空时金额带货币单位（账户报告）；为空时沿用看板的无单位格式。
  final String? currencyCode;

  @override
  State<CategoryCompositionCard> createState() =>
      _CategoryCompositionCardState();
}

class _CategoryCompositionCardState extends State<CategoryCompositionCard> {
  _CategoryStatsRange _range = _CategoryStatsRange.top5;
  String? _selectedKey;

  @override
  void didUpdateWidget(covariant CategoryCompositionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换期间/筛选后旧分类可能已不在结果里；清掉选中，避免中心显示上一期的选择。
    if (oldWidget.periodKey != widget.periodKey ||
        oldWidget.type != widget.type) {
      _selectedKey = null;
    }
  }

  String _formatAmount(int amount) {
    final code = widget.currencyCode;
    if (code != null) {
      return formatUserMoney(amount, code);
    }
    return widget.type == EntryType.income
        ? formatIncomeAmount(amount)
        : formatExpenseAmount(amount);
  }

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final stats = reportCategoryStats(
      widget.entries,
      controller.categories,
      widget.type,
    ).where((stat) => stat.amount > 0).toList(growable: false);
    final total = stats.fold<int>(0, (sum, stat) => sum + stat.amount);
    final canToggle = stats.length > 5;
    final range = canToggle ? _range : _CategoryStatsRange.top5;
    final slices = _categoryStatsSlices(
      stats: stats,
      total: total,
      range: range,
      l10n: l10n,
    );
    final rawSelectedIndex = _selectedKey == null
        ? -1
        : slices.indexWhere((slice) => slice.key == _selectedKey);
    final selectedIndex = rawSelectedIndex >= 0 ? rawSelectedIndex : null;
    final selected = selectedIndex == null ? null : slices[selectedIndex];
    final palette = veriChartPalette(context);
    final neutral = theme.colorScheme.onSurface.withValues(alpha: 0.45);
    final segmentColors = <Color>[
      for (var i = 0; i < slices.length; i++)
        slices[i].isOther ? neutral : palette[i % palette.length],
    ];
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.56);
    final prefix = widget.keyPrefix;

    return VeriCard(
      key: Key('${prefix}_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionTitle(
            title: widget.title,
            trailingWidget: canToggle
                ? VeriSegmentedControl<_CategoryStatsRange>(
                    compact: true,
                    values: const <_CategoryStatsRange>[
                      _CategoryStatsRange.top5,
                      _CategoryStatsRange.all,
                    ],
                    selected: range,
                    semanticLabel: l10n.categoryStatsModeLabel,
                    labelOf: (value) => value == _CategoryStatsRange.top5
                        ? l10n.categoryStatsModeTop5
                        : l10n.categoryStatsModeAll,
                    keyOf: (value) => value == range
                        ? Key('${prefix}_range_${value.name}')
                        : null,
                    onChanged: (value) => setState(() {
                      _range = value;
                      _selectedKey = null;
                    }),
                  )
                : null,
          ),
          const SizedBox(height: 12),
          if (isZeroAmount(total))
            EmptyState(
              icon: Icons.donut_small_outlined,
              title: l10n.noDimData(widget.type.label(l10n)),
              description: l10n.noDimDesc(widget.type.label(l10n)),
            )
          else ...<Widget>[
            Center(
              child: SizedBox(
                width: 156,
                height: 156,
                child: VeriDonutChart(
                  segments: <VeriDonutSegment>[
                    for (var i = 0; i < slices.length; i++)
                      VeriDonutSegment(
                        label: slices[i].label,
                        value: slices[i].amount.toDouble(),
                        color: segmentColors[i],
                      ),
                  ],
                  selectedIndex: selectedIndex,
                  onSelected: (index) => setState(() {
                    _selectedKey = index == null ? null : slices[index].key;
                  }),
                  onCenterTap: () => setState(() => _selectedKey = null),
                  ringWidth: 30,
                  showPercentTitles: true,
                  semanticsLabel: widget.title,
                  center: SizedBox(
                    width: 88,
                    height: 88,
                    child: Center(
                      child: selected == null
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  widget.type.label(l10n),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: muted,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _formatAmount(total),
                                  key: Key('${prefix}_center_total'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  selected.label,
                                  key: Key('${prefix}_center_label'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: muted,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _formatAmount(selected.amount),
                                  key: Key('${prefix}_center_amount'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '${(selected.percent * 100).toStringAsFixed(1)}%',
                                  key: Key('${prefix}_center_percent'),
                                  maxLines: 1,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: muted,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < slices.length; i++)
              _CategoryStatsLegendRow(
                color: segmentColors[i],
                label: slices[i].label,
                amountText: _formatAmount(slices[i].amount),
              ),
          ],
        ],
      ),
    );
  }
}

/// 分类统计图例的一行：色点 + 名称 + 金额。
class _CategoryStatsLegendRow extends StatelessWidget {
  const _CategoryStatsLegendRow({
    required this.color,
    required this.label,
    required this.amountText,
  });

  final Color color;
  final String label;
  final String amountText;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            // 紧约束占满右侧槽位，textAlign:end 才会把数字推到卡片内容右缘；
            // 只用宽松 Flexible 时 Text 会缩回自身宽度，数字停在行中间。
            fit: FlexFit.tight,
            child: Text(
              amountText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
