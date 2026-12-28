package io.github.frankois944.salangane.gradle

import org.gradle.api.DefaultTask
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.tasks.Internal
import org.gradle.api.tasks.TaskAction

/** Repeats on every build what `importKotlin` noticed: a warning seen only once would be forgotten, and importing again takes too long. */
abstract class SayWarnings : DefaultTask() {
    @get:Internal abstract val warnings: RegularFileProperty
    init { outputs.upToDateWhen { false } }

    @TaskAction fun say() = warnings.get().asFile.takeIf { it.exists() }?.forEachLine { logger.warn(it) } ?: Unit
}
