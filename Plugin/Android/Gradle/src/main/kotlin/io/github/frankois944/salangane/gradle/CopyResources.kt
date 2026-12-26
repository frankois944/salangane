package io.github.frankois944.salangane.gradle

import java.io.File
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.Optional
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.TaskAction

/** The files of `Common` that are neither Swift nor in a catalog (translated strings, fonts, data): the app reads them under the same name. */
abstract class CopyResources : ResourceTask() {
    @get:InputFiles abstract val files: ConfigurableFileCollection
    /** The Xcode project, when it cannot be read. */
    @get:Input @get:Optional abstract val unreadProject: Property<String>
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun copy() {
        start()
        unreadProject.orNull?.let { warn(File(it), "this project cannot be read: the resources it leaves out are in the app") }
        output.get().asFile.deleteRecursively()
        for (file in files) if (isUsable(file)) file.copyTo(output.get().file("app/${file.name}").asFile, overwrite = true)
    }

    /** `Fonts.kt` opens these two kinds, by what they start with. */
    private fun isUsable(file: File): Boolean {
        val kind = file.extension.lowercase()
        if (kind in listOf("ttc", "otc", "dfont", "woff", "woff2")) warn(file, "ignored: Android only takes .ttf and .otf fonts")
        else if (kind in listOf("ttf", "otf") && file.inputStream().use { it.readNBytes(4) }.toString(Charsets.ISO_8859_1) !in listOf("\u0000\u0001\u0000\u0000", "OTTO", "true")) warn(file, "ignored: this font cannot be read")
        else return true
        return false
    }
}
