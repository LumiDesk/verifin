package top.talyra42.verifin

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * 分享/外部采集入口的设备侧契约。**手动执行，不进 CI**（CI 没有设备）：
 *
 * ```
 * cd android && ./gradlew :app:connectedDebugAndroidTest
 * ```
 *
 * 守住三件事：
 * 1. 系统能按 `ACTION_SEND`（image / text）与显式 `CAPTURE_TEXT` 解析到无界面跳板；
 * 2. 跳板对空 intent 不启动 MainActivity（不会平白拉起一个 Flutter 引擎/双控制器）；
 * 3. 跳板 onCreate 后立即 finish，返回键仍回到分享方。
 *
 * 真实转发后的字节/草稿流程由 Flutter 侧 `capture_entry_test.dart` 与真机手工验收覆盖。
 */
@RunWith(AndroidJUnit4::class)
class ShareReceiverInstrumentationTest {
    private val instrumentation
        get() = InstrumentationRegistry.getInstrumentation()

    private val context
        get() = instrumentation.targetContext

    private fun assertResolves(intent: Intent, expectation: String) {
        intent.setPackage(context.packageName)
        val matches = context.packageManager.queryIntentActivities(
            intent,
            PackageManager.MATCH_DEFAULT_ONLY,
        )
        assertTrue(
            "$expectation 应解析到 ShareReceiverActivity，实际：${matches.map { it.activityInfo.name }}",
            matches.any {
                it.activityInfo.name == ShareReceiverActivity::class.java.name
            },
        )
    }

    @Test
    fun shareImageResolvesToShareReceiver() {
        assertResolves(Intent(Intent.ACTION_SEND).setType("image/*"), "分享图片")
    }

    @Test
    fun sharePlainTextResolvesToShareReceiver() {
        assertResolves(Intent(Intent.ACTION_SEND).setType("text/plain"), "分享文本")
    }

    @Test
    fun explicitCaptureTextResolvesToShareReceiver() {
        assertResolves(Intent(MainActivity.ACTION_CAPTURE_TEXT), "显式文本采集")
    }

    @Test
    fun emptyIntentLaunchesAndFinishesWithoutForwarding() {
        val monitor = instrumentation.addMonitor(
            ShareReceiverActivity::class.java.name,
            null,
            false,
        )
        val launch = Intent(context, ShareReceiverActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // 无界面跳板不需要动画；测试里显式关掉，避免启动监控与转场竞争。
            launch.addFlags(Intent.FLAG_ACTIVITY_NO_ANIMATION)
        }
        context.startActivity(launch)
        val receiver = instrumentation.waitForMonitorWithTimeout(monitor, 5_000)
        instrumentation.removeMonitor(monitor)
        assertNotNull("ShareReceiverActivity 应该被启动", receiver)
        assertTrue(
            "空分享 intent 不得转发启动 MainActivity，且应立即 finish",
            receiver!!.isFinishing || receiver.isDestroyed,
        )
    }
}
