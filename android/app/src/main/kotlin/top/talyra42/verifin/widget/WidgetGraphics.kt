package top.talyra42.verifin.widget

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.RectF
import android.graphics.Shader
import android.util.Base64
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * 组件的两个图形叶子：预算环和迷你曲线。
 *
 * Glance 时代每次 render 固定画 720×240 / 192×192；现在按实际落格尺寸画，既减少
 * 位图内存（Android 17 对 RemoteViews 有 `6 * width * height` 上限），也避免宽组件
 * 上的线条被拉粗/拉细。
 */
object WidgetGraphics {
    fun ring(usage: Float, sizePx: Int, theme: WidgetTheme): Bitmap {
        val size = sizePx.coerceIn(48, 320)
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val stroke = max(3f, size * 0.09f)
        val inset = stroke / 2f + 1f
        val bounds = RectF(inset, inset, size - inset, size - inset)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeCap = Paint.Cap.ROUND
            color = theme.track
        }
        canvas.drawOval(bounds, paint)
        paint.color = theme.accent
        canvas.drawArc(
            bounds,
            -90f,
            usage.coerceIn(0f, 1f) * 360f,
            false,
            paint,
        )
        return bitmap
    }

    fun sparkline(
        points: List<Float>,
        widthPx: Int,
        heightPx: Int,
        theme: WidgetTheme,
    ): Bitmap {
        val width = widthPx.coerceIn(40, 2400)
        val height = heightPx.coerceIn(32, 1200)
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        if (points.size < 2) return bitmap
        val canvas = Canvas(bitmap)
        var low = points.minOrNull() ?: 0f
        var high = points.maxOrNull() ?: 1f
        if (high - low < 0.0001f) {
            low -= 1f
            high += 1f
        }
        val padding = max(2f, height * 0.04f)
        val line = Path()
        points.forEachIndexed { index, value ->
            val x = index * (width - 1).toFloat() / (points.size - 1)
            val y = (height - padding) -
                (value - low) / (high - low) * (height - padding * 2f)
            if (index == 0) line.moveTo(x, y) else line.lineTo(x, y)
        }
        val fill = Path(line).apply {
            lineTo(width.toFloat(), height.toFloat())
            lineTo(0f, height.toFloat())
            close()
        }
        canvas.drawPath(
            fill,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                color = theme.chartFill
            },
        )
        canvas.drawPath(
            line,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                color = theme.accent
                strokeWidth = max(1.5f, width * 0.004f)
                strokeJoin = Paint.Join.ROUND
                strokeCap = Paint.Cap.ROUND
            },
        )
        return bitmap
    }

    /** 曲线/环的像素尺寸换算；组件宿主给的 dp 先乘 density。 */
    fun px(dp: Int, density: Float): Int = max(1, (dp * density).roundToInt())

    /** 实例背景 data URL -> 卡片大小的圆角位图；失败返回 null。 */
    fun background(dataUrl: String, widthPx: Int, heightPx: Int, radiusPx: Float): Bitmap? {
        if (dataUrl.isEmpty()) return null
        val comma = dataUrl.indexOf(',')
        if (comma < 0) return null
        val bytes = try {
            Base64.decode(dataUrl.substring(comma + 1), Base64.DEFAULT)
        } catch (_: IllegalArgumentException) {
            return null
        }
        val source = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
        if (source.width <= 0 || source.height <= 0) return null
        val width = widthPx.coerceIn(1, 2400)
        val height = heightPx.coerceIn(1, 1200)
        val scale = max(width.toFloat() / source.width, height.toFloat() / source.height)
        val scaledWidth = max(1, (source.width * scale).roundToInt())
        val scaledHeight = max(1, (source.height * scale).roundToInt())
        val scaled = Bitmap.createScaledBitmap(source, scaledWidth, scaledHeight, true)
        if (scaled !== source) source.recycle()
        // 背景图是 JPEG（没有 alpha），圆角只能靠「画布上未绘制的像素保持透明」实现。
        // 必须用带 alpha 的 ARGB_8888：RGB_565 的未绘制区域是不透明的纯黑，桌面上
        // 就表现为四个黑角。4 字节/像素仍在 RemoteViews 的位图尺寸预算内。
        val output = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(output)
        canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
        canvas.drawRoundRect(
            RectF(0f, 0f, width.toFloat(), height.toFloat()),
            radiusPx,
            radiusPx,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = BitmapShader(scaled, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            },
        )
        scaled.recycle()
        return output
    }
}
