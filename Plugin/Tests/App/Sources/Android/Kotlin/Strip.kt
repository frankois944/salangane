package io.github.frankois944.salangane.tests

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.view.MotionEvent
import android.view.View
import android.widget.HorizontalScrollView

/** A component of Android that scrolls across by itself, and says what happens to it: 3000 points wide, blue then red from the 400th. */
@SuppressLint("ViewConstructor")
class Strip(context: Context) : HorizontalScrollView(context) {
    private val density = resources.displayMetrics.density
    init {
        made++
        current = this
        isHorizontalScrollBarEnabled = false
        addView(object : View(context) {
            override fun onMeasure(widthSpec: Int, heightSpec: Int) = setMeasuredDimension((3000 * density).toInt(), getDefaultSize(0, heightSpec))
            override fun onDraw(canvas: Canvas) { canvas.drawColor(Color.RED); canvas.clipRect(0f, 0f, 400 * density, height.toFloat()); canvas.drawColor(Color.BLUE) }
        }, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.MATCH_PARENT))
    }

    /** Given by Swift each time it changes. */
    fun phase(phase: String) = Received.add("strip phase $phase")
    fun release() { released++; Received.add("strip released, ${if (isAttachedToWindow) "in its page" else "alone"}") }

    override fun onAttachedToWindow() { super.onAttachedToWindow(); Received.add("strip attached") }
    override fun onDetachedFromWindow() { super.onDetachedFromWindow(); Received.add("strip detached") }
    override fun onWindowVisibilityChanged(visibility: Int) { super.onWindowVisibilityChanged(visibility); Received.add(if (visibility == VISIBLE) "strip visible" else "strip hidden") }
    override fun onSizeChanged(w: Int, h: Int, oldW: Int, oldH: Int) { super.onSizeChanged(w, h, oldW, oldH); Received.add("strip size $w $h") }
    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) { MotionEvent.ACTION_DOWN -> Received.add("strip down"); MotionEvent.ACTION_UP -> Received.add("strip up"); MotionEvent.ACTION_CANCEL -> Received.add("strip cancel") }
        return super.onTouchEvent(event)
    }
    internal companion object { @Volatile var made = 0; @Volatile var released = 0; @SuppressLint("StaticFieldLeak") @Volatile var current: Strip? = null }
}
