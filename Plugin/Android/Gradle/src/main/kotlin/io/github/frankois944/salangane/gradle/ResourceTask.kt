package io.github.frankois944.salangane.gradle

import java.io.File
import org.gradle.api.DefaultTask

/** A task that takes the resources of the app. What Android cannot use is said, in the form Xcode shows as a warning, and left out: the rest of the app is built. */
abstract class ResourceTask : DefaultTask() {
    /** Written when there is something to say: the task then runs every time, or the next build would hide it. */
    private val said get() = temporaryDir.resolve("warnings.txt")
    init { outputs.upToDateWhen { !(it as ResourceTask).said.exists() } }

    protected fun start() { said.delete() }
    protected fun warn(file: File, reason: String, line: Int = 1) {
        val line = "${file.path}:$line: warning: $reason"
        logger.warn(line)
        said.appendText("$line\n")
    }
}
