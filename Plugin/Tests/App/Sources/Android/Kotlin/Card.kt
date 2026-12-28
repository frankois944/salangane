package io.github.frankois944.salangane.tests

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.view.MotionEvent
import android.view.View

/** A view of the app, of one color, which says what it hears. */
@SuppressLint("ViewConstructor")
class Card(context: Context, private val name: String) : View(context) {
    private var color = 0
    private var side = 0f
    private var keeps = false
    private var action: (() -> Unit)? = null
    init { count++ }

    fun show(color: Int) { this.color = color; invalidate() }
    /** The view asks for this size by itself, in points. */
    fun grow(side: Float) { this.side = side; requestLayout() }
    fun keepFingers() { keeps = true }
    fun onTap(action: () -> Unit) { this.action = action }
    fun release() { count--; Received.add("released $name") }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val wanted = (side * resources.displayMetrics.density).toInt()
        setMeasuredDimension(if (side > 0) resolveSize(wanted, widthSpec) else getDefaultSize(0, widthSpec), if (side > 0) resolveSize(wanted, heightSpec) else getDefaultSize(0, heightSpec))
    }
    override fun onDraw(canvas: Canvas) = canvas.drawColor(color)

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val density = resources.displayMetrics.density
        val what = when (event.actionMasked) { MotionEvent.ACTION_DOWN -> "down"; MotionEvent.ACTION_POINTER_DOWN -> "second down"; MotionEvent.ACTION_POINTER_UP -> "second up"; MotionEvent.ACTION_UP -> "up"; MotionEvent.ACTION_CANCEL -> "cancel"; else -> "move" }
        if (what == "down" && keeps) parent.requestDisallowInterceptTouchEvent(true)
        if (what == "cancel") Received.add("card $name cancel")
        else if (what != "move") Received.add("card $name $what ${Math.round(event.getX(event.actionIndex) / density)} ${Math.round(event.getY(event.actionIndex) / density)} of ${event.pointerCount}")
        if (what == "up") action?.invoke()
        return true
    }
    internal companion object { /** Those not released yet. */ @Volatile var count = 0 }
}
/** Not a view. */
class Stone
