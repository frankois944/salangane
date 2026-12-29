package io.github.frankois944.salangane.gradle

import java.io.File
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.MapProperty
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
    /** The `Info.plist` of the app, when it lists the fonts, or cannot be read. */
    @get:Input @get:Optional abstract val plist: Property<String>
    /** Its `UIAppFonts`, each with its line. Empty and unused when it cannot be read. */
    @get:Input abstract val fonts: MapProperty<String, Int>
    @get:Input @get:Optional abstract val unreadPlist: Property<Boolean>
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun copy() {
        start()
        unreadProject.orNull?.let { warn(File(it), "this project cannot be read: the resources it leaves out are in the app") }
        output.get().asFile.deleteRecursively()
        val list = plist.orNull?.let(::File)
        if (list != null && unreadPlist.getOrElse(false)) warn(list, "this file cannot be read: every font is in the app")
        else if (list != null) {
            val found = files.map { it.name }.toSet()
            for ((name, line) in fonts.get()) if (name !in found) warn(list, "UIAppFonts names $name, which Android does not find among the files of the app", line)
        }
        for (file in files) if (isUsable(file)) file.copyTo(output.get().file("app/${file.name}").asFile, overwrite = true)
    }

    /** With a list of fonts, the iPhone only loads those. */
    private fun isLeftOut(name: String) = plist.isPresent && !unreadPlist.getOrElse(false) && name !in fonts.get()

    /** `Fonts.kt` opens these two kinds, by what they start with. */
    private fun isUsable(file: File): Boolean {
        val kind = file.extension.lowercase()
        if (kind in listOf("ttc", "otc", "dfont", "woff", "woff2")) warn(file, "ignored: Android only takes .ttf and .otf fonts")
        else if (kind in listOf("ttf", "otf") && file.inputStream().use { it.readNBytes(4) }.toString(Charsets.ISO_8859_1) !in listOf("\u0000\u0001\u0000\u0000", "OTTO", "true")) warn(file, "ignored: this font cannot be read")
        else if (kind in listOf("ttf", "otf") && isLeftOut(file.name)) warn(file, "ignored: ${File(plist.get()).name} does not name it in UIAppFonts, so the iPhone does not load it either")
        else return true
        return false
    }
}
