package io.github.frankois944.salangane

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.provider.Settings
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.util.SizeF
import android.util.TypedValue
import android.view.Choreographer
import android.view.MotionEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout

/** The whole app: a single surface, where the drawings prepared by Swift are replayed, and a text field when one is needed. */
@SuppressLint("ViewConstructor")
internal class Screen(context: Context, private val minimum: SizeF?, private val isGlass: Boolean) : FrameLayout(context), Choreographer.FrameCallback {
    val texts = texts(context)
    val images = images(context)
    /** The views of Android in the page. Under the text field, and drawn by `drawings`. */
    val views = HostedViews(context, ::requestFrame)
    private val drawings = Drawings(texts, images, views)
    private var list = IntArray(1)
    private var isRequested = false
    /** How many pixels in one SwiftUI point. */
    private var scale = 1f
        set(value) { field = value; views.scale = value }
    private var field: EditText? = null
    private var isFilledBySwift = false

    init { setWillNotDraw(false); isMotionEventSplittingEnabled = true; addView(views, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT)) }

    fun requestFrame() {
        if (isRequested) return
        isRequested = true
        Choreographer.getInstance().postFrameCallback(this)
    }

    /** A closed page no longer asks for frames: it would take those of the page that replaces it. */
    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        Choreographer.getInstance().removeFrameCallback(this)
    }

    override fun doFrame(nanos: Long) {
        isRequested = false
        // Not laid out yet: the views would be measured with a wrong scale. `measureSpace` asks again.
        if (width == 0) return
        views.sayResized()
        val answer = Bridge.image(nanos / 1e9) ?: return
        if (answer.size > 1) { list = answer; invalidate() }
        if (answer[0] == 1) requestFrame()
    }

    override fun onDraw(canvas: Canvas) {
        canvas.save()
        canvas.scale(scale, scale)
        drawings.replay(canvas, list, 1, scale)
        canvas.restore()
    }

    override fun onSizeChanged(w: Int, h: Int, oldW: Int, oldH: Int) = measureSpace()

    fun measureSpace() {
        if (width == 0 || height == 0) return
        val density = resources.displayMetrics.density
        // An app made for a minimum size keeps its layout on anything smaller: everything shrinks a little.
        val shrink = if (minimum == null) 1f else minOf(minOf(width, height) / density / minOf(minimum.width, minimum.height), maxOf(width, height) / density / maxOf(minimum.width, minimum.height), 1f)
        scale = density * shrink
        requestFrame()
        val insets = rootWindowInsets
        val (left, top, right, bottom) = if (insets == null) listOf(0, 0, 0, 0) else if (android.os.Build.VERSION.SDK_INT >= 30) {
            insets.getInsets(android.view.WindowInsets.Type.systemBars() or android.view.WindowInsets.Type.displayCutout()).let { listOf(it.left, it.top, it.right, it.bottom) }
        } else @Suppress("DEPRECATION") listOf(insets.systemWindowInsetLeft, insets.systemWindowInsetTop, insets.systemWindowInsetRight, insets.systemWindowInsetBottom)
        val isStill = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        val isDark = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        Bridge.resize(width / scale, height / scale, left / scale, top / scale, right / scale, bottom / scale, isStill, isDark, isGlass, resources.configuration.fontScale)
    }

    // Fingers. They all arrive here: there can be several at once.

    override fun onInterceptTouchEvent(event: MotionEvent) = false

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val time = event.eventTime / 1e3
        fun send(kind: Int, index: Int) = Bridge.finger(kind, event.getPointerId(index), event.getX(index) / scale, event.getY(index) / scale, time)
        views.follow(event) { when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> { requestUnbufferedDispatch(event); send(0, 0) }
            MotionEvent.ACTION_POINTER_DOWN -> send(0, event.actionIndex)
            MotionEvent.ACTION_MOVE -> for (index in 0 until event.pointerCount) send(1, index)
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> send(2, event.actionIndex)
            MotionEvent.ACTION_CANCEL -> send(3, 0)
        } }
        return true
    }

    // The text field

    fun edit(text: String, prompt: String, x: Float, y: Float, width: Float, height: Float, size: Float, color: Int, promptColor: Int) {
        val isNew = field == null
        val field = field ?: EditText(context).also {
            it.background = null
            it.setPadding(0, 0, 0, 0)
            it.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            it.imeOptions = EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            it.isSingleLine = true
            it.setOnEditorActionListener { _, _, _ -> Bridge.submitted(); true }
            it.addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
                override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
                override fun afterTextChanged(s: Editable) { if (!isFilledBySwift) Bridge.typed(s.toString()) }
            })
            this.field = it
            addView(it)
        }
        field.setTextSize(TypedValue.COMPLEX_UNIT_PX, size * scale)
        field.setTextColor(color)
        // Like the prompt Swift draws: Android's own color follows the device, not the theme of the page.
        field.setHintTextColor(promptColor)
        field.hint = prompt
        if (field.text.toString() != text) {
            isFilledBySwift = true
            field.setText(text)
            field.setSelection(text.length)
            isFilledBySwift = false
        }
        field.layoutParams = LayoutParams((width * scale).toInt(), (height * scale).toInt()).also { it.leftMargin = (x * scale).toInt(); it.topMargin = (y * scale).toInt() }
        if (isNew) {
            field.requestFocus()
            keyboard().showSoftInput(field, 0)
        }
    }

    fun stopEditing() {
        val field = field ?: return
        this.field = null
        keyboard().hideSoftInputFromWindow(windowToken, 0)
        // Swift can ask for this while it prepares a frame: the field goes away right after.
        post { removeView(field) }
    }
    private fun keyboard() = context.getSystemService(InputMethodManager::class.java)

    private companion object {
        @SuppressLint("StaticFieldLeak") private var keptImages: Images? = null
        private var keptTexts: Texts? = null
        /** Swift keeps the numbers of the texts and of the images: they must live as long as it does, even if Android recreates the page. */
        fun texts(context: Context) = keptTexts ?: Texts(Fonts(SwiftUIPage.files(context))).also { keptTexts = it }
        fun images(context: Context) = keptImages ?: Images(context.applicationContext).also { keptImages = it }
    }
}
