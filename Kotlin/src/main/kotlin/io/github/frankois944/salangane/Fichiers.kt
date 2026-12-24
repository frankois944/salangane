package io.github.frankois944.salangane

import androidx.core.content.FileProvider

/** Une classe à nous : une app qui a déjà son propre `FileProvider` peut le garder. */
class Fichiers : FileProvider()
