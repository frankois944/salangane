package io.github.frankois944.salangane

import android.content.res.AssetManager
import android.graphics.Canvas
import android.graphics.Typeface
import android.os.Build
import android.text.Layout
import android.text.SpannableString
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import android.text.style.MetricAffectingSpan
import android.util.Log
import kotlin.math.ceil

/** Measures and draws texts. Swift only keeps their number and size. */
internal class Texts(private val assets: AssetManager) {
    private class Entry(val layout: Layout, val offset: Float)
    private val entries = HashMap<Int, Entry>()
    private val fonts = HashMap<Int, Typeface>()
    private val customFonts = HashMap<Int, Typeface>()
    private var last = 0

    /** `runs`, for each run: its length, size, weight, style and color. A negative width: as much as needed. */
    fun measure(text: String, runs: IntArray, width: Float, lines: Int, alignment: Int): FloatArray {
        val rich = SpannableString(text)
        var start = 0
        val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG or TextPaint.SUBPIXEL_TEXT_FLAG or TextPaint.LINEAR_TEXT_FLAG)
        for (i in runs.indices step 5) {
            val style = Style(Float.fromBits(runs[i + 1]), font(runs[i + 2], runs[i + 3]), runs[i + 3] and 2 != 0, runs[i + 4])
            if (i == 0) style.updateMeasureState(paint)
            if (runs[i] > 0) rich.setSpan(style, start, start + runs[i], Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            start += runs[i]
        }
        val natural = ceil(Layout.getDesiredWidth(rich, paint)).toInt()
        val space = if (width < 0) natural else minOf(natural, width.toInt()).coerceAtLeast(1)
        val layout = StaticLayout.Builder.obtain(rich, 0, rich.length, paint, space)
            .setAlignment(when (alignment) { 0 -> Layout.Alignment.ALIGN_NORMAL; 1 -> Layout.Alignment.ALIGN_CENTER; else -> Layout.Alignment.ALIGN_OPPOSITE })
            .setIncludePad(false)
            .setMaxLines(if (lines > 0) lines else Int.MAX_VALUE)
            .setEllipsize(if (lines > 0) TextUtils.TruncateAt.END else null)
            .build()
        val lastLine = layout.lineCount - 1
        var left = Float.MAX_VALUE
        var right = 0f
        for (line in 0..lastLine) { left = minOf(left, layout.getLineLeft(line)); right = maxOf(right, layout.getLineRight(line)) }
        val isCut = lines > 0 && lastLine >= 0 && (layout.getEllipsisCount(lastLine) > 0 || layout.getLineEnd(lastLine) < text.length)
        last++
        entries[last] = Entry(layout, -left)
        return floatArrayOf(last.toFloat(), right - left, layout.height.toFloat(), layout.getLineBaseline(0).toFloat(), layout.getLineBaseline(lastLine).toFloat(), if (isCut) 1f else 0f)
    }

    /** A custom font is a file of the app, `assets/fonts/<name>.ttf` or `.otf`. Without it, the system font is used. */
    fun nameFont(id: Int, name: String) {
        val file = assets.list("fonts").orEmpty().firstOrNull { it.substringBeforeLast('.') == name }
        if (file == null) Log.w(TAG, "Missing font: $name") else customFonts[id] = Typeface.createFromAsset(assets, "fonts/$file")
    }

    fun forget(id: Int) { entries.remove(id) }

    fun draw(canvas: Canvas, id: Int, x: Float, y: Float, opacity: Float) {
        val text = entries[id] ?: return
        val layout = text.layout
        val layer = if (opacity < 0.999f) canvas.saveLayerAlpha(x, y, x + layout.width, y + layout.height, (opacity * 255).toInt()) else canvas.save()
        canvas.translate(x + text.offset, y)
        layout.draw(canvas)
        canvas.restoreToCount(layer)
    }

    fun font(weight: Int, style: Int): Typeface = fonts.getOrPut(weight + style * 1_024) {
        val custom = customFonts[style shr 8]
        val serif = style and 8 != 0
        val isItalic = style and 1 != 0
        if (Build.VERSION.SDK_INT >= 28) Typeface.create(custom ?: if (serif) Typeface.SERIF else Typeface.SANS_SERIF, weight, isItalic)
        else legacy(custom, serif, weight, isItalic)
    }

    /** Before Android 9, a weight cannot be requested by number: the system font has six, under separate names, and the others only have bold. */
    private fun legacy(custom: Typeface?, serif: Boolean, weight: Int, isItalic: Boolean): Typeface {
        val slant = if (isItalic) Typeface.ITALIC else Typeface.NORMAL
        if (custom == null && !serif) when {
            weight < 200 -> return Typeface.create("sans-serif-thin", slant)
            weight < 350 -> return Typeface.create("sans-serif-light", slant)
            weight in 450..549 -> return Typeface.create("sans-serif-medium", slant)
            weight >= 800 -> return Typeface.create("sans-serif-black", slant)
        }
        val bold = if (isItalic) Typeface.BOLD_ITALIC else Typeface.BOLD
        return Typeface.create(custom ?: if (serif) Typeface.SERIF else Typeface.SANS_SERIF, if (weight >= 550) bold else slant)
    }

    private class Style(val size: Float, val font: Typeface, val sameWidth: Boolean, val color: Int) : MetricAffectingSpan() {
        override fun updateMeasureState(p: TextPaint) {
            p.textSize = size
            p.typeface = font
            if (sameWidth) p.fontFeatureSettings = "tnum"
        }
        override fun updateDrawState(p: TextPaint) { updateMeasureState(p); p.color = color }
    }
}
