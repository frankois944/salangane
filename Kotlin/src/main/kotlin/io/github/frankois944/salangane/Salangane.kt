package io.github.frankois944.salangane

import android.annotation.SuppressLint
import android.content.Context

/** Ce que l'app Swift peut demander à Android sans passer par une page. */
object Salangane {
    /** Celui de l'app, et non d'une page : il ne change jamais, Swift peut le garder. */
    @SuppressLint("StaticFieldLeak")
    @JvmStatic lateinit var contexte: Context
        internal set
}
