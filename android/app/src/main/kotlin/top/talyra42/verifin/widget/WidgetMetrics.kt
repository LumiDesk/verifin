package top.talyra42.verifin.widget

/**
 * 各模板可选的指标 key。桌面用「模板 + metric」定位快照变体，文案由
 * [WidgetStorage] 按同一组合解析；Dart 侧 `lib/app/widgets/widget_catalog.dart`
 * 的枚举必须保持同一组 key（`widget_catalog_test.dart` 会比对）。
 *
 * 指标是实例级配置：同一个 Provider 的不同实例可以显示不同统计范围/口径。
 */
object WidgetMetrics {
    const val QUICK_ENTRY_TODAY = "today"
    const val QUICK_ENTRY_WEEK = "week"
    const val QUICK_ENTRY_MONTH = "month"

    const val BUDGET_REMAINING = "remaining"
    const val BUDGET_USED = "used"

    const val TREND_LAST7 = "last7"
    const val TREND_LAST30 = "last30"
    const val TREND_LAST90 = "last90"
    const val TREND_WEEK = "week"
    const val TREND_MONTH = "month"

    const val NET_WORTH_NET = "net"
    const val NET_WORTH_ASSETS = "assets"
    const val NET_WORTH_LIABILITIES = "liabilities"

    private val quickEntryMetrics =
        setOf(QUICK_ENTRY_TODAY, QUICK_ENTRY_WEEK, QUICK_ENTRY_MONTH)
    private val budgetMetrics = setOf(BUDGET_REMAINING, BUDGET_USED)
    private val trendMetrics =
        setOf(TREND_LAST7, TREND_LAST30, TREND_LAST90, TREND_WEEK, TREND_MONTH)
    private val netWorthMetrics =
        setOf(NET_WORTH_NET, NET_WORTH_ASSETS, NET_WORTH_LIABILITIES)

    /** 没有配置指标（旧实例）时使用的默认指标。 */
    fun defaultFor(template: WidgetTemplate): String = when (template) {
        WidgetTemplate.QUICK_ENTRY -> QUICK_ENTRY_TODAY
        WidgetTemplate.BUDGET -> BUDGET_REMAINING
        WidgetTemplate.TREND -> TREND_LAST30
        WidgetTemplate.NET_WORTH -> NET_WORTH_NET
    }

    fun supports(template: WidgetTemplate, metric: String?): Boolean =
        metric != null && metric in metricsFor(template)

    fun normalize(template: WidgetTemplate, metric: String?): String =
        if (supports(template, metric)) metric!! else defaultFor(template)

    /**
     * 自然周/自然月指标：投影会带上「截至哪天」，跨期后旧快照属于上一期，
     * 不能继续显示成本周/本月数据。
     */
    fun isCalendarPeriod(template: WidgetTemplate, metric: String): Boolean =
        (template == WidgetTemplate.QUICK_ENTRY || template == WidgetTemplate.TREND) &&
            (metric == QUICK_ENTRY_WEEK || metric == QUICK_ENTRY_MONTH)

    private fun metricsFor(template: WidgetTemplate): Set<String> = when (template) {
        WidgetTemplate.QUICK_ENTRY -> quickEntryMetrics
        WidgetTemplate.BUDGET -> budgetMetrics
        WidgetTemplate.TREND -> trendMetrics
        WidgetTemplate.NET_WORTH -> netWorthMetrics
    }
}
