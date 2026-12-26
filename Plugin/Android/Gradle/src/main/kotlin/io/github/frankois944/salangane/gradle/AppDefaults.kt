package io.github.frankois944.salangane.gradle

import org.gradle.api.DefaultTask
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.provider.ListProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.OutputFile
import org.gradle.api.tasks.TaskAction

/** The permissions of `Package.swift`, added to the manifest of the app. */
abstract class WritePermissions : DefaultTask() {
    @get:Input abstract val permissions: ListProperty<String>
    @get:OutputFile abstract val output: RegularFileProperty

    @TaskAction fun write() {
        val lines = permissions.get().map { "    <uses-permission android:name=\"${if ('.' in it) it else "android.permission.$it"}\" />\n" }
        output.get().asFile.writeText("<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\">\n${lines.joinToString("")}</manifest>\n")
    }
}

/** Android reads `\`, `'`, `"` and a leading `@` or `?` in its own way in its strings. */
internal fun androidString(text: String): String {
    val escaped = text.replace("\\", "\\\\").replace("'", "\\'").replace("\"", "\\\"")
    return if (escaped.startsWith("@") || escaped.startsWith("?")) "\\$escaped" else escaped
}
