package io.github.frankois944.salangane

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Matrix
import android.os.Build
import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import kotlin.math.roundToInt

/** What Swift calls to put a view in the page. The same names are in `SalanganeKotlin/AndroidViews.swift`. */
internal object AndroidViews {
    /** The page itself, not the app: views need its theme. */
    @JvmStatic fun context(): Any = HostedViews.page().context
    @JvmStatic fun add(view: Any): Int = HostedViews.page().add(view as? View ?: throw IllegalArgumentException("${view.javaClass.name} is not an Android view"))
}

/**
 * The views of Android in the middle of a page. Nothing here draws them by itself: `Drawings` does, when Swift's list says so.
 * They are therefore under, over, cut and see-through as the drawings around them, and never a frame late.
 *
 * They also have their real place on the screen, for what opens next to them, the keyboard and TalkBack.
 */
@SuppressLint("ViewConstructor")
internal class HostedViews(context: Context, onRequest: () -> Unit) : ViewGroup(context) {
    // Android's own constructor already asks for a layout.
    private val onRequest: (() -> Unit)? = onRequest
    /** Pixels in a point. Swift measures again when it changes: the size of the page can stay the same in points. */
    var scale = 1f
        set(value) { if (value != field) { field = value; for (index in 0 until childCount) getChildAt(index).requestLayout() } }
    /** What the fingers are doing now, for the time Swift decides who gets them. */
    private var event: MotionEvent? = null

    // For the shadows.
    init { clipChildren = false }

    fun add(view: View): Int {
        // Made once and given again, it still is in its old place.
        (view.parent as? ViewGroup)?.removeView(view)
        val holder = Holder(view)
        holders[++last] = holder
        addView(holder)
        return last
    }

    // Their size

    /** In points. Negative: nothing is offered. Without end, a view that takes everything answers so. */
    fun measure(id: Int, width: Float, height: Float): FloatArray {
        val holder = holders[id] ?: return FloatArray(2)
        val wanted = holder.view.layoutParams
        fun offer(side: Float, wanted: Int): Int {
            // A hundredth: a size already given in points must not lose a pixel on its way back.
            val room = if (side.isInfinite()) ENDLESS else (side * scale + 0.01f).toInt().coerceIn(0, ENDLESS)
            return when {
                wanted >= 0 -> MeasureSpec.makeMeasureSpec(wanted, MeasureSpec.EXACTLY)
                side < 0 -> MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
                else -> MeasureSpec.makeMeasureSpec(room, if (wanted == LayoutParams.MATCH_PARENT) MeasureSpec.EXACTLY else MeasureSpec.AT_MOST)
            }
        }
        holder.measure(offer(width, wanted.width), offer(height, wanted.height))
        fun points(side: Int) = if (side >= ENDLESS) Float.POSITIVE_INFINITY else side / scale
        return floatArrayOf(points(holder.measuredWidth), points(holder.measuredHeight))
    }

    /** Swift will ask for their size again. In the frame that follows the change, before Android draws. */
    fun sayResized() { for ((id, holder) in holders) if (holder.parent === this && holder.isLayoutRequested) Bridge.viewResized(id) }
    // A closed page loses its views once the new one is there: asking for a frame, it would swallow the first drawing of the new one.
    override fun requestLayout() { super.requestLayout(); if (current === this) onRequest?.invoke() }

    /** Nine numbers for each view: its own, the matrix from its points to those of the screen, its size. The views that are not there are hidden. */
    fun place(places: IntArray) {
        val shown = HashSet<Holder>()
        for (start in places.indices step 9) {
            val holder = holders[places[start]] ?: continue
            fun number(index: Int) = Float.fromBits(places[start + index])
            shown += holder
            holder.matrixValues.let { it[0] = number(1); it[3] = number(2); it[1] = number(3); it[4] = number(4); it[2] = number(5) * scale; it[5] = number(6) * scale }
            holder.put(holder.matrixValues[2].roundToInt(), holder.matrixValues[5].roundToInt(), (number(7) * scale).roundToInt().coerceAtLeast(0), (number(8) * scale).roundToInt().coerceAtLeast(0))
        }
        for (index in 0 until childCount) getChildAt(index).let { it.visibility = if (it in shown) VISIBLE else INVISIBLE }
    }

    // Between two frames, Android can lay them out again by itself: they stay where Swift put them.
    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        for (index in 0 until childCount) (getChildAt(index) as Holder).measureAgain()
        setMeasuredDimension(MeasureSpec.getSize(widthSpec), MeasureSpec.getSize(heightSpec))
    }
    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) { for (index in 0 until childCount) (getChildAt(index) as Holder).layoutAgain() }

    // Their drawing

    /** Not on their own: they would be on top of everything. */
    override fun dispatchDraw(canvas: Canvas) {}

    /** The canvas is in points, and already moved, cut and turned as what surrounds the view. */
    fun draw(canvas: Canvas, id: Int, x: Float, y: Float) {
        val holder = holders[id] ?: return
        if (holder.parent !== this || holder.visibility != VISIBLE) return
        canvas.save()
        canvas.translate(x, y)
        canvas.scale(1 / scale, 1 / scale)
        // On a whole pixel, where the view believes it is: its texts would be blurred otherwise.
        val values = holder.matrixValues
        if (values[0] == 1f && values[1] == 0f) canvas.translate(holder.left - values[2], holder.top - values[5])
        canvas.translate(-holder.left.toFloat(), -holder.top.toFloat())
        // Without it, Android draws no shadow.
        if (Build.VERSION.SDK_INT >= 29) canvas.enableZ()
        drawChild(canvas, holder, drawingTime)
        if (Build.VERSION.SDK_INT >= 29) canvas.disableZ()
        canvas.restore()
    }

    // Their fingers. Swift decides who gets each of them: only it knows what is on top, disabled or cut.

    override fun dispatchTouchEvent(event: MotionEvent) = false
    /** A view wants the page not to scroll under its fingers. */
    override fun requestDisallowInterceptTouchEvent(isKept: Boolean) = Bridge.keepFingers(isKept)

    /** `swift` hears of the event first: it can give a finger to a view, or take it back. */
    fun follow(event: MotionEvent, swift: () -> Unit) {
        this.event = event
        try { swift() } finally { this.event = null }
        when (event.actionMasked) {
            MotionEvent.ACTION_MOVE -> for (holder in touched()) holder.send(event, MotionEvent.ACTION_MOVE)
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> {
                val finger = event.getPointerId(event.actionIndex)
                for (holder in touched()) if (finger in holder.fingers) {
                    holder.send(event, if (holder.fingers.size == 1) MotionEvent.ACTION_UP else MotionEvent.ACTION_POINTER_UP, finger)
                    holder.fingers -= finger
                }
            }
        }
    }
    private fun touched() = (0 until childCount).map { getChildAt(it) as Holder }.filter { it.fingers.isNotEmpty() }

    fun give(id: Int, finger: Int): Boolean {
        val holder = holders[id] ?: return false
        val event = event ?: return false
        holder.fingers += finger
        if (holder.fingers.size > 1) { holder.send(event, MotionEvent.ACTION_POINTER_DOWN, finger); return true }
        holder.start = event.eventTime
        return holder.send(event, MotionEvent.ACTION_DOWN).also { if (!it) holder.fingers.clear() }
    }
    fun take(id: Int) { holders[id]?.cancel() }

    /** Around each view, so that its own visibility, size and place stay what the app makes of them. */
    inner class Holder(val view: View) : ViewGroup(context) {
        val fingers = LinkedHashSet<Int>()
        var start = 0L
        /** From its pixels to those of the screen. */
        val matrixValues = FloatArray(9).also { it[0] = 1f; it[4] = 1f; it[8] = 1f }
        private var x = 0
        private var y = 0
        private var w = 0
        private var h = 0

        // The view is cut at its edges, as everywhere on Android: one that fills its canvas would cover the page. Its shadow still goes past them.
        init { visibility = INVISIBLE; addView(view) }

        override fun onMeasure(widthSpec: Int, heightSpec: Int) {
            if (view.visibility == GONE) return setMeasuredDimension(0, 0)
            view.measure(widthSpec, heightSpec)
            setMeasuredDimension(view.measuredWidth, view.measuredHeight)
        }
        override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) { if (view.visibility != GONE) view.layout(0, 0, r - l, b - t) }

        fun put(x: Int, y: Int, w: Int, h: Int) {
            val isResized = w != this.w || h != this.h
            this.x = x; this.y = y; this.w = w; this.h = h
            measureAgain()
            // While the page scrolls, only the place changes: nothing inside has to be laid out again.
            if (isResized || isLayoutRequested || measuredWidth != width || measuredHeight != height) layoutAgain() else { offsetLeftAndRight(x - left); offsetTopAndBottom(y - top) }
        }
        fun measureAgain() = measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY))
        fun layoutAgain() = layout(x, y, x + w, y + h)

        /** Its own fingers only, in its own pixels. `finger`: the one that goes down or up. */
        fun send(event: MotionEvent, action: Int, finger: Int = -1): Boolean {
            val indices = (0 until event.pointerCount).filter { event.getPointerId(it) in fingers }
            if (indices.isEmpty()) return false
            val properties = Array(indices.size) { MotionEvent.PointerProperties().also { p -> event.getPointerProperties(indices[it], p) } }
            // On the screen first: some views follow the raw place of a finger.
            val dx = event.rawX - event.x
            val dy = event.rawY - event.y
            val places = Array(indices.size) { MotionEvent.PointerCoords().also { p -> event.getPointerCoords(indices[it], p); p.x += dx; p.y += dy } }
            val index = indices.indexOfFirst { event.getPointerId(it) == finger }.coerceAtLeast(0)
            val whole = if (action == MotionEvent.ACTION_POINTER_DOWN || action == MotionEvent.ACTION_POINTER_UP) action or (index shl MotionEvent.ACTION_POINTER_INDEX_SHIFT) else action
            val own = MotionEvent.obtain(start, event.eventTime, whole, indices.size, properties, places, event.metaState, event.buttonState, event.xPrecision, event.yPrecision, event.deviceId, event.edgeFlags, event.source, event.flags)
            val back = Matrix()
            Matrix().also { it.setValues(matrixValues) }.invert(back)
            back.preTranslate(-dx, -dy)
            own.transform(back)
            return dispatchTouchEvent(own).also { own.recycle() }
        }
        fun cancel() {
            if (fingers.isEmpty()) return
            fingers.clear()
            val event = MotionEvent.obtain(start, SystemClock.uptimeMillis(), MotionEvent.ACTION_CANCEL, 0f, 0f, 0)
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            dispatchTouchEvent(event)
            event.recycle()
        }
    }

    companion object {
        /** More than any screen, in pixels: the size of a view that takes all it is offered. The largest one Android keeps: one more, and `measuredWidth` answers 0. */
        private const val ENDLESS = View.MEASURED_SIZE_MASK
        /** The one Swift draws in. The page before it stops counting as soon as Android makes another, and none counts once the last one is closed. */
        @SuppressLint("StaticFieldLeak") var current: HostedViews? = null
        fun page() = current ?: error("No page yet: a view can only be made in makeView")
        // Shared between pages: Swift lets go of the views of the old one once the new one is there.
        private val holders = HashMap<Int, Holder>()
        private var last = 0

        fun remove(id: Int) {
            val holder = holders.remove(id) ?: return
            holder.cancel()
            (holder.parent as? ViewGroup)?.removeView(holder)
            holder.removeAllViews()
        }
    }
}
