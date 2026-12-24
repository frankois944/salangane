package io.github.frankois944.salangane

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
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

/** Toute l'app : une seule surface, où sont rejoués les dessins préparés par Swift, et un champ de texte quand il en faut un. */
@SuppressLint("ViewConstructor")
internal class Ecran(context: Context, private val minimum: SizeF?) : FrameLayout(context), Choreographer.FrameCallback {
    val textes = textes(context)
    private val dessins = Dessins(textes)
    private var liste = IntArray(1)
    private var estDemandee = false
    /** Combien de pixels pour un point de SwiftUI. */
    private var echelle = 1f
    private var champ: EditText? = null
    private var estRempliParSwift = false

    init { setWillNotDraw(false); isMotionEventSplittingEnabled = true }

    fun demanderImage() {
        if (estDemandee) return
        estDemandee = true
        Choreographer.getInstance().postFrameCallback(this)
    }

    /** Une page fermée ne demande plus d'image : elle prendrait celle de la page qui la remplace. */
    override fun onDetachedFromWindow() {
        super.onDetachedFromWindow()
        Choreographer.getInstance().removeFrameCallback(this)
    }

    override fun doFrame(nanos: Long) {
        estDemandee = false
        val reponse = Pont.image(nanos / 1e9) ?: return
        if (reponse.size > 1) { liste = reponse; invalidate() }
        if (reponse[0] == 1) demanderImage()
    }

    override fun onDraw(canvas: Canvas) {
        canvas.save()
        canvas.scale(echelle, echelle)
        dessins.rejouer(canvas, liste, 1)
        canvas.restore()
    }

    override fun onSizeChanged(w: Int, h: Int, ancienW: Int, ancienH: Int) = mesurerPlace()

    fun mesurerPlace() {
        if (width == 0 || height == 0) return
        val densite = resources.displayMetrics.density
        // Une app faite pour une taille minimale garde sa mise en page sur moins grand : tout rapetisse un peu.
        val petit = if (minimum == null) 1f else minOf(minOf(width, height) / densite / minOf(minimum.width, minimum.height), maxOf(width, height) / densite / maxOf(minimum.width, minimum.height), 1f)
        echelle = densite * petit
        val bords = rootWindowInsets
        val (g, h, d, b) = if (bords == null) listOf(0, 0, 0, 0) else if (android.os.Build.VERSION.SDK_INT >= 30) {
            bords.getInsets(android.view.WindowInsets.Type.systemBars() or android.view.WindowInsets.Type.displayCutout()).let { listOf(it.left, it.top, it.right, it.bottom) }
        } else @Suppress("DEPRECATION") listOf(bords.systemWindowInsetLeft, bords.systemWindowInsetTop, bords.systemWindowInsetRight, bords.systemWindowInsetBottom)
        val immobile = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
        val sombre = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        Pont.taille(width / echelle, height / echelle, g / echelle, h / echelle, d / echelle, b / echelle, immobile, sombre, resources.configuration.fontScale)
    }

    // Les doigts. Tous arrivent ici : il peut y en avoir plusieurs à la fois.

    override fun onInterceptTouchEvent(event: MotionEvent) = false

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val heure = event.eventTime / 1e3
        fun passer(sorte: Int, rang: Int) = Pont.doigt(sorte, event.getPointerId(rang), event.getX(rang) / echelle, event.getY(rang) / echelle, heure)
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> { requestUnbufferedDispatch(event); passer(0, 0) }
            MotionEvent.ACTION_POINTER_DOWN -> passer(0, event.actionIndex)
            MotionEvent.ACTION_MOVE -> for (rang in 0 until event.pointerCount) passer(1, rang)
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> passer(2, event.actionIndex)
            MotionEvent.ACTION_CANCEL -> passer(3, 0)
        }
        return true
    }

    // Le champ de texte

    fun editer(texte: String, invite: String, x: Float, y: Float, largeur: Float, hauteur: Float, taille: Float, couleur: Int) {
        val nouveau = champ == null
        val champ = champ ?: EditText(context).also {
            it.background = null
            it.setPadding(0, 0, 0, 0)
            it.inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            it.imeOptions = EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            it.isSingleLine = true
            it.setOnEditorActionListener { _, _, _ -> Pont.valide(); true }
            it.addTextChangedListener(object : TextWatcher {
                override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
                override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
                override fun afterTextChanged(s: Editable) { if (!estRempliParSwift) Pont.saisi(s.toString()) }
            })
            this.champ = it
            addView(it)
        }
        champ.setTextSize(TypedValue.COMPLEX_UNIT_PX, taille * echelle)
        champ.setTextColor(couleur)
        champ.hint = invite
        if (champ.text.toString() != texte) {
            estRempliParSwift = true
            champ.setText(texte)
            champ.setSelection(texte.length)
            estRempliParSwift = false
        }
        champ.layoutParams = LayoutParams((largeur * echelle).toInt(), (hauteur * echelle).toInt()).also { it.leftMargin = (x * echelle).toInt(); it.topMargin = (y * echelle).toInt() }
        if (nouveau) {
            champ.requestFocus()
            clavier().showSoftInput(champ, 0)
        }
    }

    fun finirSaisie() {
        val champ = champ ?: return
        this.champ = null
        clavier().hideSoftInputFromWindow(windowToken, 0)
        // Swift peut le demander pendant qu'il prépare une image : le champ s'en va juste après.
        post { removeView(champ) }
    }
    private fun clavier() = context.getSystemService(InputMethodManager::class.java)

    private companion object {
        private var gardes: Textes? = null
        /** Swift garde les numéros des textes : ils doivent durer autant que lui, même si Android refait la page. */
        fun textes(context: Context) = gardes ?: Textes(context.applicationContext.assets).also { gardes = it }
    }
}
