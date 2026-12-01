package top.talyra42.verifin.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import androidx.annotation.StringRes
import org.json.JSONObject
import top.talyra42.verifin.R

/**
 * 桌面小组件共享存储的键。
 *
 * 沿用旧版 home_widget 的 SharedPreferences 文件名和键名，升级后已有的组件配置仍可读取
 * （旧统计范围/预算口径映射成指标）；快照结构升版后需要等应用推送新快照。文件本身仍是
 * **设备本地**数据，不进备份。
 */
const val WIDGET_PREFS = "HomeWidgetPreferences"
const val WIDGET_SNAPSHOTS_KEY = "verifin.widget.snapshots"
const val WIDGET_BOOKS_KEY = "verifin.widget.books"
const val WIDGET_LOCALE_KEY = "verifin.widget.locale"
const val WIDGET_CONFIG_PREFIX = "verifin.widget.config."

/** 投影快照的结构版本。修改 shape 时同时提升 Dart 侧 `widgetSnapshotVersion`。 */
const val SNAPSHOT_VERSION = 5

/**
 * 四个固定模板。模板决定排版，指标决定数字（词表见 [WidgetMetrics]），桌面文案只来自
 * 原生 `strings.xml`；Dart 只负责数字和格式化后的金额。
 *
 * Provider 类名是**发布契约**：Android 用组件名识别桌面实例，改名会丢失用户已添加的
 * 组件。因此这些类必须留在 `top.talyra42.verifin` 根包，不能随源码一起搬进子包。
 */
enum class WidgetTemplate(
    val key: String,
    val providerClassName: String,
    @param:StringRes val labelRes: Int,
    val defaultWidthDp: Int,
    val defaultHeightDp: Int,
    val aspectRatio: Float,
) {
    QUICK_ENTRY(
        key = "quick_entry",
        providerClassName = "top.talyra42.verifin.QuickEntryWidgetProvider",
        labelRes = R.string.widget_today_expense,
        defaultWidthDp = 130,
        defaultHeightDp = 102,
        aspectRatio = 2f,
    ),
    BUDGET(
        key = "budget",
        providerClassName = "top.talyra42.verifin.BudgetWidgetProvider",
        labelRes = R.string.widget_budget_remaining,
        defaultWidthDp = 130,
        defaultHeightDp = 220,
        aspectRatio = 1f,
    ),
    TREND(
        key = "trend",
        providerClassName = "top.talyra42.verifin.TrendWidgetProvider",
        labelRes = R.string.widget_trend_period_expense,
        defaultWidthDp = 276,
        defaultHeightDp = 220,
        aspectRatio = 2f,
    ),
    NET_WORTH(
        key = "net_worth",
        providerClassName = "top.talyra42.verifin.NetWorthWidgetProvider",
        labelRes = R.string.widget_net_worth,
        defaultWidthDp = 130,
        defaultHeightDp = 220,
        aspectRatio = 1f,
    );

    fun component(context: Context): ComponentName =
        ComponentName(context.packageName, providerClassName)

    companion object {
        fun fromKey(key: String?): WidgetTemplate? =
            entries.firstOrNull { it.key == key }

        fun fromProvider(className: String?): WidgetTemplate =
            entries.firstOrNull { it.providerClassName == className }
                ?: error("Unknown widget provider: $className")

        /**
         * 桌面上各模板的实例数。Flutter 侧据此跳过「一个实例都没有」时的投影刷新，
         * 原生侧据此决定是否还要排午夜闹钟。
         */
        fun instanceCounts(context: Context): Map<String, Int> {
            val manager = AppWidgetManager.getInstance(context)
            return entries.associate { template ->
                template.key to manager.getAppWidgetIds(template.component(context)).size
            }
        }
    }
}

/** 实例外观。默认跟随系统，用户可在配置页覆盖。 */
enum class WidgetAppearance(val key: String) {
    SYSTEM("system"),
    LIGHT("light"),
    DARK("dark");

    companion object {
        fun fromKey(key: String?): WidgetAppearance =
            entries.firstOrNull { it.key == key } ?: SYSTEM
    }
}

/** 旧实例的背板材质；配置页不再开放，重新配置时必须原样保留。 */
enum class WidgetSurfaceStyle(val key: String) {
    DEFAULT("default"),
    SOFT("soft");

    companion object {
        fun fromKey(key: String?): WidgetSurfaceStyle =
            entries.firstOrNull { it.key == key } ?: DEFAULT
    }
}

/**
 * 一个桌面实例的配置。
 *
 * [metric] 是模板内指标（见 [WidgetMetrics]），旧配置的 `trendDays` / `budgetMetric`
 * 在解码时保留为只读兼容字段，由 [metricFor] 按模板映射。未知字段一律忽略，避免
 * 旧代码看到新配置时整体失效。
 */
data class WidgetInstanceConfig(
    val bookId: String = "",
    val appearance: WidgetAppearance = WidgetAppearance.SYSTEM,
    val surface: WidgetSurfaceStyle = WidgetSurfaceStyle.DEFAULT,
    val opacity: Int = 100,
    val hideAmounts: Boolean = false,
    val backgroundImage: String = "",
    val metric: String = "",
    /** 旧配置的趋势统计天数；只读兼容，不再写入。 */
    val legacyTrendDays: Int? = null,
    /** 旧配置的预算口径；只读兼容，不再写入。 */
    val legacyBudgetMetric: String? = null,
) {
    val isConfigured: Boolean get() = bookId.isNotBlank()

    /** 该实例实际生效的指标：新字段优先，旧配置按模板映射历史字段。 */
    fun metricFor(template: WidgetTemplate): String {
        if (WidgetMetrics.supports(template, metric)) return metric
        val legacy = when (template) {
            WidgetTemplate.TREND -> legacyTrendDays?.let { "last$it" }
            WidgetTemplate.BUDGET -> legacyBudgetMetric
            else -> null
        }
        return WidgetMetrics.normalize(template, legacy)
    }

    fun encode(): String = JSONObject()
        .put("v", CONFIG_VERSION)
        .put("bookId", bookId)
        .put("appearance", appearance.key)
        .put("surface", surface.key)
        .put("opacity", opacity.coerceIn(0, 100))
        .put("hideAmounts", hideAmounts)
        .put("metric", metric)
        .put("backgroundImage", backgroundImage)
        .toString()

    companion object {
        const val CONFIG_VERSION = 2

        private val legacyTrendDaysValues = setOf(7, 30, 90)

        fun decode(raw: String?): WidgetInstanceConfig? {
            if (raw.isNullOrBlank()) return null
            return try {
                val json = JSONObject(raw)
                val bookId = json.optString("bookId").orEmpty()
                if (bookId.isBlank()) return null
                WidgetInstanceConfig(
                    bookId = bookId,
                    appearance = WidgetAppearance.fromKey(json.optString("appearance")),
                    surface = WidgetSurfaceStyle.fromKey(json.optString("surface")),
                    opacity = json.optInt("opacity", 100).coerceIn(0, 100),
                    hideAmounts = json.optBoolean("hideAmounts", false),
                    backgroundImage = json.optString("backgroundImage").orEmpty(),
                    metric = json.optString("metric").orEmpty(),
                    legacyTrendDays = if (json.has("trendDays")) {
                        json.optInt("trendDays", 0).takeIf { it in legacyTrendDaysValues }
                    } else {
                        null
                    },
                    legacyBudgetMetric = if (json.has("budgetMetric")) {
                        json.optString("budgetMetric").takeIf { it.isNotBlank() }
                    } else {
                        null
                    },
                )
            } catch (error: Exception) {
                android.util.Log.w("VeriFinWidgets", "Invalid instance configuration", error)
                null
            }
        }
    }
}

/** 组件当前该渲染什么。 */
enum class WidgetContentState {
    /** 还没配置（或配置里的账本已不存在）：只显示一行「点击进入配置」。 */
    NEEDS_SETUP,

    /** 已配置但还没拿到该账本的快照：提示打开应用同步。 */
    NEEDS_SYNC,

    /** 正常渲染指标。 */
    READY,
}

/** 一次渲染需要的全部展示数据。全部是原生已经格式化/解析好的值。 */
data class WidgetDisplay(
    val state: WidgetContentState,
    val label: String,
    val amount: String = "",
    val points: List<Float> = emptyList(),
    val usage: Float? = null,
    val dark: Boolean = false,
    val bookId: String = "",
)
