package io.github.frankois944.salangane

import android.annotation.TargetApi
import android.graphics.BlendMode
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.RenderEffect
import android.graphics.RenderNode
import android.graphics.Shader
import kotlin.math.ceil

/**
 * What goes under a bar, blurred as an iPhone does it.
 *
 * Read on an iPhone, on the edges between black and white: two blurs on top of each other, one of 3.5 points that keeps the shapes, and one of 32 points that spreads the colors.
 * They only see what is behind the bar, and find it again, as in a mirror, past its edges. The last points of a bar are sharper: there, the first blur is only 1.5 points wide.
 */
@TargetApi(31)
internal class Glass {
    private val sharp = RenderNode("sharp")
    private val near = RenderNode("near")
    private val end = RenderNode("end")
    private val far = RenderNode("far")
    /** What is kept of the whole blur under the clock, of the sharper one at the end of a bar. */
    private val mask = Paint().apply { blendMode = BlendMode.DST_IN }
    private var scale = 0f
    private var height = 0
    private var fades = false

    /** `content` draws in pixels, from the corner of the area. Without a veil, the blur fades towards the bottom. */
    fun draw(canvas: Canvas, area: RectF, scale: Float, veil: Paint?, content: (Canvas) -> Unit) {
        val w = ceil(area.width() * scale).toInt()
        val h = ceil(area.height() * scale).toInt()
        if (w <= 0 || h <= 0) return
        if (scale != this.scale) {
            this.scale = scale
            height = 0
            near.setRenderEffect(blur(3.5f * scale))
            end.setRenderEffect(blur(1.5f * scale))
            far.setRenderEffect(blur(32 * scale))
            far.alpha = 0.64f
        }
        record(sharp, w, h, content)
        record(near, w, h) { it.drawRenderNode(sharp) }
        record(far, w, h) { it.drawRenderNode(sharp) }
        if (h != height || fades != (veil == null)) {
            height = h
            fades = veil == null
            mask.shader = if (veil == null) LinearGradient(0f, 0f, 0f, h.toFloat(), SHARES.map { (it * 255 + 0.5f).toInt() shl 24 }.toIntArray(), STOPS, Shader.TileMode.CLAMP)
                else LinearGradient(0f, h - 33 * scale, 0f, h - 21 * scale, 0, Color.BLACK, Shader.TileMode.CLAMP)
        }
        canvas.save()
        canvas.clipRect(area)
        canvas.translate(area.left, area.top)
        // The nodes are in pixels: in points, they would be blurred, then enlarged.
        canvas.scale(1 / scale, 1 / scale)
        // Together: the veil must see the colors once both blurs are mixed.
        canvas.saveLayer(0f, 0f, w.toFloat(), h.toFloat(), veil)
        canvas.drawRenderNode(near)
        if (veil != null) {
            record(end, w, h) { it.drawRenderNode(sharp) }
            canvas.saveLayer(0f, 0f, w.toFloat(), h.toFloat(), null)
            canvas.drawRenderNode(end)
            canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), mask)
            canvas.restore()
        }
        canvas.drawRenderNode(far)
        if (veil == null) canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), mask)
        canvas.restore()
        canvas.restore()
    }

    private fun record(node: RenderNode, w: Int, h: Int, content: (Canvas) -> Unit) {
        node.setPosition(0, 0, w, h)
        content(node.beginRecording())
        node.endRecording()
    }

    private companion object {
        /** Under the clock of an iPhone: how much of the blur is left, and at which height. */
        val SHARES = floatArrayOf(1f, 0.97f, 0.76f, 0.59f, 0.44f, 0.3f, 0.18f, 0.1f, 0.03f, 0f)
        val STOPS = floatArrayOf(0.16f, 0.32f, 0.48f, 0.58f, 0.65f, 0.71f, 0.77f, 0.84f, 0.9f, 0.97f)
        /** From the width of the blur, as in the books, to the "radius" Android expects. */
        fun blur(width: Float) = ((width - 0.5f) / 0.57735f).let { RenderEffect.createBlurEffect(it, it, Shader.TileMode.MIRROR) }
    }
}

/**
 * The veil of a bar: a part of the color of the page, the rest of what is behind it, a little lighter and with stronger colors.
 *
 * Read on an iPhone on eighteen plain pages, light and dark, whose colors it gives back within one or two levels out of 255.
 */
internal fun veil(page: Int, isDark: Boolean): Paint {
    val share = if (isDark) 0.6f else 0.5f
    val light = floatArrayOf(0.2126f, 0.7152f, 0.0722f)
    val under = floatArrayOf(Color.red(page).toFloat(), Color.green(page).toFloat(), Color.blue(page).toFloat())
    val gray = under.indices.map { under[it] * light[it] }.sum()
    val matrix = FloatArray(20)
    for (row in 0..2) {
        for (column in 0..2) matrix[row * 5 + column] = (1 - share) * ((if (row == column) STRENGTH else 0f) + (1 - STRENGTH) * light[column])
        matrix[row * 5 + 4] = 8 + share * (STRENGTH * under[row] + (1 - STRENGTH) * gray)
    }
    matrix[18] = 1f
    return Paint().apply { colorFilter = ColorMatrixColorFilter(ColorMatrix(matrix)) }
}
private const val STRENGTH = 1.25f
