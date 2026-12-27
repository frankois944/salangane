package io.github.frankois944.salangane

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.os.Build
import android.text.Layout
import android.text.SpannableString
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import android.text.style.LineHeightSpan
import android.text.style.MetricAffectingSpan
import android.util.Log
import kotlin.math.ceil
import kotlin.math.roundToInt

/** Measures and draws texts. Swift only keeps their number and size. */
internal class Texts(private val files: Fonts) {
    private class Entry(val layout: Layout, val offset: Float, val width: Float, val height: Float)
    private val entries = HashMap<Int, Entry>()
    private val fonts = HashMap<Int, Typeface>()
    private val customFonts = HashMap<Int, Fonts.Face>()
    private var last = 0

    /**
     * `runs`, for each run: its length, size, weight, style, color, and the distance Apple keeps between two of its lines, or 0. A negative width: as much as needed.
     *
     * Android counts in whole points, and Apple in thirds: everything is laid out [FINER] times larger, then drawn smaller.
     */
    fun measure(text: String, runs: IntArray, width: Float, lines: Int, alignment: Int): FloatArray {
        val rich = SpannableString(text)
        val heights = ArrayList<Run>()
        var start = 0
        val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG or TextPaint.SUBPIXEL_TEXT_FLAG or TextPaint.LINEAR_TEXT_FLAG)
        for (i in runs.indices step 6) {
            val size = Float.fromBits(runs[i + 1])
            val style = Style(size * FINER, font(runs[i + 2], runs[i + 3]), runs[i + 3] and 2 != 0, runs[i + 4])
            if (i == 0) style.updateMeasureState(paint)
            if (runs[i] > 0) rich.setSpan(style, start, start + runs[i], Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            start += runs[i]
            heights += run(start, size, style.font, customFonts.containsKey(runs[i + 3] shr 8), Float.fromBits(runs[i + 5]))
        }
        val lineHeights = Lines(heights)
        rich.setSpan(lineHeights, 0, rich.length, Spanned.SPAN_INCLUSIVE_INCLUSIVE)
        val natural = Layout.getDesiredWidth(rich, paint)
        // A text that is cut is followed by "…", which can need more room than the longest line.
        val room = ceil(natural).toInt() + 1 + if (lines > 0) (heights.maxOf { it.above } * 2 * FINER).toInt() else 0
        val space = when {
            width < 0 -> room
            width * FINER >= natural -> maxOf(ceil(natural).toInt() + 1, minOf(room, (width * FINER).toInt()))
            else -> (width * FINER).toInt().coerceAtLeast(1)
        }
        val layout = StaticLayout.Builder.obtain(rich, 0, rich.length, paint, space)
            .setAlignment(when (alignment) { 0 -> Layout.Alignment.ALIGN_NORMAL; 1 -> Layout.Alignment.ALIGN_CENTER; else -> Layout.Alignment.ALIGN_OPPOSITE })
            .setIncludePad(false)
            .setMaxLines(if (lines > 0) lines else Int.MAX_VALUE)
            .setEllipsize(if (lines > 0) TextUtils.TruncateAt.END else null)
            .build()
        val lastLine = layout.lineCount - 1
        // The space where a line was cut counts, as long as there is room for it.
        var widest = 0f
        for (line in 0..lastLine) widest = maxOf(widest, layout.getLineWidth(line))
        val shown = thirds(widest / FINER).let { if (width < 0) it else minOf(it, width) }
        val isCut = lines > 0 && lastLine >= 0 && (layout.getEllipsisCount(lastLine) > 0 || layout.getLineEnd(lastLine) < text.length)
        // The lines are aligned in a space that can be wider than what is shown.
        val isRightToLeft = layout.getParagraphDirection(0) == Layout.DIR_RIGHT_TO_LEFT
        val offset = when { alignment == 1 -> (shown - space / FINER) / 2; (alignment == 0) == isRightToLeft -> shown - space / FINER; else -> 0f }
        val place = lineHeights.place((0..lastLine).map { layout.getLineStart(it) to layout.getLineEnd(it) })
        last++
        entries[last] = Entry(layout, offset, shown, place.height)
        if (text.isEmpty()) return floatArrayOf(last.toFloat(), 0f, EMPTY_HEIGHT, EMPTY_BASELINE, EMPTY_BASELINE, 0f)
        return floatArrayOf(last.toFloat(), shown, place.height, place.first, place.last, if (isCut) 1f else 0f)
    }

    /** What a line needs above and under its baseline. The system font takes the place of Apple's, whatever its own letters need: a page then has the same heights. */
    private fun run(end: Int, size: Float, font: Typeface, isCustom: Boolean, distance: Float): Run {
        if (!isCustom) return Run(end, size * APPLE_ABOVE, size * APPLE_UNDER, if (distance > 0) distance - size * (APPLE_ABOVE + APPLE_UNDER) else 0f)
        val own = TextPaint().apply { textSize = size * FINER; typeface = font }.fontMetrics
        return Run(end, -own.ascent / FINER, own.descent / FINER, own.leading / FINER)
    }

    /** Up to where it goes in the text, then the heights above and under the baseline, and the space before the next line. */
    private class Run(val end: Int, val above: Float, val under: Float, val gap: Float)
    private class Place(val height: Float, val first: Float, val last: Float)

    /**
     * Gives each line the height of its largest run, and its baseline the place an iPhone draws it at: the top of the line goes up to a whole dot, then the baseline to the nearest one.
     * Where the next line starts is counted without rounding, otherwise a long text would drift.
     */
    private class Lines(private val runs: List<Run>) : LineHeightSpan {
        private var top = 0f

        private inline fun highest(start: Int, end: Int, value: (Run) -> Float): Float {
            var from = 0
            var highest = 0f
            for ((index, run) in runs.withIndex()) {
                // An empty last line has no letter: it is as high as what comes before.
                val isIn = if (start == end) index == runs.lastIndex else from < end && run.end > start && run.end > from
                if (isIn) highest = maxOf(highest, value(run))
                from = run.end
            }
            return highest
        }
        private fun baseline(top: Float, start: Int, end: Int) = ((thirds(top) + highest(start, end) { it.above }) * 3).roundToInt() / 3f
        private fun next(top: Float, start: Int, end: Int) = top + highest(start, end) { it.above } + highest(start, end) { it.under + it.gap }

        override fun chooseHeight(text: CharSequence, start: Int, end: Int, spanStart: Int, lineTop: Int, metrics: Paint.FontMetricsInt) {
            if (lineTop == 0) top = 0f
            val baseline = (baseline(top, start, end) * FINER).roundToInt()
            top = next(top, start, end)
            metrics.ascent = lineTop - baseline
            metrics.descent = (top * FINER).roundToInt() - baseline
            metrics.top = metrics.ascent
            metrics.bottom = metrics.descent
        }

        fun place(lines: List<Pair<Int, Int>>): Place {
            var top = 0f
            for ((start, end) in lines.dropLast(1)) top = next(top, start, end)
            val (start, end) = lines.last()
            val height = thirds(top + highest(start, end) { it.above } + highest(start, end) { it.under })
            return Place(height, baseline(0f, lines[0].first, lines[0].second), baseline(top, start, end))
        }
    }

    /** A custom font, by one of its names. Without it, the system font is used. */
    fun nameFont(id: Int, name: String) {
        val face = files.find(name)
        if (face == null) Log.w(TAG, "Missing font: $name") else customFonts[id] = face
    }

    fun forget(id: Int) { entries.remove(id) }

    fun draw(canvas: Canvas, id: Int, x: Float, y: Float, opacity: Float) {
        val text = entries[id] ?: return
        // Some letters go past their space.
        val layer = if (opacity < 0.999f) canvas.saveLayerAlpha(x - AROUND, y - AROUND, x + text.width + AROUND, y + text.height + AROUND, (opacity * 255).toInt()) else canvas.save()
        canvas.translate(x + text.offset, y)
        canvas.scale(1 / FINER, 1 / FINER)
        text.layout.draw(canvas)
        canvas.restoreToCount(layer)
    }

    /** `weight`: 0 for the one of a custom font, whatever it is. */
    fun font(weight: Int, style: Int): Typeface = fonts.getOrPut(weight + style * 1_024) {
        val serif = style and 8 != 0
        val isItalic = style and 1 != 0
        customFonts[style shr 8]?.let { return@getOrPut files.typeface(it, weight, style) }
        val normal = if (weight == 0) 400 else weight
        if (Build.VERSION.SDK_INT >= 28) Typeface.create(if (serif) Typeface.SERIF else Typeface.SANS_SERIF, normal, isItalic) else legacy(serif, normal, isItalic)
    }

    /** Before Android 9, a weight cannot be requested by number: the system font has six, under separate names, and the others only have bold. */
    private fun legacy(serif: Boolean, weight: Int, isItalic: Boolean): Typeface {
        val slant = if (isItalic) Typeface.ITALIC else Typeface.NORMAL
        if (!serif) when {
            weight < 200 -> return Typeface.create("sans-serif-thin", slant)
            weight < 350 -> return Typeface.create("sans-serif-light", slant)
            weight in 450..549 -> return Typeface.create("sans-serif-medium", slant)
            weight >= 800 -> return Typeface.create("sans-serif-black", slant)
        }
        val bold = if (isItalic) Typeface.BOLD_ITALIC else Typeface.BOLD
        return Typeface.create(if (serif) Typeface.SERIF else Typeface.SANS_SERIF, if (weight >= 550) bold else slant)
    }

    private class Style(val size: Float, val font: Typeface, val sameWidth: Boolean, val color: Int) : MetricAffectingSpan() {
        override fun updateMeasureState(p: TextPaint) {
            p.textSize = size
            p.typeface = font
            if (sameWidth) p.fontFeatureSettings = "tnum"
        }
        override fun updateDrawState(p: TextPaint) { updateMeasureState(p); p.color = color }
    }

    private companion object {
        /** Thirds of a point stay whole numbers. */
        const val FINER = 48f
        /** What Apple's system font needs above and under its baseline, for a size of 1. */
        const val APPLE_ABOVE = 1950 / 2048f
        const val APPLE_UNDER = 494 / 2048f
        /** Without a letter, Apple forgets the font. */
        const val EMPTY_HEIGHT = 14f
        const val EMPTY_BASELINE = 11f
        const val AROUND = 20f

        /** Rounded up to the third of a point, the dot of an iPhone. */
        fun thirds(value: Float) = ceil(value * 3 - 0.01f) / 3
    }
}
