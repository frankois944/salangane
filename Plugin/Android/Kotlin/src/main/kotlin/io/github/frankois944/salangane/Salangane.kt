package io.github.frankois944.salangane

import android.annotation.SuppressLint
import android.content.Context

/** What the Swift app can ask Android without going through a page. */
object Salangane {
    /** The app's, not a page's: it never changes, Swift can keep it. */
    @SuppressLint("StaticFieldLeak")
    @JvmStatic lateinit var context: Context
        internal set
}
