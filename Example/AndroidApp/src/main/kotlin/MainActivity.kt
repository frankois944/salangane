package io.github.frankois944.salangane.example

import android.os.Bundle
import io.github.frankois944.salangane.SwiftUIPage

/** Where the app starts: it loads the Swift library and shows its screens. This file is yours. */
class MainActivity : SwiftUIPage("Example") {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Here, the Swift is not loaded yet: the place to prepare what it needs.
        super.onCreate(savedInstanceState)
        // From here on, the Swift runs.
    }
}
