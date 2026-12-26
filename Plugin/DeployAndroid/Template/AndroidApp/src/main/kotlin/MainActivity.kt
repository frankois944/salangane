package SALANGANE_ID

import android.os.Bundle
import io.github.frankois944.salangane.SwiftUIPage

/**
 * Where the app starts: it loads the Swift library and shows its screens. This file is yours.
 *
 * "SALANGANE_LIBRARY" is the name of that library in `Package.swift`: `.library(name: "SALANGANE_LIBRARY", type: .dynamic, …)`, which holds the app's `@main`.
 * Android opens it as `libSALANGANE_LIBRARY.so`. If the name changes there, change it here too: otherwise, the app stops when it opens.
 */
class MainActivity : SwiftUIPage("SALANGANE_LIBRARY") {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Here, the Swift is not loaded yet: the place to prepare what it needs.
        super.onCreate(savedInstanceState)
        // From here on, the Swift runs.
    }
}
