package io.github.frankois944.salangane

import android.graphics.BlendMode
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Region
import android.graphics.Shader
import android.os.Build

/** Replays the list of drawings Swift prepares. Floating-point numbers keep their bits in it (`Renderer`, in `Host.swift`). */
internal class Drawings(private val texts: Texts, private val images: Images, private val views: HostedViews) {
    private var words = IntArray(0)
    private var position = 0
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    /** The state of the canvas before each `save`: a drawing can need two of them. */
    private val saves = ArrayList<Int>()
    private val layer = Paint()
    private val matrix = Matrix()
    private val values = FloatArray(9).also { it[8] = 1f }
    private val box = RectF()

    /** A path already seen is redrawn much faster: the graphics card keeps it. */
    private class Cache<T : Any>(private val capacity: Int) : LinkedHashMap<Long, T>(capacity, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Long, T>) = size > capacity
    }
    private val paths = Cache<Path>(3_000)
    private val gradients = Cache<Shader>(600)
    private val blurs = Cache<BlurMaskFilter>(40)
    /** One for each bar of the page: they stay from one frame to the next. */
    private val glasses = mutableListOf<Glass>()
    private var usedGlasses = 0
    private val veils = Cache<Paint>(20)
    private var scale = 1f

    private fun int() = words[position++]
    private fun number() = Float.fromBits(words[position++])
    private fun fingerprint(start: Int, end: Int): Long {
        var h = -3750763034362895579L
        for (i in start until end) h = (h xor words[i].toLong()) * 1099511628211L + (h ushr 29)
        return h
    }

    /** `from`: the first word of the drawings. `scale`: how many pixels in one point. */
    fun replay(canvas: Canvas, list: IntArray, from: Int, scale: Float) {
        words = list
        position = from
        saves.clear()
        this.scale = scale
        usedGlasses = 0
        play(canvas, words.size)
    }

    private fun play(canvas: Canvas, end: Int) {
        while (position < end) when (int()) {
            1 -> saves += canvas.save()
            2 -> canvas.restoreToCount(saves.removeAt(saves.lastIndex))
            3 -> {
                values[0] = number(); values[3] = number(); values[1] = number(); values[4] = number(); values[2] = number(); values[5] = number()
                matrix.setValues(values)
                canvas.concat(matrix)
            }
            4 -> if (int() == 1) cutOut(canvas, path(false)) else {
                if (words[position] == 1) { position++; readBox(); canvas.clipRect(box) } else canvas.clipPath(path(false))
            }
            5 -> {
                layer.alpha = (number().coerceIn(0f, 1f) * 255 + 0.5f).toInt()
                saves += canvas.saveCount
                // 1: multiplied with what is under it. 2: apart, for what is mixed inside.
                val way = int()
                if (Build.VERSION.SDK_INT >= 29) layer.blendMode = if (way == 1) BlendMode.MULTIPLY else null
                else if (way == 1) {
                    // The old multiply also multiplies the transparency, and would erase everything around the drawing: white changes nothing there.
                    canvas.saveLayer(null, OLD_MULTIPLY)
                    canvas.drawColor(-1)
                }
                // The old multiply erases what has nothing under it: before Android 10, the page stays there.
                if (way == 2 && Build.VERSION.SDK_INT < 29) canvas.save() else canvas.saveLayer(null, layer)
            }
            6 -> {
                paint.style = Paint.Style.FILL
                readPaint()
                readBlur()
                val evenOdd = int() == 1
                drawShape(canvas, evenOdd)
            }
            7 -> {
                paint.style = Paint.Style.STROKE
                readPaint()
                readBlur()
                paint.strokeWidth = number()
                paint.strokeCap = CAPS[int()]
                paint.strokeJoin = JOINS[int()]
                paint.strokeMiter = number()
                val count = int()
                if (count > 0) {
                    // Android wants an even number of dashes.
                    val dashes = FloatArray(if (count % 2 == 0) count else count * 2)
                    for (i in 0 until count) { dashes[i] = number(); if (count % 2 == 1) dashes[i + count] = dashes[i] }
                    paint.pathEffect = DashPathEffect(dashes, number())
                } else { position++; paint.pathEffect = null }
                drawShape(canvas, false)
                paint.pathEffect = null
            }
            8 -> texts.draw(canvas, int(), number(), number(), number())
            9 -> {
                val id = int()
                readBox()
                val isTinted = int() == 1
                if (isTinted) { paint.style = Paint.Style.FILL; paint.maskFilter = null; readPaint() }
                images.draw(canvas, id, box, if (isTinted) paint else null)
            }
            10 -> {
                val area = RectF(number(), number(), number(), number())
                // 0: a bar on a light page. 1: on a dark one. 2: the clock, without a veil.
                val kind = int()
                val page = int()
                val count = int()
                val start = position
                play(canvas, start + count)
                val veil = if (kind == 2) null else veils.getOrPut((page.toLong() shl 1) + kind) { veil(page, kind == 1) }
                val again = { other: Canvas -> other.drawColor(page); position = start; play(other, start + count) }
                // Only the graphics card can blur, since Android 12. Elsewhere, what is under a bar stays sharp behind its veil.
                if (Build.VERSION.SDK_INT >= 31 && canvas.isHardwareAccelerated) {
                    if (usedGlasses == glasses.size) glasses += Glass()
                    glasses[usedGlasses++].draw(canvas, area, scale, veil) { it.scale(scale, scale); it.translate(-area.left, -area.top); again(it) }
                } else if (veil != null) {
                    canvas.save()
                    canvas.clipRect(area)
                    canvas.saveLayer(area, veil)
                    again(canvas)
                    canvas.restore()
                    canvas.restore()
                }
            }
            11 -> views.draw(canvas, int(), number(), number())
            else -> error("Unknown drawing at word ${position - 1}")
        }
    }

    /** No longer draw inside this path. Before Android 8 there is only the old function, forbidden since Android 9. */
    private fun cutOut(canvas: Canvas, path: Path) {
        if (Build.VERSION.SDK_INT >= 26) canvas.clipOutPath(path) else @Suppress("DEPRECATION") canvas.clipPath(path, Region.Op.DIFFERENCE)
    }

    private fun readBox() { box.set(number(), number(), number(), number()) }

    /** A rectangle or a circle does not need a path. */
    private fun drawShape(canvas: Canvas, evenOdd: Boolean) {
        when (words[position]) {
            1 -> { position++; readBox(); canvas.drawRect(box, paint) }
            2 -> { position++; readBox(); val x = number(); canvas.drawRoundRect(box, x, number(), paint) }
            3 -> { position++; readBox(); canvas.drawOval(box, paint) }
            else -> canvas.drawPath(path(evenOdd), paint)
        }
    }

    private fun readPaint() {
        val start = position
        when (val kind = int()) {
            0 -> { paint.shader = null; paint.color = int() }
            else -> {
                position += if (kind == 1) 4 else 3
                val count = int()
                position += count * 2
                paint.color = -0x1000000
                paint.shader = gradients.getOrPut(fingerprint(start, position)) {
                    val stops = FloatArray(count) { Float.fromBits(words[position - count * 2 + it * 2]) }
                    val colors = IntArray(count) { words[position - count * 2 + it * 2 + 1] }
                    fun f(i: Int) = Float.fromBits(words[start + 1 + i])
                    if (count < 2) LinearGradient(0f, 0f, 1f, 0f, colors.firstOrNull() ?: 0, colors.firstOrNull() ?: 0, Shader.TileMode.CLAMP)
                    else if (kind == 1) LinearGradient(f(0), f(1), f(2), f(3), colors, stops, Shader.TileMode.CLAMP)
                    else RadialGradient(f(0), f(1), f(2).coerceAtLeast(0.01f), colors, stops, Shader.TileMode.CLAMP)
                }
            }
        }
    }

    private fun readBlur() {
        val bits = words[position]
        val radius = number()
        paint.maskFilter = if (radius > 0) blurs.getOrPut(bits.toLong()) { BlurMaskFilter(radius * 1.7f, BlurMaskFilter.Blur.NORMAL) } else null
    }

    private fun path(evenOdd: Boolean): Path {
        val start = position
        skip()
        val end = position
        return paths.getOrPut(fingerprint(start, end) * 2 + if (evenOdd) 1 else 0) {
            position = start
            Path().also { read(it); if (evenOdd) it.fillType = Path.FillType.EVEN_ODD; position = end }
        }
    }
    private fun skip() {
        when (int()) {
            0 -> repeat(int()) { val step = STEPS[int()]; position += step }
            1, 3 -> position += 4
            2 -> position += 6
            else -> repeat(int()) { skip() }
        }
    }
    private fun read(path: Path) {
        when (val kind = int()) {
            0 -> repeat(int()) {
                when (int()) {
                    0 -> path.moveTo(number(), number())
                    1 -> path.lineTo(number(), number())
                    2 -> path.quadTo(number(), number(), number(), number())
                    3 -> path.cubicTo(number(), number(), number(), number(), number(), number())
                    else -> path.close()
                }
            }
            1 -> { readBox(); path.addRect(box, Path.Direction.CW) }
            2 -> { readBox(); path.addRoundRect(box, number(), number(), Path.Direction.CW) }
            3 -> { readBox(); path.addOval(box, Path.Direction.CW) }
            else -> repeat(int()) { index ->
                if (index == 0) read(path)
                else path.op(Path().also { read(it) }, if (kind == 4) Path.Op.UNION else Path.Op.DIFFERENCE)
            }
        }
    }

    private companion object {
        val OLD_MULTIPLY = Paint().apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.MULTIPLY) }
        val CAPS = arrayOf(Paint.Cap.BUTT, Paint.Cap.ROUND, Paint.Cap.SQUARE)
        val JOINS = arrayOf(Paint.Join.MITER, Paint.Join.ROUND, Paint.Join.BEVEL)
        val STEPS = intArrayOf(2, 2, 4, 6, 0)
    }
}
