package io.github.frankois944.salangane

import android.content.Context
import android.content.res.Configuration
import android.content.res.Resources
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.drawable.Drawable
import android.util.LruCache
import android.util.Log
import kotlin.math.hypot
import kotlin.math.roundToInt

/**
 * The images of the app's asset catalogs, which the build turned into drawables. `salangane_images`, in its resources, says which drawable has which name.
 *
 * Android chooses the file for the density and the size of the device; the theme is asked for by Swift, which can change it for a part of the page only.
 */
internal class Images(private val context: Context) {
    /** `drawing`: for an image that was an SVG, and has no pixels. */
    private class Entry(val resources: Resources, val drawable: Int, val drawing: Drawable?)
    private val names: Map<String, Int> = context.resources.getStringArray(R.array.salangane_images).withIndex().associate { it.value to it.index }
    private val templates = context.resources.getIntArray(R.array.salangane_templates)
    private val themes = HashMap<Boolean, Resources>()
    private val entries = ArrayList<Entry>()
    private val known = HashMap<Pair<String, Boolean>, FloatArray>()
    /** `isShape`: only the shape is kept, to be tinted. `width`, `height`: the size of a drawing on the screen, in dots; 0 for the others, decoded once. */
    private data class Key(val id: Int, val isShape: Boolean, val width: Int, val height: Int)
    /** What was decoded or drawn, up to a quarter of the app's memory. */
    private val bitmaps = object : LruCache<Key, Bitmap>((Runtime.getRuntime().maxMemory() / 4 / 1024).toInt()) {
        override fun sizeOf(key: Key, value: Bitmap) = value.allocationByteCount / 1024 + 1
    }
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val matrix = Matrix()
    private val values = FloatArray(9)

    /** Its number, its width and height in points, and 1 if its catalog says that it is only a shape. Nothing is decoded yet. */
    fun find(name: String, isDark: Boolean): FloatArray? {
        known[name to isDark]?.let { return it }
        val index = names[name]
        if (index == null) { Log.w(TAG, "Missing image: $name"); return null }
        val resources = themes.getOrPut(isDark) { themed(isDark) }
        val drawables = resources.obtainTypedArray(R.array.salangane_drawables)
        val drawable = drawables.getResourceId(index, 0)
        drawables.recycle()
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true; inScaled = false }
        BitmapFactory.decodeResource(resources, drawable, size)
        val drawing = if (size.outWidth > 0) null else themed(isDark, DRAWINGS).getDrawable(drawable, null)
        entries += Entry(resources, drawable, drawing)
        // A drawable of 320 dots per inch has two of them in a point.
        val scale = (if (drawing == null) size.inDensity else DRAWINGS) / 160f
        return floatArrayOf(entries.size.toFloat(), (drawing?.intrinsicWidth ?: size.outWidth) / scale, (drawing?.intrinsicHeight ?: size.outHeight) / scale, templates[index].toFloat()).also { known[name to isDark] = it }
    }

    private fun themed(isDark: Boolean, density: Int? = null): Resources {
        val configuration = Configuration(context.resources.configuration)
        if (density != null) configuration.densityDpi = density
        configuration.uiMode = configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv() or if (isDark) Configuration.UI_MODE_NIGHT_YES else Configuration.UI_MODE_NIGHT_NO
        return context.createConfigurationContext(configuration).resources
    }

    /** `tint`: what fills its shape, a color or a gradient. */
    fun draw(canvas: Canvas, id: Int, box: RectF, tint: Paint?) {
        val entry = entries[id - 1]
        val key = if (entry.drawing == null) Key(id, tint != null, 0, 0) else {
            // Even turned, it takes this many dots.
            @Suppress("DEPRECATION") canvas.getMatrix(matrix)
            matrix.getValues(values)
            Key(id, tint != null, dots(box.width() * hypot(values[Matrix.MSCALE_X], values[Matrix.MSKEW_Y])), dots(box.height() * hypot(values[Matrix.MSKEW_X], values[Matrix.MSCALE_Y])))
        }
        val bitmap = bitmaps[key] ?: ((if (entry.drawing == null) decoded(entry) else drawn(entry.drawing, key.width, key.height)) ?: return)
            .let { if (key.isShape) it.extractAlpha() else it }
            // Shown much smaller than it is, it would be full of holes.
            .also { it.setHasMipMap(entry.drawing == null); bitmaps.put(key, it) }
        canvas.drawBitmap(bitmap, null, box, tint ?: paint)
    }

    private fun dots(size: Float) = size.roundToInt().coerceIn(1, LARGEST)

    /** Nothing when it cannot be read: the build says it, but the app can replace a drawable by its own. */
    private fun decoded(entry: Entry): Bitmap? = BitmapFactory.decodeResource(entry.resources, entry.drawable, BitmapFactory.Options().apply { inScaled = false })

    /** Once per size: Android only keeps one for each drawing, and would reduce it roughly when a page shows it larger elsewhere. */
    private fun drawn(drawing: Drawable, width: Int, height: Int): Bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also {
        drawing.setBounds(0, 0, width, height)
        drawing.draw(Canvas(it))
    }

    private companion object {
        /** Android rounds the size of a drawing to a whole number of dots: with four in a point, half a point is right. */
        const val DRAWINGS = 640
        /** In dots. Android itself draws them no larger. */
        const val LARGEST = 2048
    }
}
