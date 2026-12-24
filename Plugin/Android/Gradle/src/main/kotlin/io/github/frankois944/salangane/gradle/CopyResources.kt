package io.github.frankois944.salangane.gradle

import org.gradle.api.DefaultTask
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.TaskAction

/** The files of `Common` that are not Swift (translated strings, data): Swift reads them under the same name. */
abstract class CopyResources : DefaultTask() {
    @get:InputFiles abstract val files: ConfigurableFileCollection
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun copy() {
        output.get().asFile.deleteRecursively()
        for (file in files) file.copyTo(output.get().file("app/${file.name}").asFile, overwrite = true)
    }
}
