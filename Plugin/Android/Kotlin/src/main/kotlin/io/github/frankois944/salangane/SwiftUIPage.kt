package io.github.frankois944.salangane

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.os.Bundle
import android.os.LocaleList
import android.util.SizeF
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import java.io.File

/**
 * The only page of an app written in SwiftUI. The app subclasses it, and declares that subclass in its manifest.
 *
 * `library`: the name of the Swift library that holds the `@main`, without "lib" or ".so".
 */
abstract class SwiftUIPage(private val library: String) : ComponentActivity() {
    private lateinit var screen: Screen

    /** For an app made for large screens: below this size, in points, everything shrinks instead of being squeezed. */
    protected open val minimumSize: SizeF? get() = null
    /**
     * The design of the page: Apple's Liquid Glass (iOS 26 and later), or with `false` the one from before it (iOS 18). Read once, when the page is created.
     *
     * Only the colors of the system follow it today: the shapes and the sizes stay those of Liquid Glass.
     */
    protected open val liquidGlass: Boolean get() = true
    /** The theme imposed by the app (`preferredColorScheme`): 0 for none, 1 light, 2 dark. */
    private var forcedTheme = 0
    /** The clock and the battery. They follow the theme of the page; an app with an always dark background uses `SystemBarStyle.dark`. */
    protected open val bars: SystemBarStyle get() = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT) { resources ->
        // Asked each time: Android's library keeps the first style it receives, and applies it again whenever the device changes.
        if (forcedTheme != 0) forcedTheme == 2 else resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    }

    internal fun forceTheme(theme: Int) {
        if (theme == forcedTheme) return
        forcedTheme = theme
        enableEdgeToEdge(bars, bars)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Swift keeps the state of the app: the one Android would have set aside is of no use.
        super.onCreate(null)
        enableEdgeToEdge(bars, bars)
        Salangane.context = applicationContext
        System.loadLibrary(library)
        screen = Screen(this, minimumSize, liquidGlass)
        // In the order the user chose. The list in `resources` puts first a language the Android libraries are translated into, not ours.
        HostedViews.current = screen.views
        val languages = LocaleList.getDefault()
        Bridge.prepare(AndroidSystem(this, screen), library, filesDir.path, cacheDir.path, extractFiles().path, (0 until languages.size()).joinToString(",") { languages[it].toLanguageTag() })
        setContentView(screen)
        screen.setOnApplyWindowInsetsListener { _, insets -> screen.post { screen.measureSpace() }; insets }
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (Bridge.back()) return
                // Nothing left to close in the app: Android does what it usually does.
                isEnabled = false
                onBackPressedDispatcher.onBackPressed()
                isEnabled = true
            }
        })
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        // The dark theme or the text size can change without the page changing size.
        enableEdgeToEdge(bars, bars)
        screen.measureSpace()
    }

    /** Swift reads real files, not those stored in the APK (`assets/app`). They are extracted again for each new version. */
    private fun extractFiles(): File {
        val folder = files(this)
        val version = File(filesDir, "swiftui-version")
        val current = packageManager.getPackageInfo(packageName, 0).lastUpdateTime.toString()
        if (version.exists() && version.readText() == current) return folder
        folder.deleteRecursively()
        folder.mkdirs()
        for (name in assets.list("app").orEmpty()) assets.open("app/$name").use { source -> File(folder, name).outputStream().use { source.copyTo(it) } }
        version.writeText(current)
        return folder
    }

    override fun onResume() { super.onResume(); Bridge.phase(2) }
    override fun onPause() { Bridge.phase(1); super.onPause() }
    override fun onStop() { Bridge.phase(0); super.onStop() }
    /** The views of Android belong to this page, unless another one already made its own. */
    override fun onDestroy() {
        if (HostedViews.current === screen.views) { Bridge.close(); HostedViews.current = null }
        super.onDestroy()
    }

    internal companion object { fun files(context: Context) = File(context.filesDir, "swiftui-resources") }
}
