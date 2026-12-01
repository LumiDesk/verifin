package top.talyra42.verifin.widget

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color

/**
 * 组件视觉令牌。颜色与 `lib/app/app_theme.dart` 的卡片/文字/主色保持一致；后续
 * 实例级背景、强调色、透明度都从这里扩展，渲染层只认 [WidgetTheme]。
 */
data class WidgetTheme(
    val dark: Boolean,
    val surface: Int,
    val border: Int,
    val text: Int,
    val muted: Int,
    val accent: Int,
    val track: Int,
    val chartFill: Int,
    val opacity: Float,
) {
    companion object {
        private val light = WidgetTheme(
            dark = false,
            surface = 0xFFFFFFFF.toInt(),
            border = 0xFFE5E7EB.toInt(),
            text = 0xFF111827.toInt(),
            muted = 0xFF6B7280.toInt(),
            accent = 0xFF346EDB.toInt(),
            track = 0xFFE5E7EB.toInt(),
            chartFill = 0x20346EDB,
            opacity = 1f,
        )
        private val darkTheme = WidgetTheme(
            dark = true,
            surface = 0xFF1A1F27.toInt(),
            border = 0xFF30353D.toInt(),
            text = 0xFFF5F5F7.toInt(),
            muted = 0xFFB8C0CC.toInt(),
            accent = 0xFF346EDB.toInt(),
            track = 0xFF30353D.toInt(),
            chartFill = 0x40346EDB,
            opacity = 1f,
        )

        fun resolve(context: Context, config: WidgetInstanceConfig): WidgetTheme {
            val dark = when (config.appearance) {
                WidgetAppearance.LIGHT -> false
                WidgetAppearance.DARK -> true
                WidgetAppearance.SYSTEM ->
                    context.resources.configuration.uiMode and
                        Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
            }
            val surface = when (config.surface) {
                WidgetSurfaceStyle.DEFAULT -> if (dark) 0xFF1A1F27.toInt() else 0xFFFFFFFF.toInt()
                WidgetSurfaceStyle.SOFT -> if (dark) 0xFF232A35.toInt() else 0xFFF3F5F8.toInt()
            }
            val accent = when (config.accent) {
                WidgetAccent.ROYAL -> 0xFF346EDB.toInt()
                WidgetAccent.MINT -> 0xFF12B8A6.toInt()
                WidgetAccent.AMBER -> 0xFFD97706.toInt()
                WidgetAccent.INDIGO -> 0xFF4F46E5.toInt()
            }
            val base = if (dark) darkTheme else light
            return base.copy(
                surface = surface,
                accent = accent,
                chartFill = withAlpha(accent, if (dark) 0.25f else 0.13f),
                opacity = config.opacity.fraction,
            )
        }

        fun of(dark: Boolean): WidgetTheme = if (dark) darkTheme else light
    }
}

/** 组件尺寸（dp）。渲染层只根据这两个值决定字号、环和曲线高度。 */
data class WidgetSize(val widthDp: Int, val heightDp: Int) {
    val isCompact: Boolean get() = widthDp < 150 || heightDp < 130
    val isTall: Boolean get() = heightDp > widthDp * 1.2f
}

/** Android 系统色值工具：保证 alpha 只作用于背景/曲线，不误伤文字。 */
internal fun withAlpha(color: Int, alpha: Float): Int = Color.argb(
    (alpha.coerceIn(0f, 1f) * 255f).toInt(),
    Color.red(color),
    Color.green(color),
    Color.blue(color),
)
