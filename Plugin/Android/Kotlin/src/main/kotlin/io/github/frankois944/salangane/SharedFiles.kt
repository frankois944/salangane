package io.github.frankois944.salangane

import androidx.core.content.FileProvider

/** A class of our own: an app that already has its own `FileProvider` can keep it. */
class SharedFiles : FileProvider()
