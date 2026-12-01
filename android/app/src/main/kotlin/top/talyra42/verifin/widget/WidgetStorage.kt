package top.talyra42.verifin.widget

import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import top.talyra42.verifin.R

/**
 * 读取/写入桌面组件共享状态。所有方法都只碰 home_widget 旧文件里的那几个键，
 * 不构造 Flutter 引擎、不访问账本数据库。
 */
object WidgetStorage {
    private const val TAG = "VeriFinWidgets"

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(WIDGET_PREFS, Context.MODE_PRIVATE)

    /** 桌面文案跟随**应用语言**，而不是系统语言。 */
    fun localized(context: Context, prefs: SharedPreferences): Context {
        val language = prefs.getString(WIDGET_LOCALE_KEY, "").orEmpty()
        if (language.isBlank()) return context
        return context.createConfigurationContext(
            Configuration(context.resources.configuration).apply {
                setLocale(Locale.forLanguageTag(language))
            },
        )
    }

    fun config(prefs: SharedPreferences, widgetId: Int): WidgetInstanceConfig =
        WidgetInstanceConfig.decode(prefs.getString("$WIDGET_CONFIG_PREFIX$widgetId", null))
            ?: WidgetInstanceConfig()

    fun saveConfig(
        prefs: SharedPreferences,
        widgetId: Int,
        config: WidgetInstanceConfig,
    ): Boolean = saveConfig(prefs, widgetId, config.encode())

    /**
     * 写入配置页已经编码好的 JSON。
     *
     * 必须保留原始字符串（而不是 decode 后再 encode）：后续版本新增的样式/指标字段
     * 即使旧原生代码不认识，也不能在保存时被静默丢掉。
     */
    fun saveConfig(
        prefs: SharedPreferences,
        widgetId: Int,
        encoded: String,
    ): Boolean {
        val key = "$WIDGET_CONFIG_PREFIX$widgetId"
        val written = prefs.edit().putString(key, encoded).commit()
        if (!written) return false
        // 写回后重新读一遍：SharedPreferences 的 commit 返回 true 也可能被外部实现忽略，
        // 配置页在向启动器确认成功前需要这个校验。
        return prefs.getString(key, null) == encoded
    }

    fun removeConfig(prefs: SharedPreferences, widgetIds: IntArray) {
        val editor = prefs.edit()
        widgetIds.forEach { editor.remove("$WIDGET_CONFIG_PREFIX$it") }
        editor.commit()
    }

    /** 配置页可选的账本。应用还没推送过数据时返回空 Map。 */
    fun books(prefs: SharedPreferences): Map<String, String> {
        val raw = prefs.getString(WIDGET_BOOKS_KEY, "[]") ?: "[]"
        return try {
            val result = linkedMapOf<String, String>()
            val array = JSONArray(raw)
            for (index in 0 until array.length()) {
                val item = array.optJSONObject(index) ?: continue
                val id = item.optString("id").orEmpty()
                if (id.isNotBlank()) result[id] = item.optString("name").orEmpty()
            }
            result
        } catch (error: Exception) {
            Log.w(TAG, "Invalid widget book list", error)
            emptyMap()
        }
    }

    /** 写入一份完整投影。返回 false 时 Dart 侧不应把该版本标记为已发布。 */
    fun writeState(
        prefs: SharedPreferences,
        snapshots: String,
        books: String,
        locale: String,
    ): Boolean = prefs.edit()
        .putString(WIDGET_SNAPSHOTS_KEY, snapshots)
        .putString(WIDGET_BOOKS_KEY, books)
        .putString(WIDGET_LOCALE_KEY, locale)
        .commit()

    fun locale(prefs: SharedPreferences): String =
        prefs.getString(WIDGET_LOCALE_KEY, "").orEmpty()

    /**
     * 把「实例配置 + 投影快照」解析成可渲染的数据。
     *
     * [sample] 供选择器/生成预览使用：只给固定样例值，绝不读用户账目。
     */
    fun display(
        context: Context,
        template: WidgetTemplate,
        config: WidgetInstanceConfig,
        sample: Boolean = false,
        now: Date = Date(),
        prefs: SharedPreferences = prefs(context),
    ): WidgetDisplay {
        val localized = localized(context, prefs)
        val trendDays = if (template == WidgetTemplate.TREND) {
            config.trendDays.takeIf { it == 7 || it == 30 || it == 90 } ?: 30
        } else {
            30
        }
        val label = when (template) {
            WidgetTemplate.TREND -> localized.getString(trendLabelRes(trendDays))
            WidgetTemplate.BUDGET -> localized.getString(
                if (config.budgetMetric == WidgetBudgetMetric.USED) {
                    R.string.widget_budget_used
                } else {
                    R.string.widget_budget_remaining
                },
            )
            else -> localized.getString(template.labelRes)
        }
        val dark = when (config.appearance) {
            WidgetAppearance.LIGHT -> false
            WidgetAppearance.DARK -> true
            WidgetAppearance.SYSTEM ->
                context.resources.configuration.uiMode and
                    Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        }
        if (sample) {
            return WidgetSamples.display(
                template,
                label,
                dark,
                trendDays,
                config.budgetMetric,
            )
        }
        if (!config.isConfigured) {
            return WidgetDisplay(
                state = WidgetContentState.NEEDS_SETUP,
                label = localized.getString(R.string.widget_setup_required),
                dark = dark,
            )
        }
        val knownBooks = books(prefs)
        if (knownBooks.isNotEmpty() && !knownBooks.containsKey(config.bookId)) {
            // 账本已删除：回到配置页，而不是让用户反复打开应用同步一份不存在的数据。
            return WidgetDisplay(
                state = WidgetContentState.NEEDS_SETUP,
                label = localized.getString(R.string.widget_setup_required),
                dark = dark,
            )
        }
        val snapshot = snapshotFor(prefs, config.bookId)
        if (snapshot == null) {
            return WidgetDisplay(
                state = WidgetContentState.NEEDS_SYNC,
                label = localized.getString(R.string.widget_data_unavailable),
                dark = dark,
                bookId = config.bookId,
            )
        }
        val snapshotDate = snapshot.optString("date")
        val todayKey = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now)
        // 预算跨月后，旧快照的“剩余”已经属于上一期；不要让桌面静默显示错数。
        if (template == WidgetTemplate.BUDGET &&
            snapshotDate.length >= 7 &&
            snapshotDate.take(7) != todayKey.take(7)
        ) {
            return WidgetDisplay(
                state = WidgetContentState.NEEDS_SYNC,
                label = localized.getString(R.string.widget_budget_stale),
                dark = dark,
                bookId = config.bookId,
            )
        }
        val staleSuffix = if (template != WidgetTemplate.QUICK_ENTRY &&
            snapshotDate.isNotEmpty() &&
            snapshotDate != todayKey
        ) {
            val shownDate = if (snapshotDate.take(4) == todayKey.take(4)) {
                snapshotDate.takeLast(5)
            } else {
                snapshotDate
            }
            " · " + localized.getString(R.string.widget_as_of, shownDate)
        } else {
            ""
        }
        val itemKey = if (template == WidgetTemplate.TREND) {
            "trend_$trendDays"
        } else {
            template.key
        }
        val item = snapshot.optJSONObject(itemKey)
            ?: if (template == WidgetTemplate.TREND) snapshot.optJSONObject("trend") else null
        // 「今日支出」跨天后直接归零：桌面不必等用户打开应用。
        val expiredToday = template == WidgetTemplate.QUICK_ENTRY &&
            snapshot.optString("date") !=
            SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now)
        val amount = when {
            expiredToday -> "0"
            template == WidgetTemplate.BUDGET &&
                config.budgetMetric == WidgetBudgetMetric.USED ->
                item?.optString("usedAmount").orEmpty().ifBlank {
                    item?.optString("amount").orEmpty().ifBlank { "—" }
                }
            else -> item?.optString("amount").orEmpty().ifBlank { "—" }
        }
        val pointsJson = item?.optJSONArray("points")
        val points = if (pointsJson == null) {
            emptyList()
        } else {
            (0 until pointsJson.length())
                .map { pointsJson.optDouble(it, Double.NaN).toFloat() }
                .let { values -> if (values.all { it.isFinite() }) values else emptyList() }
        }
        val usage = item?.optDouble("usage", Double.NaN)?.toFloat()?.takeIf { it.isFinite() }
        return WidgetDisplay(
            state = WidgetContentState.READY,
            label = label + staleSuffix,
            amount = amount,
            points = points,
            usage = usage,
            dark = dark,
            bookId = config.bookId,
        )
    }

    private fun trendLabelRes(days: Int): Int = when (days) {
        7 -> R.string.widget_trend_7d
        90 -> R.string.widget_trend_90d
        else -> R.string.widget_trend_period_expense
    }

    private fun snapshotFor(prefs: SharedPreferences, bookId: String): JSONObject? {
        val root = try {
            JSONObject(prefs.getString(WIDGET_SNAPSHOTS_KEY, "{}").orEmpty())
        } catch (error: Exception) {
            Log.w(TAG, "Invalid widget projection", error)
            return null
        }
        if (root.optInt("version", 0) != SNAPSHOT_VERSION) return null
        return root.optJSONObject(bookId)
    }
}

/**
 * 选择器/生成预览使用的固定样例。**不读用户数据**，但也不全是 0：0 值会让组件看起来
 * 像坏掉了，选择器里应当展示真实的排版密度。
 */
object WidgetSamples {
    private val trendPoints = listOf(
        0f, 12f, 8f, 20f, 16f, 28f, 24f, 36f, 30f, 42f,
        38f, 50f, 44f, 58f, 52f, 66f, 60f, 74f, 68f, 82f,
        76f, 90f, 84f, 98f, 92f, 106f, 100f, 114f, 108f, 122f,
    )
    private val netWorthPoints = listOf(
        51000f, 51100f, 51200f, 51300f, 51400f, 51500f, 51600f,
        51700f, 51800f, 51900f, 52000f, 52050f, 52100f, 52150f,
        52200f, 52250f, 52300f, 52350f, 52400f, 52450f, 52500f,
        52550f, 52600f, 52650f, 52700f, 52750f, 52800f, 52850f,
        52900f, 52950f,
    )

    fun display(
        template: WidgetTemplate,
        label: String,
        dark: Boolean,
        trendDays: Int = 30,
        budgetMetric: WidgetBudgetMetric = WidgetBudgetMetric.REMAINING,
    ): WidgetDisplay =
        when (template) {
            WidgetTemplate.QUICK_ENTRY -> WidgetDisplay(
                state = WidgetContentState.READY,
                label = label,
                amount = "128.00",
                dark = dark,
            )
            WidgetTemplate.BUDGET -> WidgetDisplay(
                state = WidgetContentState.READY,
                label = label,
                amount = if (budgetMetric == WidgetBudgetMetric.USED) {
                    "2,128.00"
                } else {
                    "3,872.00"
                },
                usage = 0.37f,
                dark = dark,
            )
            WidgetTemplate.TREND -> WidgetDisplay(
                state = WidgetContentState.READY,
                label = label,
                amount = "1,204.00",
                points = if (trendDays == 7) trendPoints.takeLast(7) else trendPoints,
                dark = dark,
            )
            WidgetTemplate.NET_WORTH -> WidgetDisplay(
                state = WidgetContentState.READY,
                label = label,
                amount = "52,300.00",
                points = netWorthPoints,
                dark = dark,
            )
        }
}
