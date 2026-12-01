package top.talyra42.verifin.widget

import android.app.ActivityOptions
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.TypedValue
import android.widget.RemoteViews
import kotlin.math.max
import kotlin.math.roundToInt
import top.talyra42.verifin.MainActivity
import top.talyra42.verifin.R
import top.talyra42.verifin.WidgetConfigurationActivity

/**
 * 四个模板的 RemoteViews 构建器。
 *
 * 所有数据、点击、颜色和图形都在这里落到同一个 `RemoteViews` 树；没有第二套 UI。
 * 布局的默认值同时服务 `previewLayout`，因此选择器预览和真实组件共享结构、字号和
 * 比例，只是数值是固定样例。
 */
object WidgetViews {
    private val widgetUriScheme = "verifin"
    private val widgetUriAuthority = "widget"

    fun build(
        context: Context,
        template: WidgetTemplate,
        display: WidgetDisplay,
        size: WidgetSize,
        config: WidgetInstanceConfig = WidgetInstanceConfig(),
        widgetId: Int? = null,
    ): RemoteViews {
        val theme = WidgetTheme.resolve(context, config)
        val contentSize = aspectCardSize(size, template.aspectRatio)
        if (display.state != WidgetContentState.READY) {
            return buildMessage(context, display, theme, config, widgetId, size, template)
        }
        val views = RemoteViews(context.packageName, layoutFor(template))
        applyBackdrop(views, context, theme, config, template, size)
        applyAspectCard(views, context, template, size, setContentPadding = true)
        views.setTextColor(R.id.widget_label, theme.muted)
        views.setTextColor(R.id.widget_amount, theme.text)
        val localized = WidgetStorage.localized(context, WidgetStorage.prefs(context))
        val shownAmount = if (config.hideAmounts) "••••" else display.amount
        views.setTextViewText(R.id.widget_label, display.label)
        views.setViewVisibility(R.id.widget_amount, android.view.View.VISIBLE)
        views.setTextViewText(R.id.widget_amount, shownAmount)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            // autoSizeTextType 是 API 26 才有的属性；Android 7.x 用长度启发式兜底，
            // 避免长金额在固定 2×1/2×2 里被裁掉。
            views.setTextViewTextSize(
                R.id.widget_amount,
                TypedValue.COMPLEX_UNIT_SP,
                amountTextSizeSp(template, shownAmount, contentSize),
            )
        }

        when (template) {
            WidgetTemplate.QUICK_ENTRY -> {
                views.setViewVisibility(R.id.widget_quick_add, android.view.View.VISIBLE)
                views.setInt(
                    R.id.widget_quick_add,
                    "setBackgroundResource",
                    quickActionFor(config.accent),
                )
                if (widgetId != null) {
                    val open = launchPendingIntent(context, widgetId, "app", display.bookId)
                    views.setOnClickPendingIntent(R.id.widget_card, open)
                    views.setOnClickPendingIntent(R.id.widget_data, open)
                    views.setOnClickPendingIntent(R.id.widget_label, open)
                    views.setOnClickPendingIntent(R.id.widget_amount, open)
                    views.setOnClickPendingIntent(
                        R.id.widget_quick_add,
                        launchPendingIntent(context, widgetId, "entry", display.bookId),
                    )
                }
            }
            WidgetTemplate.BUDGET -> {
                val usage = if (config.hideAmounts) null else display.usage
                if (usage == null) {
                    views.setViewVisibility(R.id.widget_ring_container, android.view.View.GONE)
                } else {
                    views.setViewVisibility(R.id.widget_ring_container, android.view.View.VISIBLE)
                    val density = context.resources.displayMetrics.density
                    // 2×2 的高度随 Launcher 变化（Pixel 4 约 220dp，Pixel 2 约 160dp）。
                    // 环必须按剩余高度收缩，否则在较矮的 2×2 上会被裁掉。
                    val ringDp = minOf(
                        if (contentSize.isCompact) 64 else 96,
                        (contentSize.widthDp - 28).coerceAtLeast(48),
                        (contentSize.heightDp - 92).coerceAtLeast(48),
                    )
                    views.setImageViewBitmap(
                        R.id.widget_ring,
                        WidgetGraphics.ring(
                            usage = usage,
                            sizePx = WidgetGraphics.px(ringDp, density),
                            theme = theme,
                        ),
                    )
                    val percent = (usage.coerceIn(0f, 9.99f) * 100f).roundToInt()
                    views.setTextViewText(R.id.widget_ring_text, "$percent%")
                    views.setTextViewTextSize(
                        R.id.widget_ring_text,
                        TypedValue.COMPLEX_UNIT_SP,
                        if (ringDp < 64) 14f else 18f,
                    )
                    views.setContentDescription(
                        R.id.widget_ring,
                        localized.getString(R.string.widget_budget_ring_a11y, percent),
                    )
                }
                if (widgetId != null) {
                    views.setOnClickPendingIntent(
                        R.id.widget_card,
                        launchPendingIntent(context, widgetId, "budget", display.bookId),
                    )
                }
            }
            WidgetTemplate.TREND, WidgetTemplate.NET_WORTH -> {
                if (!config.hideAmounts && display.points.size >= 2) {
                    views.setViewVisibility(R.id.widget_chart, android.view.View.VISIBLE)
                    val density = context.resources.displayMetrics.density
                    val chartWidth = max(80, contentSize.widthDp - 28)
                    val chartHeight = if (template == WidgetTemplate.TREND) {
                        max(36, contentSize.heightDp - 92)
                    } else {
                        max(36, (contentSize.heightDp * 0.35f).roundToInt())
                    }
                    views.setImageViewBitmap(
                        R.id.widget_chart,
                        WidgetGraphics.sparkline(
                            points = display.points,
                            widthPx = WidgetGraphics.px(chartWidth, density),
                            heightPx = WidgetGraphics.px(chartHeight, density),
                            theme = theme,
                        ),
                    )
                    views.setContentDescription(
                        R.id.widget_chart,
                        localized.getString(
                            if (template == WidgetTemplate.TREND) {
                                R.string.widget_chart_a11y
                            } else {
                                R.string.widget_net_worth_chart_a11y
                            },
                        ),
                    )
                } else {
                    views.setViewVisibility(R.id.widget_chart, android.view.View.GONE)
                }
                if (widgetId != null) {
                    views.setOnClickPendingIntent(
                        R.id.widget_card,
                        launchPendingIntent(
                            context,
                            widgetId,
                            if (template == WidgetTemplate.TREND) "trend" else "net_worth",
                            display.bookId,
                        ),
                    )
                }
            }
        }
        return views
    }

    private fun buildMessage(
        context: Context,
        display: WidgetDisplay,
        theme: WidgetTheme,
        config: WidgetInstanceConfig,
        widgetId: Int?,
        size: WidgetSize,
        template: WidgetTemplate,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_message)
        applyBackdrop(views, context, theme, config, template, size)
        applyAspectCard(views, context, template, size, setContentPadding = false)
        views.setTextViewText(R.id.widget_message, display.label)
        views.setTextColor(R.id.widget_message, theme.muted)
        if (template == WidgetTemplate.QUICK_ENTRY) {
            views.setTextViewTextSize(
                R.id.widget_message,
                TypedValue.COMPLEX_UNIT_SP,
                12f,
            )
        }
        if (widgetId != null) {
            val action = if (display.state == WidgetContentState.NEEDS_SETUP) {
                setupPendingIntent(context, widgetId)
            } else {
                launchPendingIntent(context, widgetId, "app", display.bookId)
            }
            views.setOnClickPendingIntent(R.id.widget_card, action)
        }
        return views
    }

    /**
     * 组件仍占 Launcher 分配的格子，但可见卡片强制成模板约定比例：
     * 2×1 = 2:1、2×2 = 1:1、4×2 = 2:1。多余空间用透明边距居中，避免被
     * 不同 Launcher 的矩形网格拉成“瘦高/扁宽”的形状。
     */
    private fun applyAspectCard(
        views: RemoteViews,
        context: Context,
        template: WidgetTemplate,
        host: WidgetSize,
        setContentPadding: Boolean,
    ) {
        val card = aspectCardSize(host, template.aspectRatio)
        val density = context.resources.displayMetrics.density
        val hostWidth = WidgetGraphics.px(host.widthDp, density)
        val hostHeight = WidgetGraphics.px(host.heightDp, density)
        val cardWidth = WidgetGraphics.px(card.widthDp, density)
        val cardHeight = WidgetGraphics.px(card.heightDp, density)
        val horizontal = ((hostWidth - cardWidth) / 2).coerceAtLeast(0)
        val vertical = ((hostHeight - cardHeight) / 2).coerceAtLeast(0)
        views.setViewPadding(
            R.id.widget_card,
            horizontal,
            vertical,
            horizontal,
            vertical,
        )
        if (!setContentPadding) return
        when (template) {
            // 快速记账的横向留白由 XML 决定（12/8dp），只由短卡片高度约束纵向；
            // 不能用统一 4dp 覆盖，否则左右会贴边。
            WidgetTemplate.QUICK_ENTRY -> Unit
            WidgetTemplate.BUDGET, WidgetTemplate.NET_WORTH -> {
                val inner = WidgetGraphics.px(10, density)
                views.setViewPadding(R.id.widget_content, inner, inner, inner, inner)
            }
            WidgetTemplate.TREND -> {
                val inner = WidgetGraphics.px(14, density)
                views.setViewPadding(R.id.widget_content, inner, inner, inner, inner)
            }
        }
    }

    private fun aspectCardSize(host: WidgetSize, ratio: Float): WidgetSize {
        val safeRatio = ratio.coerceAtLeast(0.5f)
        val hostRatio = host.widthDp.toFloat() / host.heightDp.coerceAtLeast(1)
        return if (hostRatio > safeRatio) {
            WidgetSize(
                widthDp = (host.heightDp * safeRatio).roundToInt().coerceAtLeast(100),
                heightDp = host.heightDp.coerceAtLeast(56),
            )
        } else {
            WidgetSize(
                widthDp = host.widthDp.coerceAtLeast(100),
                heightDp = (host.widthDp / safeRatio).roundToInt().coerceAtLeast(56),
            )
        }
    }

    private fun applyBackdrop(
        views: RemoteViews,
        context: Context,
        theme: WidgetTheme,
        config: WidgetInstanceConfig,
        template: WidgetTemplate,
        host: WidgetSize,
    ) {
        val alpha = (theme.opacity.coerceIn(0f, 1f) * 255f).toInt()
        val card = aspectCardSize(host, template.aspectRatio)
        val density = context.resources.displayMetrics.density
        val image = if (config.backgroundImage.isNotEmpty()) {
            WidgetGraphics.background(
                dataUrl = config.backgroundImage,
                widthPx = WidgetGraphics.px(card.widthDp, density),
                heightPx = WidgetGraphics.px(card.heightDp, density),
                radiusPx = WidgetGraphics.px(16, density).toFloat(),
            )
        } else {
            null
        }
        if (image != null) {
            views.setImageViewBitmap(R.id.widget_backdrop, image)
            views.setInt(
                R.id.widget_backdrop,
                "setColorFilter",
                withAlpha(theme.surface, if (theme.dark) 0.22f else 0.16f),
            )
        } else {
            views.setImageViewResource(
                R.id.widget_backdrop,
                if (theme.dark) R.drawable.widget_card_dark else R.drawable.widget_card_light,
            )
            views.setInt(R.id.widget_backdrop, "setColorFilter", theme.surface)
        }
        views.setInt(R.id.widget_backdrop, "setImageAlpha", alpha)
        views.setImageViewResource(R.id.widget_backdrop_border, R.drawable.widget_card_border)
        views.setInt(R.id.widget_backdrop_border, "setColorFilter", theme.border)
        views.setInt(R.id.widget_backdrop_border, "setImageAlpha", alpha)
    }

    private fun quickActionFor(accent: WidgetAccent): Int = R.drawable.widget_quick_action

    private fun amountTextSizeSp(
        template: WidgetTemplate,
        amount: String,
        size: WidgetSize,
    ): Float {
        val maxSize = when {
            template == WidgetTemplate.QUICK_ENTRY -> 24f
            size.widthDp >= 250 -> 30f
            size.isCompact -> 20f
            else -> 26f
        }
        return when {
            amount.length > 14 -> maxSize * 0.58f
            amount.length > 11 -> maxSize * 0.70f
            amount.length > 8 -> maxSize * 0.84f
            else -> maxSize
        }
    }

    private fun layoutFor(template: WidgetTemplate): Int = when (template) {
        WidgetTemplate.QUICK_ENTRY -> R.layout.widget_quick_entry
        WidgetTemplate.BUDGET -> R.layout.widget_budget
        WidgetTemplate.TREND -> R.layout.widget_trend
        WidgetTemplate.NET_WORTH -> R.layout.widget_net_worth
    }

    fun widgetUri(id: Int, route: String, bookId: String): Uri = Uri.Builder()
        .scheme(widgetUriScheme)
        .authority(widgetUriAuthority)
        .appendPath(id.toString())
        .appendPath(route)
        .appendQueryParameter("bookId", bookId)
        .build()

    private fun setupPendingIntent(context: Context, widgetId: Int): PendingIntent {
        val intent = Intent(context, WidgetConfigurationActivity::class.java)
            .setAction(AppWidgetManager.ACTION_APPWIDGET_CONFIGURE)
            .setData(widgetUri(widgetId, "setup", ""))
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(
            context,
            widgetId,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun launchPendingIntent(
        context: Context,
        widgetId: Int,
        route: String,
        bookId: String,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(MainActivity.ACTION_WIDGET_ROUTE)
            .setData(widgetUri(widgetId, route, bookId))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            return PendingIntent.getActivity(context, widgetId, intent, flags)
        }
        val options = ActivityOptions.makeBasic()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            options.setPendingIntentCreatorBackgroundActivityStartMode(
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED,
            )
        } else {
            options.pendingIntentBackgroundActivityStartMode =
                ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED
        }
        return PendingIntent.getActivity(context, widgetId, intent, flags, options.toBundle())
    }
}
