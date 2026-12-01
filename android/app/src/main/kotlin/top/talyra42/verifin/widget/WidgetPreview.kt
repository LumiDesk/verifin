package top.talyra42.verifin.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.util.Log
import android.view.View
import android.widget.FrameLayout
import android.widget.RemoteViews
import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt
import top.talyra42.verifin.BuildConfig

/**
 * 把真实 RemoteViews 渲染成位图，供 Flutter 配置页/画廊展示。
 *
 * 与桌面渲染共用 [WidgetViews.build]，不存在“预览一套、桌面另一套”的布局来源。
 * 只读草图配置，不写共享存储。
 */
object WidgetPreviewRenderer {
    private const val TAG = "VeriFinWidgets"

    fun views(
        context: Context,
        template: WidgetTemplate,
        widthDp: Int,
        heightDp: Int,
        config: WidgetInstanceConfig,
        sample: Boolean = false,
        widgetId: Int? = null,
    ): RemoteViews {
        val size = if (widgetId != null && widgetId > 0) {
            WidgetUpdater.sizeFor(context, widgetId, template)
        } else {
            WidgetSize(
                widthDp = widthDp.coerceIn(100, 600),
                heightDp = heightDp.coerceIn(56, 400),
            )
        }
        val display = WidgetStorage.display(
            context = context,
            template = template,
            config = config,
            sample = sample,
        )
        return WidgetViews.build(context, template, display, size, config, widgetId)
    }

    fun png(
        context: Context,
        template: WidgetTemplate,
        widthDp: Int,
        heightDp: Int,
        config: WidgetInstanceConfig,
        sample: Boolean = false,
        widgetId: Int? = null,
    ): ByteArray {
        val size = if (widgetId != null && widgetId > 0) {
            WidgetUpdater.sizeFor(context, widgetId, template)
        } else {
            WidgetSize(widthDp.coerceIn(100, 600), heightDp.coerceIn(56, 400))
        }
        val remote = views(context, template, size.widthDp, size.heightDp, config, sample, widgetId)
        val density = context.resources.displayMetrics.density
        val width = (size.widthDp * density).roundToInt()
        val height = (size.heightDp * density).roundToInt()
        val view = remote.apply(context, FrameLayout(context))
        view.measure(
            View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY),
        )
        view.layout(0, 0, width, height)
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        try {
            view.draw(Canvas(bitmap))
            return ByteArrayOutputStream().use { output ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
                output.toByteArray()
            }
        } finally {
            bitmap.recycle()
        }
    }
}

/**
 * Android 15+ 的 generated preview。
 *
 * home_widget 的自动预览只认 Glance，已经随迁移移除；这里用系统
 * `AppWidgetManager.setWidgetPreview` 直接发布 RemoteViews 样例。指纹存在设备本地，
 * 同一版本/语言/深浅色不会反复消耗系统每分钟两次的配额。
 */
object WidgetPreviewPublisher {
    private const val TAG = "VeriFinWidgets"
    private const val PREFS = "verifin.widget.previews"
    private const val SAMPLE_VERSION = 2

    fun publishIfNeeded(context: Context) {
        if (android.os.Build.VERSION.SDK_INT < 35) return
        val appContext = context.applicationContext
        Thread {
            val prefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val night = appContext.resources.configuration.uiMode and
                android.content.res.Configuration.UI_MODE_NIGHT_MASK ==
                android.content.res.Configuration.UI_MODE_NIGHT_YES
            val locale = WidgetStorage.locale(WidgetStorage.prefs(appContext))
            WidgetTemplate.entries.forEach { template ->
                val fingerprint = listOf(
                    "verifin-remoteviews",
                    BuildConfig.VERSION_NAME,
                    SAMPLE_VERSION,
                    template.key,
                    night.toString(),
                    locale,
                ).joinToString("|")
                if (prefs.getString(template.key, null) == fingerprint) return@forEach
                try {
                    val views = WidgetPreviewRenderer.views(
                        context = appContext,
                        template = template,
                        widthDp = template.defaultWidthDp,
                        heightDp = template.defaultHeightDp,
                        config = WidgetInstanceConfig(),
                        sample = true,
                    )
                    android.appwidget.AppWidgetManager.getInstance(appContext).setWidgetPreview(
                        template.component(appContext),
                        android.appwidget.AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN,
                        views,
                    )
                    prefs.edit().putString(template.key, fingerprint).apply()
                } catch (error: Exception) {
                    // 系统限流/launcher 不支持时只放弃本次；下次冷启动会再试。
                    Log.w(TAG, "Failed to publish preview for ${template.key}", error)
                }
            }
        }.start()
    }
}
