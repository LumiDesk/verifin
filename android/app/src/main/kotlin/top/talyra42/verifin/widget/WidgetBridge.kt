package top.talyra42.verifin.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import top.talyra42.verifin.MainActivity

/**
 * 桌面小组件的唯一 MethodChannel 适配器。
 *
 * 负责：共享状态读写、从 Dart 触发全量刷新、预览渲染、配置会话的 id/尺寸/真实 RemoteViews、
 * 以及配置完成时给 launcher 的 `RESULT_OK`。**不构造 Flutter Controller、不读账本库**。
 *
 * 与旧 `home_widget` 的通道方法保持同名/同语义，Dart 侧只换调用入口，不复制业务逻辑。
 */
class WidgetBridge(
    private val context: Context,
    private val activity: Activity? = null,
) {
    fun close() = Unit

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "widgetInstanceCounts" ->
                    result.success(WidgetTemplate.instanceCounts(context))

                "openApp" -> {
                    context.startActivity(
                        Intent(context, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(null)
                }

                "widgetConfigurationId" -> {
                    val id = activity?.intent?.getIntExtra(
                        AppWidgetManager.EXTRA_APPWIDGET_ID,
                        AppWidgetManager.INVALID_APPWIDGET_ID,
                    ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
                    result.success(id.takeIf { it > 0 })
                }

                "widgetConfigurationInfo" -> {
                    val id = requireWidgetId(call)
                    val info = requireNotNull(
                        AppWidgetManager.getInstance(context).getAppWidgetInfo(id),
                    ) { "Widget metadata unavailable" }
                    require(info.provider.packageName == context.packageName)
                    val template = WidgetTemplate.fromProvider(info.provider.className)
                    val size = WidgetUpdater.sizeFor(context, id, template)
                    result.success(
                        mapOf(
                            "widgetId" to id,
                            "template" to template.key,
                            "provider" to info.provider.className,
                            "widthDp" to size.widthDp,
                            "heightDp" to size.heightDp,
                        ),
                    )
                }

                "refreshWidgetInstance" -> {
                    val id = requireWidgetId(call)
                    WidgetUpdater.updateInstance(context, id)
                    WidgetScheduler.scheduleNextMidnight(context)
                    result.success(null)
                }

                "renderWidgetPreview" -> {
                    val template = WidgetTemplate.fromKey(
                        requireNotNull(call.argument<String>("template")),
                    ) ?: error("Unknown widget template")
                    val config = WidgetInstanceConfig(
                        bookId = call.argument<String>("bookId").orEmpty(),
                        appearance = WidgetAppearance.fromKey(call.argument<String>("appearance")),
                        surface = WidgetSurfaceStyle.fromKey(call.argument<String>("surface")),
                        opacity = (call.argument<Int>("opacity") ?: 100).coerceIn(0, 100),
                        accent = WidgetAccent.fromKey(call.argument<String>("accent")),
                        hideAmounts = call.argument<Boolean>("hideAmounts") ?: false,
                        trendDays = call.argument<Int>("trendDays") ?: 30,
                        budgetMetric = WidgetBudgetMetric.fromKey(
                            call.argument<String>("budgetMetric"),
                        ),
                        backgroundImage = call.argument<String>("backgroundImage").orEmpty(),
                    )
                    result.success(
                        WidgetPreviewRenderer.png(
                            context = context,
                            template = template,
                            widthDp = call.argument<Int>("widthDp") ?: template.defaultWidthDp,
                            heightDp = call.argument<Int>("heightDp") ?: template.defaultHeightDp,
                            config = config,
                            sample = call.argument<Boolean>("sample") ?: false,
                            widgetId = call.argument<Int>("widgetId"),
                        ),
                    )
                }

                "saveWidgetState" -> {
                    val snapshots = call.argument<String>("snapshots") ?: ""
                    val books = call.argument<String>("books") ?: "[]"
                    val locale = call.argument<String>("locale") ?: ""
                    result.success(
                        WidgetStorage.writeState(
                            WidgetStorage.prefs(context),
                            snapshots,
                            books,
                            locale,
                        ),
                    )
                }

                "updateWidgets" -> {
                    WidgetUpdater.updateAll(context)
                    WidgetScheduler.scheduleNextMidnight(context)
                    result.success(null)
                }

                "readWidgetBooks" ->
                    result.success(
                        WidgetStorage.prefs(context).getString(WIDGET_BOOKS_KEY, "[]"),
                    )

                "readWidgetLocale" ->
                    result.success(WidgetStorage.locale(WidgetStorage.prefs(context)))

                "readWidgetConfig" -> {
                    val id = requireWidgetId(call)
                    result.success(
                        WidgetStorage.prefs(context)
                            .getString("$WIDGET_CONFIG_PREFIX$id", null),
                    )
                }

                "writeWidgetConfig" -> {
                    val id = requireWidgetId(call)
                    val raw = requireNotNull(call.argument<String>("config"))
                    // 先校验形状，再按原始 JSON 写入，保留未来版本字段。
                    WidgetInstanceConfig.decode(raw) ?: error("Invalid widget config")
                    result.success(
                        WidgetStorage.saveConfig(WidgetStorage.prefs(context), id, raw),
                    )
                }

                "finishWidgetConfiguration" -> {
                    val target = requireNotNull(activity) { "No configuration activity" }
                    val id = target.intent?.getIntExtra(
                        AppWidgetManager.EXTRA_APPWIDGET_ID,
                        AppWidgetManager.INVALID_APPWIDGET_ID,
                    ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
                    require(id > 0) { "Invalid widget id" }
                    target.setResult(
                        Activity.RESULT_OK,
                        Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id),
                    )
                    target.finish()
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            Log.e("VeriFinWidgets", "Widget bridge failed: ${call.method}", error)
            result.error("WIDGET_BRIDGE_FAILED", "Widget operation unavailable", null)
        }
    }

    private fun requireWidgetId(call: MethodCall): Int {
        val id = requireNotNull(call.argument<Int>("widgetId"))
        require(id > 0) { "Invalid widget id" }
        val info = requireNotNull(AppWidgetManager.getInstance(context).getAppWidgetInfo(id))
        require(info.provider.packageName == context.packageName)
        return id
    }
}
