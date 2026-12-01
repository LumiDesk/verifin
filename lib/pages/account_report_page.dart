import 'dart:math' as math;

import 'package:anchored_menu/anchored_menu.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../app/amount_format.dart' as amount_format;
import '../app/app_theme.dart';
import '../app/category_tree.dart';
import '../app/chart_painters.dart';
import '../app/common_widgets.dart';
import '../app/currency_math.dart';
import '../app/ledger_math.dart';
import '../app/models.dart';
import '../app/money.dart';
import '../app/report_analysis.dart';
import '../app/series_math.dart';
import '../app/veri_fin_controller.dart';
import '../app/veri_fin_scope.dart';
import '../l10n/app_localizations.dart';
import 'entry_filter_pickers.dart';
import 'report_widgets.dart';
import 'transaction_filter_widgets.dart';
import 'transactions_pages.dart';

/// 账户报告：期间 + 筛选驱动的余额、收支、图表与最近交易。
///
/// 余额组（当前/期初/期末/趋势）按账户币种；收支组（收入/支出/结余/图表/
/// 分类构成）按账本本位币。分类/标签筛选只作用于收支组与最近交易，不重算余额。
class AccountReportPage extends StatefulWidget {
  const AccountReportPage({super.key, required this.account});

  final Account account;

  @override
  State<AccountReportPage> createState() => _AccountReportPageState();
}

class _AccountReportPageState extends State<AccountReportPage> {
  TransactionTimeFilter _timeFilter = TransactionTimeFilter.month;
  DateTime _periodAnchor = DateTime.now();
  String? _selectedCategoryId;
  String? _selectedTagId;

  _AccountReportData? _derived;
  List<Object?>? _signature;

  @override
  Widget build(BuildContext context) {
    final controller = VeriFinScope.of(context);
    _ensureDerived(controller, context);
    final data = _derived!;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      body: SafeArea(
        child: VeriPage(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: <Widget>[
              VeriHeader(
                title: l10n.accountReportTitle,
                subtitle: data.account.name,
                showBack: true,
              ),
              const SizedBox(height: 8),
              _buildPeriodBar(context),
              const SizedBox(height: 10),
              _buildFilters(context, controller, data),
              const SizedBox(height: 10),
              if (data.isEmptyAccount) ...<Widget>[
                _buildBalanceCard(context, data),
                const SizedBox(height: 10),
                VeriCard(
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: l10n.noEntriesTitle,
                    description: l10n.accountNoEntriesDesc,
                  ),
                ),
              ] else ...<Widget>[
                _buildBalanceCard(context, data),
                const SizedBox(height: 10),
                _buildBalanceTrendCard(context, data),
                const SizedBox(height: 10),
                _buildFlowCard(context, data),
                if (data.hasFlow) ...<Widget>[
                  const SizedBox(height: 10),
                  _buildFlowChartCard(context, data),
                ],
                if (data.showCategoryCard) ...<Widget>[
                  const SizedBox(height: 10),
                  CategoryCompositionCard(
                    entries: data.flowEntries,
                    title: l10n.accountReportCategoryTitle,
                    keyPrefix: 'account_category_stats',
                    periodKey: data.periodKey,
                    currencyCode: controller.activeBook.baseCurrencyCode,
                  ),
                ],
                const SizedBox(height: 10),
                _buildRecentCard(context, controller, data),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPeriodBar(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AnchoredMenuChoice<TransactionTimeFilter>(
      key: const Key('account_report_period_filter'),
      values: TransactionTimeFilter.values,
      selected: _timeFilter,
      idOf: (value) => 'account_report_time_${value.name}',
      labelOf: (value) => value.label(l10n),
      onSelected: (value) {
        setState(() {
          _timeFilter = value;
          _periodAnchor = DateTime.now();
        });
      },
      semanticLabel: l10n.filterTimeTitle,
      builder: (context, openMenu, menuOpen) => TransactionPeriodBar(
        label: transactionPeriodLabel(_timeFilter, _periodAnchor, l10n),
        showNavigation: _timeFilter != TransactionTimeFilter.all,
        onPrevious: () => setState(() {
          _periodAnchor = shiftTransactionPeriodAnchor(
            _timeFilter,
            _periodAnchor,
            -1,
          );
        }),
        onNext: transactionPeriodCanStepForward(_timeFilter, _periodAnchor)
            ? () => setState(() {
                _periodAnchor = shiftTransactionPeriodAnchor(
                  _timeFilter,
                  _periodAnchor,
                  1,
                );
              })
            : null,
        onTap: openMenu,
      ),
    );
  }

  Widget _buildFilters(
    BuildContext context,
    VeriFinController controller,
    _AccountReportData data,
  ) {
    final l10n = AppLocalizations.of(context);
    final category = _selectedCategoryId == null
        ? null
        : controller.categoryById(_selectedCategoryId!);
    final tag = _selectedTagId == null
        ? null
        : controller.tagById(_selectedTagId!);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        FilterPill(
          key: const Key('account_report_category_filter'),
          label: category?.label ?? l10n.categoryAll,
          icon: Icons.category_outlined,
          onTap: () => _pickCategory(controller),
        ),
        if (controller.tags.isNotEmpty)
          FilterPill(
            key: const Key('account_report_tag_filter'),
            label: tag?.label ?? l10n.allTags,
            icon: _selectedTagId == null ? Icons.label_outline : Icons.label,
            onTap: () => _pickTag(controller),
          ),
        if (data.hasFilter)
          FilterPill(
            key: const Key('account_report_clear_filters'),
            label: l10n.clearFilters,
            icon: Icons.filter_alt_off_outlined,
            showChevron: false,
            onTap: _clearFilters,
          ),
      ],
    );
  }

  Widget _buildBalanceCard(BuildContext context, _AccountReportData data) {
    final l10n = AppLocalizations.of(context);
    final account = data.account;
    final code = account.currencyCode;
    final base = VeriFinScope.of(context).activeBook.baseCurrencyCode;
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.56);
    final netChange =
        data.balanceSeries.closingBalance - data.balanceSeries.openingBalance;
    final notes = <String>[
      if (code != base) l10n.accountReportBalanceInCurrency(code),
      l10n.accountReportBalanceChangeNote,
    ].join(' · ');

    return VeriCard(
      key: const Key('account_report_balance_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionTitle(
            title: l10n.accountReportBalanceTitle,
            trailing: _periodLabel(l10n),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.currentBalance,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: muted),
          ),
          const SizedBox(height: 4),
          Text(
            formatUserMoney(data.currentBalance, code),
            key: const Key('account_report_current_balance'),
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              color: data.currentBalance < 0
                  ? veriSemantic(context, veriExpense)
                  : Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SummaryMetric(
                key: const Key('account_report_opening_balance'),
                label: l10n.accountReportOpeningBalance,
                value: formatUserMoney(data.balanceSeries.openingBalance, code),
                color: Theme.of(context).colorScheme.onSurface,
              ),
              SummaryMetric(
                key: const Key('account_report_closing_balance'),
                label: l10n.accountReportClosingBalance,
                value: formatUserMoney(data.balanceSeries.closingBalance, code),
                color: Theme.of(context).colorScheme.onSurface,
              ),
              SummaryMetric(
                key: const Key('account_report_net_change'),
                label: l10n.accountReportNetChange,
                value: formatSignedUserMoney(netChange, code),
                color: isZeroAmount(netChange)
                    ? muted
                    : netChange > 0
                    ? veriSemantic(context, veriIncome)
                    : veriSemantic(context, veriExpense),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            notes,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: muted),
          ),
          if (data.hasFilter) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              l10n.accountReportBalanceFilterNote,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.72),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBalanceTrendCard(BuildContext context, _AccountReportData data) {
    final l10n = AppLocalizations.of(context);
    final account = data.account;
    final monthly = data.monthlyBalance;
    final values = data.balanceSeries.values;
    return VeriCard(
      key: const Key('account_report_balance_trend'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionTitle(title: l10n.balanceTrend, trailing: _periodLabel(l10n)),
          const SizedBox(height: 16),
          SizedBox(
            height: 180,
            child: InteractiveTrendChart(
              color: veriSemantic(context, veriBlue),
              values: data.balanceValues,
              xLabels: data.balanceLabels,
              yLabels: balanceAxisLabels(
                values,
                l10n,
                currencyCode: account.currencyCode,
              ),
              labelColor: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.50),
              tooltipOf: (index) {
                final end = data.balanceSeries.bucketEnds[index];
                return ChartTooltip(
                  title: monthly ? l10n.yearMonth(end) : l10n.dateMonthDay(end),
                  lines: <ChartTooltipLine>[
                    ChartTooltipLine(
                      text: l10n.balanceAmount(
                        formatUserMoney(values[index], account.currencyCode),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowCard(BuildContext context, _AccountReportData data) {
    final l10n = AppLocalizations.of(context);
    final controller = VeriFinScope.of(context);
    final base = controller.activeBook.baseCurrencyCode;
    final code = data.account.currencyCode;
    final summary = data.summary;
    final muted = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.56);
    final caption = <String>[
      l10n.accountReportFlowCount(summary.entryCount),
      if (data.dailyAverage != null)
        '${l10n.accountReportAverageDailyExpense} ${formatUserMoney(data.dailyAverage!, base)}',
      if (data.largestExpense != null)
        '${l10n.accountReportLargestExpense} ${formatUserMoney(data.largestExpense!, base)}',
      if (code != base) l10n.accountReportFlowInCurrency(base),
    ].join(' · ');

    return VeriCard(
      key: const Key('account_report_flow_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SectionTitle(
            title: l10n.accountReportFlowTitle,
            trailing: _periodLabel(l10n),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SummaryMetric(
                key: const Key('account_report_income'),
                label: l10n.entryTypeIncome,
                value: formatUserMoney(summary.income, base),
                color: isZeroAmount(summary.income)
                    ? muted
                    : veriSemantic(context, veriIncome),
                detail: l10n.entriesCount(summary.incomeCount),
              ),
              SummaryMetric(
                key: const Key('account_report_expense'),
                label: l10n.entryTypeExpense,
                value: formatUserMoney(summary.expense, base),
                color: isZeroAmount(summary.expense)
                    ? muted
                    : veriSemantic(context, veriExpense),
                detail: l10n.entriesCount(summary.expenseCount),
              ),
              SummaryMetric(
                key: const Key('account_report_net'),
                label: l10n.netLabel,
                value: formatSignedUserMoney(summary.net, base),
                color: isZeroAmount(summary.net)
                    ? Theme.of(context).colorScheme.onSurface
                    : summary.net > 0
                    ? veriSemantic(context, veriIncome)
                    : veriSemantic(context, veriExpense),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            caption,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: muted),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowChartCard(BuildContext context, _AccountReportData data) {
    final l10n = AppLocalizations.of(context);
    final base = VeriFinScope.of(context).activeBook.baseCurrencyCode;
    final income = data.incomeTrend;
    final expense = data.expenseTrend;
    final incomeValues = income.values;
    final expenseValues = expense.values;
    final maxValue = math.max(
      incomeValues.fold<int>(0, math.max),
      expenseValues.fold<int>(0, math.max),
    );
    final incomeColor = veriSemantic(context, veriIncome);
    final expenseColor = veriSemantic(context, veriExpense);

    return VeriCard(
      key: const Key('account_report_flow_chart'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.accountReportFlowChartTitle,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _ReportLegendDot(color: incomeColor, label: l10n.entryTypeIncome),
              const SizedBox(width: 10),
              _ReportLegendDot(
                color: expenseColor,
                label: l10n.entryTypeExpense,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 156,
            child: InteractiveBarChart(
              series: <VeriBarSeries>[
                VeriBarSeries(
                  values: incomeValues
                      .map((value) => value.toDouble())
                      .toList(growable: false),
                  color: incomeColor,
                ),
                VeriBarSeries(
                  values: expenseValues
                      .map((value) => value.toDouble())
                      .toList(growable: false),
                  color: expenseColor,
                ),
              ],
              xLabels: data.flowLabels,
              yLabels: reportAxisLabels(maxValue),
              labelColor: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.50),
              semanticsLabel: l10n.accountReportFlowChartTitle,
              tooltipOf: (index) {
                final point = income.points[index];
                final title =
                    income.granularity == ReportTrendGranularity.monthly
                    ? l10n.yearMonth(point.date)
                    : l10n.dateMonthDay(point.date);
                return ChartTooltip(
                  title: title,
                  lines: <ChartTooltipLine>[
                    ChartTooltipLine(
                      text:
                          '${l10n.entryTypeIncome} '
                          '${formatUserMoney(incomeValues[index], base)}',
                    ),
                    ChartTooltipLine(
                      text:
                          '${l10n.entryTypeExpense} '
                          '${formatUserMoney(expenseValues[index], base)}',
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentCard(
    BuildContext context,
    VeriFinController controller,
    _AccountReportData data,
  ) {
    final l10n = AppLocalizations.of(context);
    final entries = data.recentEntries;
    final emptyTitle = data.hasFilter ? l10n.noMatchTitle : l10n.noEntriesTitle;
    final emptyDescription = data.hasFilter
        ? l10n.accountReportNoMatchDesc
        : l10n.accountReportNoEntriesInPeriod;

    return VeriCard(
      key: const Key('account_report_recent_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (entries.isEmpty)
            SectionTitle(title: l10n.panelRecentLabel)
          else
            SectionHeaderAction(
              key: const Key('account_report_view_all'),
              title: l10n.panelRecentLabel,
              trailing: l10n.viewMore,
              onTap: () => _openAllEntries(data),
            ),
          const SizedBox(height: 6),
          if (entries.isEmpty)
            EmptyState(
              icon: Icons.receipt_long_outlined,
              title: emptyTitle,
              description: emptyDescription,
            )
          else
            ...entries.map(
              (entry) => TransactionTile(
                entry,
                accounts: controller.accounts,
                categories: controller.categories,
                tags: controller.tags,
                showDate: true,
                baseCurrencyCode: controller.activeBook.baseCurrencyCode,
                onTap: () => openEntryDetail(context, entry),
              ),
            ),
        ],
      ),
    );
  }

  String _periodLabel(AppLocalizations l10n) {
    return transactionPeriodLabel(_timeFilter, _periodAnchor, l10n);
  }

  Future<void> _pickCategory(VeriFinController controller) async {
    final selected = await pickEntryCategoryFilter(
      context,
      categories: controller.categories,
      selectedId: _selectedCategoryId,
    );
    if (!mounted || selected == null) {
      return;
    }
    setState(() {
      _selectedCategoryId = selected == entryFilterAll ? null : selected;
    });
  }

  Future<void> _pickTag(VeriFinController controller) async {
    final selected = await pickEntryTagFilter(
      context,
      tags: controller.tags,
      selectedId: _selectedTagId,
    );
    if (!mounted || selected == null) {
      return;
    }
    setState(() {
      _selectedTagId = selected == entryFilterAll ? null : selected;
    });
  }

  void _clearFilters() {
    setState(() {
      _selectedCategoryId = null;
      _selectedTagId = null;
    });
  }

  void _openAllEntries(_AccountReportData data) {
    final l10n = AppLocalizations.of(context);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => TransactionsPage(
          accountId: data.account.id,
          initialTimeFilter: _timeFilter,
          initialPeriodAnchor: _periodAnchor,
          initialCategoryId: _selectedCategoryId,
          initialTagId: _selectedTagId,
          title: l10n.accountEntriesTitle(data.account.name),
        ),
      ),
    );
  }

  void _ensureDerived(VeriFinController controller, BuildContext context) {
    final today = dateOnly(DateTime.now());
    final signature = <Object?>[
      controller.entries,
      controller.accounts,
      controller.categories,
      controller.tags,
      controller.activeBook.id,
      controller.activeBook.baseCurrencyCode,
      widget.account.id,
      _timeFilter,
      _periodAnchor,
      _selectedCategoryId,
      _selectedTagId,
      today,
      Localizations.localeOf(context),
      amount_format.currencyFractionStyle,
      amount_format.moneyUnitStyle,
      amount_format.hideUnitInSingleCurrency,
      amount_format.activeBookUsesMultipleCurrencies,
    ];
    if (_signature != null && listEquals(_signature, signature)) {
      return;
    }
    _signature = signature;

    final account = controller.accounts.firstWhere(
      (item) => item.id == widget.account.id,
      orElse: () => widget.account,
    );
    final allEntries = controller.entries
        .where((entry) => entryTouchesAccount(entry, account.id))
        .toList(growable: false);
    final window =
        transactionPeriodWindow(_timeFilter, _periodAnchor) ??
        allTimeWindowFor(allEntries, now: today);
    final start = dateOnly(window.start);
    final endExclusive = addCalendarDays(dateOnly(window.end), 1);
    final periodEntries = allEntries
        .where((entry) {
          final date = entry.occurredAt;
          return !date.isBefore(start) && date.isBefore(endExclusive);
        })
        .toList(growable: false);

    final Set<String>? categoryIds = _selectedCategoryId == null
        ? null
        : <String>{
            _selectedCategoryId!,
            ...descendantIds(controller.categories, _selectedCategoryId!),
          };
    bool matchesFilter(LedgerEntry entry) {
      if (categoryIds != null && !categoryIds.contains(entry.categoryId)) {
        return false;
      }
      if (_selectedTagId != null && !entry.tagIds.contains(_selectedTagId)) {
        return false;
      }
      return true;
    }

    final flowEntries = periodEntries
        .where(
          (entry) =>
              (entry.type == EntryType.expense ||
                  entry.type == EntryType.income) &&
              matchesFilter(entry),
        )
        .toList(growable: false);
    final recentEntries = periodEntries
        .where(
          (entry) => entry.type != EntryType.refund && matchesFilter(entry),
        )
        .take(6)
        .toList(growable: false);
    final summary = reportSummary(flowEntries);

    final monthlyBalance = switch (_timeFilter) {
      TransactionTimeFilter.year ||
      TransactionTimeFilter.last12Months ||
      TransactionTimeFilter.all => window.days.length > 62,
      _ => false,
    };
    final balanceSeries = accountBalanceWindowSeries(
      account: account,
      entries: allEntries,
      window: window,
      monthly: monthlyBalance,
    );
    final elapsedDays = elapsedDaysInWindow(window, now: today);
    // 期间内若已有晚于今天的交易，分子包含尚未发生的支出，除以已过天数会
    // 得到一个虚高的「日均」；这种情况直接不显示，而不是给用户一个错数。
    final hasFutureFlow = flowEntries.any(
      (entry) => dateOnly(entry.occurredAt).isAfter(today),
    );
    final dailyAverage =
        elapsedDays > 0 && summary.expense > 0 && !hasFutureFlow
        ? proratedMinorUnits(summary.expense, 1, elapsedDays)
        : null;
    int? largestExpense;
    for (final entry in flowEntries) {
      if (entry.type != EntryType.expense) {
        continue;
      }
      final amount = entry.netBaseAmount;
      if (amount > 0 && (largestExpense == null || amount > largestExpense)) {
        largestExpense = amount;
      }
    }

    final range = ReportRange.custom(window.start, window.end);
    final incomeTrend = reportTrend(flowEntries, range, EntryType.income);
    final expenseTrend = reportTrend(flowEntries, range, EntryType.expense);
    final balanceLabels = monthlyBalance
        ? sparseMonthAxisLabels(balanceSeries.bucketEnds)
        : sparseLabelsForWindow(
            window,
            interval: window.days.length > 45 ? 10 : 5,
            anchorToWindowStart: true,
          );

    _derived = _AccountReportData(
      account: account,
      flowEntries: flowEntries,
      recentEntries: recentEntries,
      summary: summary,
      balanceSeries: balanceSeries,
      currentBalance: controller.accountBalance(account),
      dailyAverage: dailyAverage,
      largestExpense: largestExpense,
      incomeTrend: incomeTrend,
      expenseTrend: expenseTrend,
      balanceValues: balanceSeries.values
          .map((value) => value.toDouble())
          .toList(growable: false),
      balanceLabels: balanceLabels,
      flowLabels: sparseTrendLabels(incomeTrend),
      monthlyBalance: monthlyBalance,
      periodKey:
          '${_timeFilter.name}|'
          '${_periodAnchor.millisecondsSinceEpoch}|'
          '${_selectedCategoryId ?? ''}|'
          '${_selectedTagId ?? ''}',
      hasFilter: _selectedCategoryId != null || _selectedTagId != null,
      hasFlow: flowEntries.isNotEmpty,
      showCategoryCard: summary.expense > 0 && _selectedCategoryId == null,
      isEmptyAccount: allEntries.isEmpty,
    );
  }
}

class _AccountReportData {
  const _AccountReportData({
    required this.account,
    required this.flowEntries,
    required this.recentEntries,
    required this.summary,
    required this.balanceSeries,
    required this.currentBalance,
    required this.dailyAverage,
    required this.largestExpense,
    required this.incomeTrend,
    required this.expenseTrend,
    required this.balanceValues,
    required this.balanceLabels,
    required this.flowLabels,
    required this.monthlyBalance,
    required this.periodKey,
    required this.hasFilter,
    required this.hasFlow,
    required this.showCategoryCard,
    required this.isEmptyAccount,
  });

  final Account account;
  final List<LedgerEntry> flowEntries;
  final List<LedgerEntry> recentEntries;
  final ReportSummary summary;
  final AccountBalanceWindowSeries balanceSeries;
  final int currentBalance;
  final int? dailyAverage;
  final int? largestExpense;
  final ReportTrend incomeTrend;
  final ReportTrend expenseTrend;
  final List<double> balanceValues;
  final List<String> balanceLabels;
  final List<String> flowLabels;
  final bool monthlyBalance;
  final String periodKey;
  final bool hasFilter;
  final bool hasFlow;
  final bool showCategoryCard;
  final bool isEmptyAccount;
}

class _ReportLegendDot extends StatelessWidget {
  const _ReportLegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.62),
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
