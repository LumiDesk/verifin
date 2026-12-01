package top.talyra42.verifin

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import top.talyra42.verifin.widget.WidgetBridge

/**
 * 每个编辑会话独立引擎；不构造第二个 Controller，也不读写账本数据库。
 *
 * 配置是**强制**的（provider 不再声明 `configuration_optional`）：宿主在添加组件时拉起
 * 本页，只有用户保存后 [WidgetBridge.finishWidgetConfiguration] 才把结果改成 RESULT_OK；
 * 直接返回/关闭会保持 onCreate 里预先设置的 RESULT_CANCELED，宿主据此丢弃该组件。
 */
class WidgetConfigurationActivity : FlutterActivity() {
    private var widgetBridge: WidgetBridge? = null

    override fun getDartEntrypointFunctionName(): String = "configureMain"

    override fun onCreate(savedInstanceState: Bundle?) {
        val appWidgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        )
        val info = AppWidgetManager.getInstance(this).getAppWidgetInfo(appWidgetId)
        if (info == null || info.provider.packageName != packageName) {
            setResult(Activity.RESULT_CANCELED)
            super.onCreate(savedInstanceState)
            finish()
            return
        }
        setResult(
            Activity.RESULT_CANCELED,
            Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId),
        )
        super.onCreate(savedInstanceState)
        if (AppLockPreferences.isEnabled(this)) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        widgetBridge = WidgetBridge(this, this)
        MethodChannel(engine.dartExecutor.binaryMessenger, "verifin/app")
            .setMethodCallHandler { call, result -> widgetBridge!!.handle(call, result) }
    }

    override fun onDestroy() {
        widgetBridge?.close()
        super.onDestroy()
    }
}
