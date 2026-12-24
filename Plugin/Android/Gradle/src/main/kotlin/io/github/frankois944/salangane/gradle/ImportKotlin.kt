package io.github.frankois944.salangane.gradle

import groovy.json.JsonOutput
import groovy.json.JsonParserType
import groovy.json.JsonSlurper
import java.io.ByteArrayOutputStream
import java.io.File
import java.lang.reflect.GenericArrayType
import java.lang.reflect.Modifier
import java.lang.reflect.ParameterizedType
import java.lang.reflect.Type
import java.lang.reflect.WildcardType
import java.net.URLClassLoader
import java.nio.file.Files
import java.util.jar.JarFile
import javax.inject.Inject
import org.gradle.api.GradleException
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.Directory
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.RegularFile
import org.gradle.api.provider.ListProperty
import org.gradle.api.provider.MapProperty
import org.gradle.api.tasks.Classpath
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.Internal
import org.gradle.api.tasks.OutputDirectories
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.process.ExecOperations

/** The app's Kotlin and its Kotlin and Java libraries, turned into Swift by swift-java. */
abstract class ImportKotlin @Inject constructor(processes: ExecOperations) : SwiftTask(processes) {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val appJars: ListProperty<RegularFile>
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val appFolders: ListProperty<Directory>
    @get:Classpath abstract val libraries: ConfigurableFileCollection
    /** `Package.resolved`, which gives the exact version of swift-java. Missing until SwiftPM has resolved something. */
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val versions: ConfigurableFileCollection
    /** The `.kotlin(…)` modules of `Package.swift`: their libraries, separated by a space ("app": the app's own Kotlin), and the modules they depend on. */
    @get:Input abstract val modules: MapProperty<String, String>
    @get:Input abstract val dependencies: MapProperty<String, List<String>>
    /** The file of each library, by "group:name". */
    @get:Internal abstract val libraryJars: MapProperty<String, String>
    /** The folder where each module has its own, in `.build`: nobody needs to see it. */
    @get:Internal abstract val sources: DirectoryProperty
    @get:OutputDirectories abstract val output: ConfigurableFileCollection

    /** The tool takes several minutes to build: it is kept for every app on this Mac, one folder per version. */
    private fun swiftJava(): File {
        val resolved = versions.singleFile
        if (!resolved.exists()) run(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "package", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "resolve")
        val revision = Regex(""""identity" : "swift-java",.*?"revision" : "(\w+)"""", RegexOption.DOT_MATCHES_ALL).find(resolved.readText())?.groupValues?.get(1)
            ?: throw GradleException("swift-java is not in $resolved")
        val cached = caches.resolve("swift-java-$revision-swift-6.4.4-${System.getProperty("os.arch")}")
        if (cached.exists()) return cached

        logger.lifecycle("First time on this Mac: building swift-java, several minutes")
        val built = build("--product", "swift-java").resolve("swift-java")
        // Filled on the side, then moved into place at once: an interrupted build, or two at a time, never leave a half-made cache.
        caches.mkdirs()
        val draft = Files.createTempDirectory(caches.toPath(), "draft").toFile()
        try {
            built.copyTo(draft.resolve("swift-java")).setExecutable(true)
            // What swift-java can already translate, and reads again on every import.
            val sources = scratch.resolve("checkouts/swift-java/Sources")
            sources.resolve("SwiftJava/swift-java.config").copyTo(draft.resolve("SwiftJava.config"))
            sources.resolve("JavaStdlib/JavaUtil/swift-java.config").copyTo(draft.resolve("JavaUtil.config"))
            if (!draft.renameTo(cached) && !cached.exists()) throw GradleException("Cannot write $cached")
        } finally { draft.deleteRecursively() }
        return cached
    }

    @TaskAction fun run() {
        // SwiftPM rejects a package when the folder of a module is missing.
        modules.get().keys.forEach { sources.get().asFile.resolve(it).mkdirs() }
        val swiftJava = swiftJava()
        val done = mutableMapOf<String, File>()
        // The app's Kotlin first: the other modules reuse its classes.
        for ((module, coordinates) in modules.get().entries.sortedBy { it.value != "app" }) {
            val known = dependencies.get().getValue(module).mapNotNull { name -> done[name]?.let { name to it } }.toMap()
            val chosen = temporaryDir.resolve("$module.config")
            chosen.writeText(choose(coordinates.split(" "), known.values))
            generate(swiftJava, module, chosen, known)
            done[module] = chosen
        }
    }

    private fun generate(swiftJava: File, module: String, config: File, known: Map<String, File>) {
        val folder = sources.get().asFile.resolve(module)
        folder.deleteRecursively()
        folder.mkdirs()
        // One `--cp` per path: several in the same one crash swift-java 0.7.0.
        val paths = (appFolders.get().map { it.asFile } + appJars.get().map { it.asFile } + libraries).filter { it.exists() }.flatMap { listOf("--cp", it.path) }
        val others = (mapOf("SwiftJava" to swiftJava.resolve("SwiftJava.config"), "JavaUtil" to swiftJava.resolve("JavaUtil.config")) + known).flatMap { (name, file) -> listOf("--depends-on", "$name=$file") }
        // What could not get in can be read in this journal, next to the files.
        val journal = folder.resolve("journal.txt")
        fun wrap(from: File, to: File, journal: File) = journal.outputStream().use {
            run(swiftJava.resolve("swift-java").path, "wrap-java", "--swift-module", module, "-o", to.path, "--config", from.path, *paths.toTypedArray(), *others.toTypedArray(), output = it, errors = it, mayFail = true)
        }
        var result = wrap(config, folder, journal)
        var refused = emptyList<String>()
        if (result != 0) {
            // A single class is enough to crash swift-java 0.7.0 (`java.util.Comparator`): split the list in two until it is found.
            val names = JsonSlurper().parse(config).let { (it as Map<*, *>)["classes"] as Map<*, *> }.entries.associate { "${it.key}" to "${it.value}" }
            val trial = temporaryDir.resolve("trial").also { it.mkdirs() }
            fun works(some: Collection<String>): Boolean {
                val file = trial.resolve("trial.config").also { it.writeText(configuration(names.filterKeys { name -> name in some })) }
                return wrap(file, trial, trial.resolve("trial.txt")) == 0
            }
            fun culprits(some: List<String>): List<String> = when { works(some) -> emptyList(); some.size == 1 -> some; else -> some.chunked((some.size + 1) / 2).flatMap(::culprits) }
            refused = culprits(names.keys.toList())
            trial.deleteRecursively()
            // Classes nested in a removed class go with it.
            config.writeText(configuration(names.filterKeys { name -> refused.none { name == it || name.startsWith("$it$") } }))
            folder.listFiles().orEmpty().forEach { it.deleteRecursively() }
            result = wrap(config, folder, journal)
        }
        val lines = journal.readLines()
        if (result != 0) throw GradleException("swift-java failed for $module:\n" + lines.takeLast(20).joinToString("\n"))
        addWaiting(folder, config)
        val removed = refused.map { "$it: crashes swift-java" } + repair(folder) + weed(module, folder)
        if (removed.isNotEmpty()) journal.appendText("\nRemoved, because swift-java 0.7.0 cannot write them:\n" + removed.joinToString("\n", postfix = "\n"))
        logger.lifecycle("$module: ${folder.walk().count { it.extension == "swift" && it.name != "AwaitResult.swift" }} classes imported, ${lines.count { it.startsWith("[warning]") } + removed.size} functions left out: $journal")
    }

    /** Google's libraries answer with a `Task`: what it takes to wait for it with `await`, in the module that contains it. */
    private fun addWaiting(folder: File, config: File) {
        val name = ((JsonSlurper().parse(config) as Map<*, *>)["classes"] as Map<*, *>)["com.google.android.gms.tasks.Task"] ?: return
        folder.resolve("AwaitResult.swift").writeText("""
            import SalanganeKotlin

            extension $name {
                /// Waits for the answer: `try await document.get().awaitResult()`.
                public func awaitResult(isolation: isolated (any Actor)? = #isolation) async throws -> JavaObject? {
                    let box: SendableBox<JavaObject>? = try await withCheckedThrowingContinuation { continuation in
                        _ = addOnCompleteListener(callback { (values: [JavaObject?]) in
                            guard let task = values.first??.as($name<JavaObject>.self) else { return continuation.resume(returning: nil) }
                            if let error = task.getException() { continuation.resume(throwing: KotlinError(description: error.toString())) } else { continuation.resume(returning: task.getResult().map(SendableBox.init)) }
                        })
                    }
                    return box?.value
                }
            }
        """.trimIndent() + "\n")
    }

    /** Builds the module, and removes the functions Swift still rejects: better a library without them than no library. */
    private fun weed(module: String, folder: File): List<String> {
        val removed = mutableListOf<String>()
        // Removing a class can break those that mention it: several rounds, but not endlessly.
        repeat(8) {
            val messages = ByteArrayOutputStream()
            if (run(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "build", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "-c", "release", *android, "--target", module,
                    output = messages, errors = messages, mayFail = true) == 0) return removed
            val text = messages.toString().replace(Regex("\u001B(\\[[0-9;]*m|\\]8;;[^\u001B]*\u001B\\\\)"), "")
            // An error in a macro does not give the line of the file, except in the excerpt that follows it.
            val places = Regex(Regex.escape(folder.path) + """/([^:\n]+\.swift):(\d+):\d+: (?:error|note: (?:in expansion|expanded code))""").findAll(text).map { folder.resolve(it.groupValues[1]) to it.groupValues[2].toInt() }.toSet()
            if (places.isEmpty()) throw GradleException("$module does not build:\n" + text.lines().filter { "error:" in it }.take(20).joinToString("\n"))
            for ((file, numbers) in places.groupBy({ it.first }, { it.second })) {
                val lines = file.readLines().toMutableList<String?>()
                for (number in numbers.toSet()) {
                    // The error is on the function, or on the `@Java…` attribute above it.
                    val at = (number - 1..minOf(number + 1, lines.size - 1)).firstOrNull { lines[it]?.trim()?.startsWith("@") == false && !lines[it].isNullOrBlank() } ?: continue
                    val line = lines[at]!!.trim()
                    removed += "${file.name}: $line"
                    if ("class " in line || line.startsWith("extension")) { lines.clear(); break }
                    lines[at] = null
                    if (lines[at - 1]?.trim()?.startsWith("@") == true) lines[at - 1] = null
                }
                if (lines.isEmpty()) file.delete() else file.writeText(lines.filterNotNull().joinToString("\n"))
            }
        }
        throw GradleException("$module does not build, even without ${removed.size} of its functions: see ${folder.path}")
    }

    /** Fixes or removes what swift-java 0.7.0 writes and Swift rejects: a single one of these functions would keep the whole module from building. */
    private fun repair(folder: File): List<String> {
        val files = folder.walk().filter { it.extension == "swift" }.associateWith { it.readText() }.toMutableMap()
        val removed = mutableListOf<String>()
        // "Name<A, B>: Parent<C>", on the line of the class.
        val heading = Regex("""open class (\w+)(?:<([^>]*)>)?: (\w+)""")
        val function = Regex("""func (\w+)[^(]*\((.*)\)""")
        fun bare(type: String): String { var text = type.substringAfter(": ").trim(' ', '?', '!'); while ('<' in text) { val shorter = text.replace(Regex("<[^<>]*>"), ""); if (shorter == text) break; text = shorter }; return text }
        fun parameters(line: String): Pair<String, List<String>>? = function.find(line)?.let { found ->
            var depth = 0
            val parts = mutableListOf(StringBuilder())
            for (letter in found.groupValues[2]) { if (letter in "<([") depth++; if (letter in ">)]") depth--; if (letter == ',' && depth == 0) parts += StringBuilder() else parts.last().append(letter) }
            found.groupValues[1] to parts.map { bare(it.toString()) }.filter { it.isNotEmpty() }
        }
        /** The functions of each class of the module, and its free types, which can be anything in its descendants. */
        class Known(val parent: String, val free: Set<String>, val functions: List<Pair<String, List<String>>>)
        val classes = files.values.mapNotNull { text -> heading.find(text)?.let { found ->
            found.groupValues[1] to Known(found.groupValues[3], found.groupValues[2].split(",").map { it.substringBefore(":").trim() }.flatMap { listOf(it, it.substringAfter("_")) }.toSet(),
                text.lines().filter { "open func" in it }.mapNotNull(::parameters))
        } }.toMap()

        for ((file, original) in files) {
            // `Type` is reserved in Swift.
            val text = if ("public typealias Type = " in original) original.replace(Regex("""(?<![.$])\bType\b"""), "JavaType") else original
            val ancestors = heading.find(text)?.let { found -> generateSequence(classes[found.groupValues[3]]) { classes[it.parent] }.take(20).toList() }.orEmpty()
            val kept = mutableListOf<String>()
            for (line in text.lines()) {
                val attribute = kept.lastOrNull().orEmpty().trim()
                val signature = if (attribute.startsWith("@Java")) parameters(line) else null
                // A static function whose answer has a free type: the label does not exist for them.
                // Or a Kotlin function with the same name as a class: Swift can no longer tell which of the two is meant.
                val isBroken = attribute.startsWith("@JavaStaticMethod(typeErasedResult") || signature?.first in classes
                // Already in an ancestor, without `override`: inheriting it is enough, Java will call the right one.
                val isInherited = signature != null && "override" !in line && ancestors.any { ancestor -> ancestor.functions.any { (name, types) ->
                    name == signature.first && types.size == signature.second.size && types.zip(signature.second).all { (theirs, ours) -> theirs == ours || theirs in ancestor.free }
                } }
                if (signature != null && (isBroken || isInherited)) {
                    kept.removeLast()
                    if (isBroken) removed += "${file.name}: ${line.trim()}"
                } else kept += line
            }
            file.writeText(kept.joinToString("\n"))
        }
        return removed
    }

    /**
     * The classes to import from a library, without listing them by hand: the public ones of its main package,
     * then those their functions need from other libraries. The rest of its own code is for internal use.
     */
    private fun choose(coordinates: List<String>, known: Collection<File>): String {
        val jars = libraryJars.get()
        val origin = mutableMapOf<String, File>()
        val appFiles = appFolders.get().map { it.asFile } + appJars.get().map { it.asFile }
        for (folder in appFiles.filter { it.isDirectory }) for (file in folder.walk().filter { it.extension == "class" }) origin[file.relativeTo(folder).path.removeSuffix(".class").replace('/', '.')] = folder
        for (file in (appFiles + libraries).filter { it.extension == "jar" && it.isFile }) JarFile(file).use { jar ->
            for (entry in jar.entries()) if (entry.name.endsWith(".class")) origin.putIfAbsent(entry.name.removeSuffix(".class").replace('/', '.'), file)
        }
        val elsewhere = known.flatMap { ((JsonSlurper().setType(JsonParserType.LAX).parse(it) as Map<*, *>)["classes"] as Map<*, *>).keys }.toSet()
        val chosen = sortedMapOf<String, Class<*>>()
        val main = mutableSetOf<String>()
        // The system's class loader, not Gradle's, which has its own Kotlin.
        URLClassLoader((appFiles + libraries).filter { it.exists() }.map { it.toURI().toURL() }.toTypedArray(), ClassLoader.getPlatformClassLoader()).use { loader ->
            val own = mutableSetOf<File>()
            for (coordinate in coordinates) {
                if (coordinate == "app") {
                    own += appFiles
                    // Everything the app writes, except its page and what Android generates; plus `Salangane`, which gives the `Context`.
                    val written = origin.filterValues { it in appFiles }.keys.filter { it.substringAfterLast('.').substringBefore('$') !in setOf("MainActivity", "R", "BuildConfig") } + "io.github.frankois944.salangane.Salangane"
                    written.mapNotNull { load(loader, it) }.filter(::isOpen).forEach { chosen[it.name] = it; main += it.packageName }
                    continue
                }
                val name = coordinate.split(":").take(2).joinToString(":")
                // A multiplatform library keeps its Android code in another one, with a longer name.
                val found = jars.filterKeys { it == name || it == "$name-android" || it == "$name-jvm" }.values.map(::File)
                if (found.isEmpty()) throw GradleException("No classes in $coordinate")
                own += found
                val open = origin.filterValues { it in found }.keys.mapNotNull { load(loader, it) }.filter(::isOpen)
                // The package closest to the library's name: `com.google.firebase:firebase-firestore` gives `com.google.firebase.firestore`.
                val words = name.split(':', '.', '-').toSet()
                val pack = open.map { it.packageName }.distinct().sorted().maxByOrNull { p -> p.split('.').sumOf { if (it in words) 1L else -1L } } ?: throw GradleException("Nothing public in $coordinate")
                main += pack
                open.filter { it.packageName == pack }.forEach { chosen[it.name] = it }
            }
            // Two steps are enough (`FirebaseApp`, then its `FirebaseOptions`); beyond that lie the internals of other libraries.
            var step = chosen.values.toList()
            repeat(2) { step = buildList { for (type in step.flatMap(::mentioned).distinct()) {
                val file = origin[type.name] ?: continue
                if (type.name in chosen || type.name in elsewhere || file in own || !isOpen(type)) continue
                if (listOf("java.", "javax.", "kotlin.jvm.internal", "kotlin.enums").any { type.name.startsWith(it) }) continue
                // From Android, only what almost every library asks for: the rest would bring in the whole of Android.
                if (file.name == "android.jar") { if (type.name == "android.content.Context") chosen[type.name] = type; continue }
                chosen[type.name] = type
                add(type)
            } } }
            // A class nested in another is written in Swift in an extension of that one: without it, there is nothing to extend.
            chosen.values.removeAll { type -> generateSequence(type.enclosingClass) { it.enclosingClass }.any { it.name !in chosen && it.name !in elsewhere } }
        }
        // Two classes with the same name: the library's own keeps it, the other is prefixed with the end of its package (`TasksContinuation`).
        fun short(type: Class<*>) = type.name.removePrefix(type.packageName + ".").replace('$', '.')
        val shared = chosen.values.groupBy { short(it).substringBefore('.') }.filterValues { types -> types.map { it.packageName }.distinct().size > 1 }.keys
        val names = chosen.mapValues { (_, type) ->
            // A name from Swift itself would be hidden in every file that imports the module.
            if (short(type).substringBefore('.') in swiftNames) "Java" + short(type)
            else if (short(type).substringBefore('.') in shared && type.packageName !in main) type.packageName.substringAfterLast('.').replaceFirstChar { it.uppercase() } + short(type) else short(type)
        }
        return configuration(names)
    }

    private fun configuration(names: Map<String, String>) = JsonOutput.prettyPrint(JsonOutput.toJson(mapOf("classes" to names, "javaFilterInclude" to names.keys)))

    private val swiftNames = setOf("Any", "Array", "Bool", "Character", "Dictionary", "Double", "Error", "Float", "Int", "Never", "Optional", "Range", "Result", "Sequence", "Set", "String", "Task", "TaskGroup", "Void", "Data", "Date", "Locale", "URL", "UUID")

    private fun load(loader: ClassLoader, name: String) = try { Class.forName(name, false, loader) } catch (_: LinkageError) { null } catch (_: ClassNotFoundException) { null }

    private fun isOpen(type: Class<*>) = try {
        generateSequence(type) { it.enclosingClass }.all { Modifier.isPublic(it.modifiers) && !it.isSynthetic } && !type.isAnnotation && !type.isAnonymousClass && !type.isLocalClass && !type.name.endsWith("\$WhenMappings")
    } catch (_: LinkageError) { false }

    /** The types mentioned by the public functions of a class. */
    private fun mentioned(type: Class<*>): Set<Class<*>> {
        val found = mutableSetOf<Class<*>>()
        fun visit(part: Type?) {
            when (part) {
                is Class<*> -> generateSequence(part) { it.componentType }.last().let { if (!it.isPrimitive) found += it }
                is ParameterizedType -> { visit(part.rawType); part.actualTypeArguments.forEach(::visit) }
                is GenericArrayType -> visit(part.genericComponentType)
                is WildcardType -> (part.upperBounds + part.lowerBounds).forEach(::visit)
            }
        }
        // A library can mention another one it does not bring: its other classes are still good.
        try {
            visit(type.genericSuperclass)
            type.genericInterfaces.forEach(::visit)
            type.constructors.forEach { it.genericParameterTypes.forEach(::visit) }
            type.declaredMethods.filter { Modifier.isPublic(it.modifiers) && !it.isSynthetic }.forEach { visit(it.genericReturnType); it.genericParameterTypes.forEach(::visit) }
        } catch (_: LinkageError) {} catch (_: TypeNotPresentException) {}
        return found
    }
}
