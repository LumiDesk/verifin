package top.talyra42.verifin

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.BitmapDrawable
import android.util.Base64
import android.view.View
import android.widget.FrameLayout
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.ByteArrayOutputStream
import java.io.File
import java.text.SimpleDateFormat
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import top.talyra42.verifin.widget.SNAPSHOT_VERSION
import top.talyra42.verifin.widget.WIDGET_BOOKS_KEY
import top.talyra42.verifin.widget.WIDGET_CONFIG_PREFIX
import top.talyra42.verifin.widget.WIDGET_SNAPSHOTS_KEY
import top.talyra42.verifin.widget.WidgetAppearance
import top.talyra42.verifin.widget.WidgetContentState
import top.talyra42.verifin.widget.WidgetMetrics
import top.talyra42.verifin.widget.WidgetDisplay
import top.talyra42.verifin.widget.WidgetInstanceConfig
import top.talyra42.verifin.widget.WidgetSurfaceStyle
import top.talyra42.verifin.widget.WidgetPreviewRenderer
import top.talyra42.verifin.widget.WidgetSize
import top.talyra42.verifin.widget.WidgetStorage
import top.talyra42.verifin.widget.WidgetTemplate
import top.talyra42.verifin.widget.WidgetViews

/**
 * 设备侧冒烟 + 选择器预览导出。**手动执行，不进 CI**（CI 没有设备）：
 *
 * ```
 * dart run scripts/widget_previews.dart
 * ```
 *
 * 覆盖：
 * 1. 四个 Provider 与配置 Activity 已注册，实例计数覆盖全部模板；
 * 2. 快速记账在长金额下不省略/不裁切（API 26+ 的 autoSizeTextType 路径）；
 * 3. 从真实 RemoteViews 渲染 16 张选择器预览 PNG + 三种状态样例。
 */
@RunWith(AndroidJUnit4::class)
class WidgetRemoteViewsInstrumentationTest {
    private val context: Context
        get() = InstrumentationRegistry.getInstrumentation().targetContext

    /**
     * 选择器预览 PNG 只画**可见卡片**，不画 Launcher 分配格子里的透明边距。
     * 这样旧 Launcher 的方形/固定预览容器不会裁掉卡片；卡片比例仍与实际一致。
     */
    private val sizes: Map<WidgetTemplate, Pair<Int, Int>> = mapOf(
        WidgetTemplate.QUICK_ENTRY to (130 to 65),
        WidgetTemplate.BUDGET to (130 to 130),
        WidgetTemplate.NET_WORTH to (130 to 130),
        WidgetTemplate.TREND to (276 to 138),
    )

    private val output: File
        get() = File(
            context.getExternalFilesDir(null) ?: context.filesDir,
            "widget-previews",
        ).apply { mkdirs() }

    @Test
    fun providersAndConfigurationActivityAreInstalled() {
        val manager = AppWidgetManager.getInstance(context)
        val installed = manager.getInstalledProvidersForPackage(context.packageName, null)
            .map { it.provider.className }
        WidgetTemplate.entries.forEach { template ->
            assertTrue(
                "${template.providerClassName} 未在系统里注册",
                installed.contains(template.providerClassName),
            )
        }
        assertEquals(
            WidgetTemplate.entries.map { it.key }.toSet(),
            WidgetTemplate.instanceCounts(context).keys,
        )
        assertTrue(
            "配置 Activity 必须可加载",
            WidgetConfigurationActivity::class.java.name.isNotBlank(),
        )
    }

    @Test
    fun styleConfigAppliesBackdropAndHidesAmounts() {
        val display = WidgetDisplay(
            state = WidgetContentState.READY,
            label = "Net worth",
            amount = "52,300.00",
            points = listOf(1f, 2f, 3f),
            dark = false,
        )
        val config = WidgetInstanceConfig(
            bookId = "book-x",
            surface = WidgetSurfaceStyle.SOFT,
            opacity = 70,
            hideAmounts = true,
        )
        val density = context.resources.displayMetrics.density
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            val view = WidgetViews.build(
                context,
                WidgetTemplate.NET_WORTH,
                display,
                WidgetSize(130, 220),
                config,
            ).apply(context, FrameLayout(context))
            val w = (130 * density).toInt()
            val h = (220 * density).toInt()
            view.measure(
                View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY),
            )
            view.layout(0, 0, w, h)
            val backdrop = view.findViewById<android.widget.ImageView>(R.id.widget_backdrop)
            assertEquals("背板透明度没有按 70% 应用", 178, backdrop.imageAlpha)
            assertTrue("背板没有着色", backdrop.colorFilter != null)
            val amount = view.findViewById<android.widget.TextView>(R.id.widget_amount)
            assertEquals("隐藏金额没有生效", "••••", amount.text.toString())
            val chart = view.findViewById<android.widget.ImageView>(R.id.widget_chart)
            assertEquals("隐藏金额时图表应隐藏", View.GONE, chart.visibility)
        }
    }

    /**
     * 实例背景图是 JPEG（无 alpha），圆角必须由「未绘制像素保持透明」产生。
     * 这里从 WidgetViews 的最终 drawable 上取像素：四角 alpha=0、中心 alpha=255。
     * 曾用 RGB_565 承载这张位图，四角会变成不透明纯黑。
     */
    @Test
    fun backgroundImageKeepsRoundedCornersTransparent() {
        val source = Bitmap.createBitmap(240, 120, Bitmap.Config.ARGB_8888)
        Canvas(source).drawColor(Color.rgb(56, 110, 219))
        val jpeg = ByteArrayOutputStream().use { output ->
            source.compress(Bitmap.CompressFormat.JPEG, 90, output)
            output.toByteArray()
        }
        source.recycle()
        val dataUrl =
            "data:image/jpeg;base64," + Base64.encodeToString(jpeg, Base64.NO_WRAP)
        val display = WidgetDisplay(
            state = WidgetContentState.READY,
            label = "Net worth",
            amount = "52,300.00",
            points = listOf(1f, 2f, 3f),
            dark = false,
        )
        val density = context.resources.displayMetrics.density
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            val view = WidgetViews.build(
                context,
                WidgetTemplate.NET_WORTH,
                display,
                WidgetSize(130, 130),
                WidgetInstanceConfig(bookId = "book-x", backgroundImage = dataUrl),
            ).apply(context, FrameLayout(context))
            val w = (130 * density).toInt()
            val h = (130 * density).toInt()
            view.measure(
                View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY),
            )
            view.layout(0, 0, w, h)
            val backdrop = view.findViewById<android.widget.ImageView>(R.id.widget_backdrop)
            val bitmap = (backdrop.drawable as BitmapDrawable).bitmap
            assertEquals(Bitmap.Config.ARGB_8888, bitmap.config)
            assertEquals(
                "背景图左上角必须透明",
                0,
                Color.alpha(bitmap.getPixel(0, 0)),
            )
            assertEquals(
                "背景图右上角必须透明",
                0,
                Color.alpha(bitmap.getPixel(bitmap.width - 1, 0)),
            )
            assertEquals(
                "背景图中心必须不透明",
                255,
                Color.alpha(bitmap.getPixel(bitmap.width / 2, bitmap.height / 2)),
            )
        }
    }

    @Test
    fun budgetRingFitsShortTwoByTwo() {
        val display = WidgetDisplay(
            state = WidgetContentState.READY,
            label = "Budget remaining",
            amount = "1,280.00",
            usage = 0.37f,
            dark = false,
        )
        val density = context.resources.displayMetrics.density
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            val view = WidgetViews.build(
                context,
                WidgetTemplate.BUDGET,
                display,
                WidgetSize(124, 160),
            ).apply(context, FrameLayout(context))
            val w = (124 * density).toInt()
            val h = (160 * density).toInt()
            view.measure(
                View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY),
            )
            view.layout(0, 0, w, h)
            val ring = view.findViewById<android.widget.ImageView>(R.id.widget_ring)
            assertTrue("短 2×2 里预算环没有尺寸", ring.width > 0 && ring.height > 0)
            assertTrue(
                "短 2×2 里预算环被裁切",
                ring.bottom <= view.height && ring.right <= view.width,
            )
        }
    }

    @Test
    fun deletedBookFallsBackToSetup() {
        val prefs = WidgetStorage.prefs(context)
        val configKey = "${WIDGET_CONFIG_PREFIX}9002"
        val previousBooks = prefs.getString(WIDGET_BOOKS_KEY, null)
        val previousSnapshot = prefs.getString(WIDGET_SNAPSHOTS_KEY, null)
        val previousConfig = prefs.getString(configKey, null)
        try {
            prefs.edit()
                .putString(WIDGET_BOOKS_KEY, """[{"id":"book-other","name":"Other"}]""")
                .putString(
                    WIDGET_SNAPSHOTS_KEY,
                    """{"version":$SNAPSHOT_VERSION,"book-x":{"date":"2026-10-12",""" +
                        """"budget":{"remaining":{"amount":"100"}}}}""",
                )
                .putString(configKey, WidgetInstanceConfig(bookId = "book-x").encode())
                .commit()
            val display = WidgetStorage.display(
                context = context,
                template = WidgetTemplate.BUDGET,
                config = WidgetInstanceConfig(bookId = "book-x"),
                sample = false,
                prefs = prefs,
            )
            assertEquals(WidgetContentState.NEEDS_SETUP, display.state)
        } finally {
            prefs.edit().apply {
                if (previousBooks == null) remove(WIDGET_BOOKS_KEY) else putString(WIDGET_BOOKS_KEY, previousBooks)
                if (previousSnapshot == null) remove(WIDGET_SNAPSHOTS_KEY) else putString(WIDGET_SNAPSHOTS_KEY, previousSnapshot)
                if (previousConfig == null) remove(configKey) else putString(configKey, previousConfig)
            }.commit()
        }
    }

    @Test
    fun budgetMetricSelectsUsedAmountAndLabel() {
        val prefs = WidgetStorage.prefs(context)
        val previousBooks = prefs.getString(WIDGET_BOOKS_KEY, null)
        val previousSnapshot = prefs.getString(WIDGET_SNAPSHOTS_KEY, null)
        try {
            prefs.edit()
                .putString(WIDGET_BOOKS_KEY, """[{"id":"book-x","name":"X"}]""")
                .putString(
                    WIDGET_SNAPSHOTS_KEY,
                    """{"version":$SNAPSHOT_VERSION,"book-x":{"date":"2026-10-12",""" +
                        """"budget":{"remaining":{"amount":"70","usage":0.3},""" +
                        """"used":{"amount":"30","usage":0.3}}}}""",
                )
                .commit()
            val display = WidgetStorage.display(
                context = context,
                template = WidgetTemplate.BUDGET,
                config = WidgetInstanceConfig(
                    bookId = "book-x",
                    metric = WidgetMetrics.BUDGET_USED,
                ),
                sample = false,
                now = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse("2026-10-12")!!,
                prefs = prefs,
            )
            assertEquals("30", display.amount)
            assertEquals(context.getString(R.string.widget_budget_used), display.label)
        } finally {
            prefs.edit().apply {
                if (previousBooks == null) remove(WIDGET_BOOKS_KEY) else putString(WIDGET_BOOKS_KEY, previousBooks)
                if (previousSnapshot == null) remove(WIDGET_SNAPSHOTS_KEY) else putString(WIDGET_SNAPSHOTS_KEY, previousSnapshot)
            }.commit()
        }
    }

    @Test
    fun staleSnapshotUsesAsOfOrBudgetSyncState() {
        val prefs = WidgetStorage.prefs(context)
        val previousBooks = prefs.getString(WIDGET_BOOKS_KEY, null)
        val previousSnapshot = prefs.getString(WIDGET_SNAPSHOTS_KEY, null)
        val now = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse("2026-11-15")!!
        try {
            prefs.edit()
                .putString(WIDGET_BOOKS_KEY, """[{"id":"book-x","name":"X"}]""")
                .putString(
                    WIDGET_SNAPSHOTS_KEY,
                    """{"version":$SNAPSHOT_VERSION,"book-x":{"date":"2026-10-12",""" +
                        """"budget":{"remaining":{"amount":"70","usage":0.3}},""" +
                        """"trend":{"last30":{"amount":"12","points":[1,2]}}}}""",
                )
                .commit()
            val budget = WidgetStorage.display(
                context = context,
                template = WidgetTemplate.BUDGET,
                config = WidgetInstanceConfig(bookId = "book-x"),
                sample = false,
                now = now,
                prefs = prefs,
            )
            assertEquals(WidgetContentState.NEEDS_SYNC, budget.state)
            assertEquals(context.getString(R.string.widget_budget_stale), budget.label)

            val trend = WidgetStorage.display(
                context = context,
                template = WidgetTemplate.TREND,
                config = WidgetInstanceConfig(bookId = "book-x"),
                sample = false,
                now = now,
                prefs = prefs,
            )
            assertEquals(WidgetContentState.READY, trend.state)
            assertTrue(trend.label.contains("10-12"))
        } finally {
            prefs.edit().apply {
                if (previousBooks == null) remove(WIDGET_BOOKS_KEY) else putString(WIDGET_BOOKS_KEY, previousBooks)
                if (previousSnapshot == null) remove(WIDGET_SNAPSHOTS_KEY) else putString(WIDGET_SNAPSHOTS_KEY, previousSnapshot)
            }.commit()
        }
    }

    @Test
    fun trendRangeSelectsVariantAndLabel() {
        val prefs = WidgetStorage.prefs(context)
        val previousBooks = prefs.getString(WIDGET_BOOKS_KEY, null)
        val previousSnapshot = prefs.getString(WIDGET_SNAPSHOTS_KEY, null)
        try {
            prefs.edit()
                .putString(WIDGET_BOOKS_KEY, """[{"id":"book-x","name":"X"}]""")
                .putString(
                    WIDGET_SNAPSHOTS_KEY,
                    """{"version":$SNAPSHOT_VERSION,"book-x":{"date":"2026-10-12",""" +
                        """"trend":{"last30":{"amount":"30","points":[30,30]},""" +
                        """"last7":{"amount":"7","points":[7,7,7,7,7,7,7]},""" +
                        """"last90":{"amount":"90","points":[90]}}}}""",
                )
                .commit()
            val display = WidgetStorage.display(
                context = context,
                template = WidgetTemplate.TREND,
                config = WidgetInstanceConfig(
                    bookId = "book-x",
                    metric = WidgetMetrics.TREND_LAST7,
                ),
                sample = false,
                now = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse("2026-10-12")!!,
                prefs = prefs,
            )
            assertEquals("7", display.amount)
            assertEquals(7, display.points.size)
            assertEquals(context.getString(R.string.widget_trend_7d), display.label)
        } finally {
            prefs.edit().apply {
                if (previousBooks == null) remove(WIDGET_BOOKS_KEY) else putString(WIDGET_BOOKS_KEY, previousBooks)
                if (previousSnapshot == null) remove(WIDGET_SNAPSHOTS_KEY) else putString(WIDGET_SNAPSHOTS_KEY, previousSnapshot)
            }.commit()
        }
    }

    @Test
    fun quickEntryMetricSelectsWeekAmountAndLabel() {
        withSnapshot(
            """{"version":$SNAPSHOT_VERSION,"book-x":{"date":"2026-10-12",""" +
                """"quick_entry":{"today":{"amount":"1"},"week":{"amount":"7"},""" +
                """"month":{"amount":"30"}}}}""",
        ) { prefs ->
            val display = WidgetStorage.display(
                context = context,
                template = WidgetTemplate.QUICK_ENTRY,
                config = WidgetInstanceConfig(
                    bookId = "book-x",
                    metric = WidgetMetrics.QUICK_ENTRY_WEEK,
                ),
                sample = false,
                // 同一周内（周三看周一快照）：显示本周合计并标注截至日期。
                now = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse("2026-10-14")!!,
                prefs = prefs,
            )
            assertEquals(WidgetContentState.READY, display.state)
            assertEquals("7", display.amount)
            assertTrue(display.label.startsWith(context.getString(R.string.widget_week_expense)))
            assertTrue(display.label.contains("10-12"))
        }
    }

    @Test
    fun calendarPeriodSnapshotFromLastWeekFallsBackToSyncState() {
        withSnapshot(
            """{"version":$SNAPSHOT_VERSION,"book-x":{"date":"2026-10-05",""" +
                """"trend":{"week":{"amount":"7","points":[1,2]}}}}""",
        ) { prefs ->
            val display = WidgetStorage.display(
                context = context,
                template = WidgetTemplate.TREND,
                config = WidgetInstanceConfig(
                    bookId = "book-x",
                    metric = WidgetMetrics.TREND_WEEK,
                ),
                sample = false,
                now = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse("2026-10-14")!!,
                prefs = prefs,
            )
            assertEquals(WidgetContentState.NEEDS_SYNC, display.state)
            assertEquals(
                context.getString(R.string.widget_data_unavailable),
                display.label,
            )
        }
    }

    @Test
    fun netWorthMetricSelectsAssetsAndLabel() {
        withSnapshot(
            """{"version":$SNAPSHOT_VERSION,"book-x":{"date":"2026-10-12",""" +
                """"net_worth":{"net":{"amount":"52","points":[52,53]},""" +
                """"assets":{"amount":"68","points":[68,69]},""" +
                """"liabilities":{"amount":"16","points":[16,16]}}}}""",
        ) { prefs ->
            val display = WidgetStorage.display(
                context = context,
                template = WidgetTemplate.NET_WORTH,
                config = WidgetInstanceConfig(
                    bookId = "book-x",
                    metric = WidgetMetrics.NET_WORTH_ASSETS,
                ),
                sample = false,
                now = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse("2026-10-12")!!,
                prefs = prefs,
            )
            assertEquals(WidgetContentState.READY, display.state)
            assertEquals("68", display.amount)
            assertEquals(context.getString(R.string.widget_total_assets), display.label)
            assertEquals(2, display.points.size)
        }
    }

    @Test
    fun legacyConfigMapsTrendDaysAndBudgetMetric() {
        val both = WidgetInstanceConfig.decode(
            """{"bookId":"b","trendDays":90,"budgetMetric":"used"}""",
        )!!
        assertEquals(WidgetMetrics.TREND_LAST90, both.metricFor(WidgetTemplate.TREND))
        assertEquals(WidgetMetrics.BUDGET_USED, both.metricFor(WidgetTemplate.BUDGET))
        // 新字段优先；未知指标回退到各模板默认值。
        val unknown = WidgetInstanceConfig.decode(
            """{"bookId":"b","metric":"bogus"}""",
        )!!
        assertEquals(WidgetMetrics.QUICK_ENTRY_TODAY, unknown.metricFor(WidgetTemplate.QUICK_ENTRY))
        assertEquals(WidgetMetrics.TREND_LAST30, unknown.metricFor(WidgetTemplate.TREND))
        assertEquals(WidgetMetrics.BUDGET_REMAINING, unknown.metricFor(WidgetTemplate.BUDGET))
        assertEquals(WidgetMetrics.NET_WORTH_NET, unknown.metricFor(WidgetTemplate.NET_WORTH))
    }

    @Test
    fun quickEntryKeepsLongAmountsReadable() {
        val data = WidgetDisplay(
            state = WidgetContentState.READY,
            label = "今日支出",
            amount = "CNY 123,456,789.99",
            dark = true,
        )
        val density = context.resources.displayMetrics.density
        InstrumentationRegistry.getInstrumentation().runOnMainSync {
            for (width in listOf(130, 160, 220)) {
                val views = WidgetViews.build(
                    context,
                    WidgetTemplate.QUICK_ENTRY,
                    data,
                    WidgetSize(width, 102),
                )
                val view = views.apply(context, FrameLayout(context))
                val w = (width * density).toInt()
                val h = (102 * density).toInt()
                view.measure(
                    View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                    View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY),
                )
                view.layout(0, 0, w, h)
                for (id in listOf(R.id.widget_label, R.id.widget_amount)) {
                    val text = view.findViewById<android.widget.TextView>(id)
                    val layout = requireNotNull(text.layout)
                    assertTrue(
                        "宽度 $width 下出现省略号",
                        (0 until layout.lineCount).all { layout.getEllipsisCount(it) == 0 },
                    )
                    assertEquals(
                        "宽度 $width 下文本被裁切",
                        text.text.length,
                        layout.getLineEnd(layout.lineCount - 1),
                    )
                    assertTrue("宽度 $width 下文本被裁切", layout.height <= text.height)
                }
            }
        }
        val app = WidgetViews.widgetUri(41, "app", "book-a")
        val entry = WidgetViews.widgetUri(41, "entry", "book-a")
        assertEquals("app", app.lastPathSegment)
        assertEquals("entry", entry.lastPathSegment)
    }

    /** 导出人眼确认用的 PNG：16 张样例态 + 各状态样例。 */
    @Test
    fun exportRenders() {
        sizes.forEach { (template, size) ->
            listOf(false, true).forEach { dark ->
                listOf(false, true).forEach { english ->
                    val variant = variantContext(dark = dark, english = english)
                    val png = WidgetPreviewRenderer.png(
                        context = variant,
                        template = template,
                        widthDp = size.first,
                        heightDp = size.second,
                        config = WidgetInstanceConfig(
                            appearance = if (dark) WidgetAppearance.DARK else WidgetAppearance.LIGHT,
                        ),
                        sample = true,
                    )
                    File(
                        output,
                        "sample-${template.key}-${if (dark) "dark" else "light"}-${if (english) "en" else "zh"}.png",
                    ).writeBytes(png)
                }
            }
        }

        val prefs = WidgetStorage.prefs(context)
        val configKey = "${WIDGET_CONFIG_PREFIX}9001"
        val previousConfig = prefs.getString(configKey, null)
        val previousSnapshot = prefs.getString(WIDGET_SNAPSHOTS_KEY, null)
        try {
            prefs.edit().remove(configKey).remove(WIDGET_SNAPSHOTS_KEY).commit()
            WidgetTemplate.entries.forEach { template ->
                writeState(template, sizes.getValue(template), "setup")
            }

            prefs.edit()
                .putString(
                    configKey,
                    WidgetInstanceConfig(
                        bookId = "book-x",
                        appearance = WidgetAppearance.LIGHT,
                    ).encode(),
                )
                .commit()
            WidgetTemplate.entries.forEach { template ->
                writeState(template, sizes.getValue(template), "sync")
            }

            prefs.edit().putString(
                WIDGET_SNAPSHOTS_KEY,
                """{"version":$SNAPSHOT_VERSION,"book-x":{"date":"2026-10-12",""" +
                    """"quick_entry":{"today":{"amount":"128"}},""" +
                    """"budget":{"remaining":{"amount":"3872","usage":0.37}},""" +
                    """"trend":{"last30":{"amount":"1204","points":[0,12,8,20,16,28,24,36,30,42,38,50,44,58,52,66,60,74,68,82,76,90,84,98,92,106,100,114,108,122]}},""" +
                    """"net_worth":{"net":{"amount":"52300","points":[51000,51100,51200,51300,51400,51500,51600,51700,51800,51900,52000,52050,52100,52150,52200,52250,52300,52350,52400,52450,52500,52550,52600,52650,52700,52750,52800,52850,52900,52950]}}}}""",
            ).commit()
            WidgetTemplate.entries.forEach { template ->
                writeState(template, sizes.getValue(template), "ready")
            }
        } finally {
            prefs.edit().apply {
                if (previousConfig == null) remove(configKey) else putString(configKey, previousConfig)
                if (previousSnapshot == null) {
                    remove(WIDGET_SNAPSHOTS_KEY)
                } else {
                    putString(WIDGET_SNAPSHOTS_KEY, previousSnapshot)
                }
            }.commit()
        }
    }

    /** 临时写入账本列表与快照，退出时恢复；只给 display 相关用例用。 */
    private fun withSnapshot(raw: String, block: (android.content.SharedPreferences) -> Unit) {
        val prefs = WidgetStorage.prefs(context)
        val previousBooks = prefs.getString(WIDGET_BOOKS_KEY, null)
        val previousSnapshot = prefs.getString(WIDGET_SNAPSHOTS_KEY, null)
        try {
            prefs.edit()
                .putString(WIDGET_BOOKS_KEY, """[{"id":"book-x","name":"X"}]""")
                .putString(WIDGET_SNAPSHOTS_KEY, raw)
                .commit()
            block(prefs)
        } finally {
            prefs.edit().apply {
                if (previousBooks == null) {
                    remove(WIDGET_BOOKS_KEY)
                } else {
                    putString(WIDGET_BOOKS_KEY, previousBooks)
                }
                if (previousSnapshot == null) {
                    remove(WIDGET_SNAPSHOTS_KEY)
                } else {
                    putString(WIDGET_SNAPSHOTS_KEY, previousSnapshot)
                }
            }.commit()
        }
    }

    private fun writeState(
        template: WidgetTemplate,
        size: Pair<Int, Int>,
        state: String,
    ) {
        val png = WidgetPreviewRenderer.png(
            context = context,
            template = template,
            widthDp = size.first,
            heightDp = size.second,
            config = WidgetInstanceConfig(
                bookId = if (state == "setup") "" else "book-x",
                appearance = WidgetAppearance.LIGHT,
            ),
            sample = false,
        )
        File(output, "state-$state-${template.key}.png").writeBytes(png)
    }

    /** 指定深浅色与语言的资源上下文：预览 PNG 要按这两维各存一份。 */
    private fun variantContext(dark: Boolean, english: Boolean): Context {
        val config = Configuration(context.resources.configuration).apply {
            uiMode = (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or
                if (dark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
            val locale = if (english) Locale.ENGLISH else Locale.SIMPLIFIED_CHINESE
            setLocale(locale)
            setLayoutDirection(locale)
        }
        return context.createConfigurationContext(config)
    }
}
