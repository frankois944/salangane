package io.github.frankois944.salangane.example

import android.os.Bundle
import io.github.frankois944.salangane.SwiftUIPage

/**
 * Where the app starts: it loads the Swift library and shows its screens. This file is yours.
 *
 * "Example" is the name of that library in `Package.swift`: `.library(name: "Example", type: .dynamic, …)`, which holds the app's `@main`.
 * Android opens it as `libExample.so`. If the name changes there, change it here too: otherwise, the app stops when it opens.
 */
class MainActivity : SwiftUIPage("Example") {
    /** The design from before Liquid Glass, to compare it with an older iPhone: `am start … --ez liquidGlass false`. */
    override val liquidGlass get() = intent.getBooleanExtra("liquidGlass", true)

    override fun onCreate(savedInstanceState: Bundle?) {
        // Here, the Swift is not loaded yet: the place to prepare what it needs.
        super.onCreate(savedInstanceState)
        // From here on, the Swift runs.
    }
}
