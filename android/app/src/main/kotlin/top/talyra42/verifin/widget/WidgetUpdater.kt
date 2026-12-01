package top.talyra42.verifin.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import android.widget.RemoteViews
import java.util.Calendar

/** 读取实例当前尺寸；launcher 没给 options 时回退到模板的默认落格。 */
object WidgetUpdater {
    private const val TAG = "VeriFinWidgets"

    fun updateAll(context: Context) {
        WidgetTemplate.entries.forEach { template ->
            val ids = AppWidgetManager.getInstance(context)
                .getAppWidgetIds(template.component(context))
            if (ids.isNotEmpty()) updateIds(context, template, ids)
        }
    }

    fun updateIds(context: Context, template: WidgetTemplate, ids: IntArray) {
        ids.forEach { id ->
            try {
                updateInstance(context, id, template)
            } catch (error: Exception) {
                Log.w(TAG, "Failed to update widget $id (${template.key})", error)
            }
        }
    }

    fun updateInstance(context: Context, id: Int, template: WidgetTemplate? = null) {
        val manager = AppWidgetManager.getInstance(context)
        val info = manager.getAppWidgetInfo(id) ?: return
        val resolved = template ?: WidgetTemplate.fromProvider(info.provider.className)
        val views = viewsFor(context, id, resolved)
        manager.updateAppWidget(id, views)
    }

    fun viewsFor(context: Context, id: Int, template: WidgetTemplate): RemoteViews {
        val prefs = WidgetStorage.prefs(context)
        val config = WidgetStorage.config(prefs, id)
        val display = WidgetStorage.display(context, template, config, prefs = prefs)
        return WidgetViews.build(
            context = context,
            template = template,
            display = display,
            size = sizeFor(context, id, template),
            config = config,
            widgetId = id,
        )
    }

    fun sizeFor(context: Context, id: Int, template: WidgetTemplate): WidgetSize {
        val options = AppWidgetManager.getInstance(context).getAppWidgetOptions(id)
        val width = options
            .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
            .takeIf { it > 0 }
            ?.coerceIn(100, 600)
            ?: template.defaultWidthDp
        val height = options
            .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
            .takeIf { it > 0 }
            ?.coerceIn(56, 400)
            ?: template.defaultHeightDp
        return WidgetSize(widthDp = width, heightDp = height)
    }

    /** 预览/配置页没有桌面 options 时的默认尺寸。 */
    fun previewSize(template: WidgetTemplate): WidgetSize =
        WidgetSize(template.defaultWidthDp, template.defaultHeightDp)
}

/**
 * 每天本地午夜刷新一次，让「今日支出」归零、把组件从昨天的快照里拉出来，并让本周/本月
 * 指标在跨周/跨月时进入同步态。
 *
 * 不要求精确闹钟权限：widget 不需要准点，`setAndAllowWhileIdle` 在 Doze 下会被延迟，
 * 但今日支出在每次渲染时也会按快照日期兜底归零，周/月由渲染层按快照日期判断是否跨期。
 * 开机/应用更新后由 [WidgetUpdateReceiver] 重新安排。
 */
object WidgetScheduler {
    const val ACTION_UPDATE_ALL = "top.talyra42.verifin.action.WIDGET_UPDATE_ALL"
    private const val REQUEST_CODE = 710042

    fun scheduleNextMidnight(context: Context) {
        val alarm = context.getSystemService(AlarmManager::class.java) ?: return
        val instanceCount = WidgetTemplate.entries.sumOf {
            AppWidgetManager.getInstance(context)
                .getAppWidgetIds(it.component(context)).size
        }
        val pendingIntent = pendingIntent(context)
        if (instanceCount == 0) {
            alarm.cancel(pendingIntent)
            return
        }
        val next = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 5)
            set(Calendar.MILLISECOND, 0)
        }
        alarm.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            next.timeInMillis,
            pendingIntent,
        )
    }

    fun cancel(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(pendingIntent(context))
    }

    private fun pendingIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        REQUEST_CODE,
        Intent(context, WidgetUpdateReceiver::class.java).setAction(ACTION_UPDATE_ALL),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

/** 午夜闹钟与开机/升级后的重排入口。 */
class WidgetUpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            WidgetScheduler.ACTION_UPDATE_ALL -> {
                WidgetUpdater.updateAll(context)
                WidgetScheduler.scheduleNextMidnight(context)
            }
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                WidgetUpdater.updateAll(context)
                WidgetScheduler.scheduleNextMidnight(context)
            }
            Intent.ACTION_CONFIGURATION_CHANGED -> {
                // 深浅色 / 字体缩放 / 语言变化不一定会让 Launcher 主动 onUpdate；
                // 用系统配置广播重渲染，避免 appearance=system 的实例停在旧主题。
                WidgetUpdater.updateAll(context)
            }
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED" ->
                WidgetScheduler.scheduleNextMidnight(context)
        }
    }
}
