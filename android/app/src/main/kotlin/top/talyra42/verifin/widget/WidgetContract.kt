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
 * 沿用旧版 home_widget 的 SharedPreferences 文件名和键名，升级后已有的组件配置与快照
 * 可以原样读取，不必等用户重新配置。文件本身仍是**设备本地**数据，不进备份。
 */
const val WIDGET_PREFS = "HomeWidgetPreferences"
const val WIDGET_SNAPSHOTS_KEY = "verifin.widget.snapshots"
const val WIDGET_BOOKS_KEY = "verifin.widget.books"
const val WIDGET_LOCALE_KEY = "verifin.widget.locale"
const val WIDGET_CONFIG_PREFIX = "verifin.widget.config."

/** 投影快照的结构版本。修改 shape 时同时提升 Dart 侧 `widgetSnapshotVersion`。 */
const val SNAPSHOT_VERSION = 4

/**
 * 四个固定模板。模板与指标仍是 1:1，桌面文案只来自原生 `strings.xml`；Dart 只负责
 * 数字和格式化后的金额。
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

/** 实例背景预设；只提供少量可保证对比度的选择。 */
enum class WidgetSurfaceStyle(val key: String) {
    DEFAULT("default"),
    SOFT("soft");

    companion object {
        fun fromKey(key: String?): WidgetSurfaceStyle =
            entries.firstOrNull { it.key == key } ?: DEFAULT
    }
}

/** 实例不透明度；低于 70% 时文字对比度不可控。 */
enum class WidgetOpacity(val value: Int) {
    FULL(100),
    LIGHT(85),
    VEIL(70);

    val fraction: Float get() = value / 100f

    companion object {
        fun fromValue(value: Int?): WidgetOpacity =
            entries.firstOrNull { it.value == value } ?: FULL
    }
}

/** 强调色只影响环、曲线和快速记账按钮。 */
enum class WidgetAccent(val key: String) {
    ROYAL("royal"),
    MINT("mint"),
    AMBER("amber"),
    INDIGO("indigo");

    companion object {
        fun fromKey(key: String?): WidgetAccent =
            entries.firstOrNull { it.key == key } ?: ROYAL
    }
}

/**
 * 一个桌面实例的配置。
 *
 * `v` 为后续样式、指标和尺寸配置预留；旧版 `{bookId, appearance}` 没有新字段时按默认值
 * 读取。未知字段一律忽略，避免旧代码看到新配置时整体失效。
 */
/** 预算实例显示「剩余」还是「已用」。 */
enum class WidgetBudgetMetric(val key: String) {
    REMAINING("remaining"),
    USED("used");

    companion object {
        fun fromKey(value: String?): WidgetBudgetMetric =
            entries.firstOrNull { it.key == value } ?: REMAINING
    }
}

data class WidgetInstanceConfig(
    val bookId: String = "",
    val appearance: WidgetAppearance = WidgetAppearance.SYSTEM,
    val surface: WidgetSurfaceStyle = WidgetSurfaceStyle.DEFAULT,
    val opacity: WidgetOpacity = WidgetOpacity.FULL,
    val accent: WidgetAccent = WidgetAccent.ROYAL,
    val hideAmounts: Boolean = false,
    val trendDays: Int = 30,
    val budgetMetric: WidgetBudgetMetric = WidgetBudgetMetric.REMAINING,
) {
    val isConfigured: Boolean get() = bookId.isNotBlank()

    fun encode(): String = JSONObject()
        .put("v", CONFIG_VERSION)
        .put("bookId", bookId)
        .put("appearance", appearance.key)
        .put("surface", surface.key)
        .put("opacity", opacity.value)
        .put("accent", accent.key)
        .put("hideAmounts", hideAmounts)
        .put("trendDays", trendDays)
        .put("budgetMetric", budgetMetric.key)
        .toString()

    companion object {
        const val CONFIG_VERSION = 1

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
                    opacity = WidgetOpacity.fromValue(json.optInt("opacity", 100)),
                    accent = WidgetAccent.fromKey(json.optString("accent")),
                    hideAmounts = json.optBoolean("hideAmounts", false),
                    trendDays = json.optInt("trendDays", 30)
                        .takeIf { it == 7 || it == 30 || it == 90 } ?: 30,
                    budgetMetric = WidgetBudgetMetric.fromKey(
                        json.optString("budgetMetric"),
                    ),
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
