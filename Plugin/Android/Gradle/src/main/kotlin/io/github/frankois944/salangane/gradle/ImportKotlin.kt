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

/** Le Kotlin de l'app et ses bibliothèques Kotlin et Java, refaits en Swift par swift-java. */
abstract class ImportKotlin @Inject constructor(processes: ExecOperations) : SwiftTask(processes) {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val appJars: ListProperty<RegularFile>
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val appFolders: ListProperty<Directory>
    @get:Classpath abstract val libraries: ConfigurableFileCollection
    /** `Package.resolved`, qui dit la version exacte de swift-java. Absent tant que SwiftPM n'a rien cherché. */
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val versions: ConfigurableFileCollection
    /** Les modules `.kotlin(…)` de `Package.swift` : leurs bibliothèques, séparées par une espace (« app » : le Kotlin de l'app), et les modules dont ils dépendent. */
    @get:Input abstract val modules: MapProperty<String, String>
    @get:Input abstract val dependencies: MapProperty<String, List<String>>
    /** Le fichier de chaque bibliothèque, par « groupe:nom ». */
    @get:Internal abstract val libraryJars: MapProperty<String, String>
    /** Le dossier où chaque module a le sien, dans `.build` : personne n'a à le voir. */
    @get:Internal abstract val sources: DirectoryProperty
    @get:OutputDirectories abstract val output: ConfigurableFileCollection

    /** L'outil met plusieurs minutes à se compiler : il est gardé pour toutes les apps de ce Mac, un dossier par version. */
    private fun swiftJava(): File {
        val resolved = versions.singleFile
        if (!resolved.exists()) run(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "package", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "resolve")
        val revision = Regex(""""identity" : "swift-java",.*?"revision" : "(\w+)"""", RegexOption.DOT_MATCHES_ALL).find(resolved.readText())?.groupValues?.get(1)
            ?: throw GradleException("swift-java n'est pas dans $resolved")
        val cached = caches.resolve("swift-java-$revision-swift-6.4.4-${System.getProperty("os.arch")}")
        if (cached.exists()) return cached

        logger.lifecycle("Première fois sur ce Mac : swift-java se compile, plusieurs minutes")
        val built = build("--product", "swift-java").resolve("swift-java")
        // Rempli à côté puis mis en place d'un coup : une compilation coupée, ou deux à la fois, ne laissent pas de cache à moitié fait.
        caches.mkdirs()
        val draft = Files.createTempDirectory(caches.toPath(), "brouillon").toFile()
        try {
            built.copyTo(draft.resolve("swift-java")).setExecutable(true)
            // Ce que swift-java sait déjà traduire, et qu'il relit à chaque import.
            val sources = scratch.resolve("checkouts/swift-java/Sources")
            sources.resolve("SwiftJava/swift-java.config").copyTo(draft.resolve("SwiftJava.config"))
            sources.resolve("JavaStdlib/JavaUtil/swift-java.config").copyTo(draft.resolve("JavaUtil.config"))
            if (!draft.renameTo(cached) && !cached.exists()) throw GradleException("Impossible d'écrire $cached")
        } finally { draft.deleteRecursively() }
        return cached
    }

    @TaskAction fun run() {
        // SwiftPM refuse un paquet où il manque le dossier d'un module.
        modules.get().keys.forEach { sources.get().asFile.resolve(it).mkdirs() }
        val swiftJava = swiftJava()
        val done = mutableMapOf<String, File>()
        // Le Kotlin de l'app d'abord : les autres modules reprennent ses classes.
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
        // Un `--cp` par chemin : plusieurs dans le même font planter swift-java 0.7.0.
        val paths = (appFolders.get().map { it.asFile } + appJars.get().map { it.asFile } + libraries).filter { it.exists() }.flatMap { listOf("--cp", it.path) }
        val others = (mapOf("SwiftJava" to swiftJava.resolve("SwiftJava.config"), "JavaUtil" to swiftJava.resolve("JavaUtil.config")) + known).flatMap { (name, file) -> listOf("--depends-on", "$name=$file") }
        // Ce qui n'a pas pu entrer se lit dans ce journal, à côté des fichiers.
        val journal = folder.resolve("journal.txt")
        fun wrap(from: File, to: File, journal: File) = journal.outputStream().use {
            run(swiftJava.resolve("swift-java").path, "wrap-java", "--swift-module", module, "-o", to.path, "--config", from.path, *paths.toTypedArray(), *others.toTypedArray(), output = it, errors = it, mayFail = true)
        }
        var result = wrap(config, folder, journal)
        var refused = emptyList<String>()
        if (result != 0) {
            // Une seule classe suffit à faire planter swift-java 0.7.0 (`java.util.Comparator`) : on coupe la liste en deux jusqu'à la trouver.
            val names = JsonSlurper().parse(config).let { (it as Map<*, *>)["classes"] as Map<*, *> }.entries.associate { "${it.key}" to "${it.value}" }
            val trial = temporaryDir.resolve("essai").also { it.mkdirs() }
            fun works(some: Collection<String>): Boolean {
                val file = trial.resolve("essai.config").also { it.writeText(configuration(names.filterKeys { name -> name in some })) }
                return wrap(file, trial, trial.resolve("essai.txt")) == 0
            }
            fun culprits(some: List<String>): List<String> = when { works(some) -> emptyList(); some.size == 1 -> some; else -> some.chunked((some.size + 1) / 2).flatMap(::culprits) }
            refused = culprits(names.keys.toList())
            trial.deleteRecursively()
            // Les classes rangées dans une classe retirée partent avec elle.
            config.writeText(configuration(names.filterKeys { name -> refused.none { name == it || name.startsWith("$it$") } }))
            folder.listFiles().orEmpty().forEach { it.deleteRecursively() }
            result = wrap(config, folder, journal)
        }
        val lines = journal.readLines()
        if (result != 0) throw GradleException("swift-java a échoué pour $module :\n" + lines.takeLast(20).joinToString("\n"))
        addWaiting(folder, config)
        val removed = refused.map { "$it : fait planter swift-java" } + repair(folder) + weed(module, folder)
        if (removed.isNotEmpty()) journal.appendText("\nRetirées, car swift-java 0.7.0 ne sait pas les écrire :\n" + removed.joinToString("\n", postfix = "\n"))
        logger.lifecycle("$module : ${folder.walk().count { it.extension == "swift" && it.name != "Attendre.swift" }} classes importées, ${lines.count { it.startsWith("[warning]") } + removed.size} fonctions laissées de côté : $journal")
    }

    /** Les bibliothèques de Google répondent par une `Task` : de quoi l'attendre avec `await`, dans le module qui la contient. */
    private fun addWaiting(folder: File, config: File) {
        val name = ((JsonSlurper().parse(config) as Map<*, *>)["classes"] as Map<*, *>)["com.google.android.gms.tasks.Task"] ?: return
        folder.resolve("Attendre.swift").writeText("""
            import SalanganeKotlin

            extension $name {
                /// Attend la réponse : `try await document.get().attendre()`.
                public func attendre(isolation: isolated (any Actor)? = #isolation) async throws -> JavaObject? {
                    let colis: Colis<JavaObject>? = try await withCheckedThrowingContinuation { suite in
                        _ = addOnCompleteListener(rappel { (valeurs: [JavaObject?]) in
                            guard let tache = valeurs.first??.as($name<JavaObject>.self) else { return suite.resume(returning: nil) }
                            if let erreur = tache.getException() { suite.resume(throwing: ErreurKotlin(description: erreur.toString())) } else { suite.resume(returning: tache.getResult().map(Colis.init)) }
                        })
                    }
                    return colis?.valeur
                }
            }
        """.trimIndent() + "\n")
    }

    /** Compile le module, et retire les fonctions que Swift refuse encore : mieux vaut une bibliothèque sans elles que pas de bibliothèque. */
    private fun weed(module: String, folder: File): List<String> {
        val removed = mutableListOf<String>()
        // Retirer une classe peut casser celles qui en parlent : plusieurs tours, mais pas sans fin.
        repeat(8) {
            val messages = ByteArrayOutputStream()
            if (run(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "build", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "-c", "release", *android, "--target", module,
                    output = messages, errors = messages, mayFail = true) == 0) return removed
            val text = messages.toString().replace(Regex("\u001B(\\[[0-9;]*m|\\]8;;[^\u001B]*\u001B\\\\)"), "")
            // Une erreur dans une macro ne donne pas la ligne du fichier, sinon dans l'extrait qui la suit.
            val places = Regex(Regex.escape(folder.path) + """/([^:\n]+\.swift):(\d+):\d+: (?:error|note: (?:in expansion|expanded code))""").findAll(text).map { folder.resolve(it.groupValues[1]) to it.groupValues[2].toInt() }.toSet()
            if (places.isEmpty()) throw GradleException("$module ne se compile pas :\n" + text.lines().filter { "error:" in it }.take(20).joinToString("\n"))
            for ((file, numbers) in places.groupBy({ it.first }, { it.second })) {
                val lines = file.readLines().toMutableList<String?>()
                for (number in numbers.toSet()) {
                    // L'erreur est sur la fonction ou sur la marque `@Java…` au-dessus d'elle.
                    val at = (number - 1..minOf(number + 1, lines.size - 1)).firstOrNull { lines[it]?.trim()?.startsWith("@") == false && !lines[it].isNullOrBlank() } ?: continue
                    val line = lines[at]!!.trim()
                    removed += "${file.name} : $line"
                    if ("class " in line || line.startsWith("extension")) { lines.clear(); break }
                    lines[at] = null
                    if (lines[at - 1]?.trim()?.startsWith("@") == true) lines[at - 1] = null
                }
                if (lines.isEmpty()) file.delete() else file.writeText(lines.filterNotNull().joinToString("\n"))
            }
        }
        throw GradleException("$module ne se compile pas, même sans ${removed.size} de ses fonctions : voir ${folder.path}")
    }

    /** Corrige ou retire ce que swift-java 0.7.0 écrit et que Swift refuse : une seule de ces fonctions empêcherait tout le module de compiler. */
    private fun repair(folder: File): List<String> {
        val files = folder.walk().filter { it.extension == "swift" }.associateWith { it.readText() }.toMutableMap()
        val removed = mutableListOf<String>()
        // « Nom<A, B>: Parent<C> », sur la ligne de la classe.
        val heading = Regex("""open class (\w+)(?:<([^>]*)>)?: (\w+)""")
        val function = Regex("""func (\w+)[^(]*\((.*)\)""")
        fun bare(type: String): String { var text = type.substringAfter(": ").trim(' ', '?', '!'); while ('<' in text) { val shorter = text.replace(Regex("<[^<>]*>"), ""); if (shorter == text) break; text = shorter }; return text }
        fun parameters(line: String): Pair<String, List<String>>? = function.find(line)?.let { found ->
            var depth = 0
            val parts = mutableListOf(StringBuilder())
            for (letter in found.groupValues[2]) { if (letter in "<([") depth++; if (letter in ">)]") depth--; if (letter == ',' && depth == 0) parts += StringBuilder() else parts.last().append(letter) }
            found.groupValues[1] to parts.map { bare(it.toString()) }.filter { it.isNotEmpty() }
        }
        /** Les fonctions de chaque classe du module, et ses types libres, qui peuvent valoir n'importe quoi chez ses descendantes. */
        class Known(val parent: String, val free: Set<String>, val functions: List<Pair<String, List<String>>>)
        val classes = files.values.mapNotNull { text -> heading.find(text)?.let { found ->
            found.groupValues[1] to Known(found.groupValues[3], found.groupValues[2].split(",").map { it.substringBefore(":").trim() }.flatMap { listOf(it, it.substringAfter("_")) }.toSet(),
                text.lines().filter { "open func" in it }.mapNotNull(::parameters))
        } }.toMap()

        for ((file, original) in files) {
            // `Type` est réservé en Swift.
            val text = if ("public typealias Type = " in original) original.replace(Regex("""(?<![.$])\bType\b"""), "JavaType") else original
            val ancestors = heading.find(text)?.let { found -> generateSequence(classes[found.groupValues[3]]) { classes[it.parent] }.take(20).toList() }.orEmpty()
            val kept = mutableListOf<String>()
            for (line in text.lines()) {
                val attribute = kept.lastOrNull().orEmpty().trim()
                val signature = if (attribute.startsWith("@Java")) parameters(line) else null
                // Une fonction statique dont la réponse est d'un type libre : l'étiquette n'existe pas pour elles.
                // Ou une fonction Kotlin du même nom qu'une classe : Swift ne sait plus de laquelle des deux on parle.
                val isBroken = attribute.startsWith("@JavaStaticMethod(typeErasedResult") || signature?.first in classes
                // Déjà chez un ancêtre, sans `override` : l'hériter suffit, Java appellera la bonne.
                val isInherited = signature != null && "override" !in line && ancestors.any { ancestor -> ancestor.functions.any { (name, types) ->
                    name == signature.first && types.size == signature.second.size && types.zip(signature.second).all { (theirs, ours) -> theirs == ours || theirs in ancestor.free }
                } }
                if (signature != null && (isBroken || isInherited)) {
                    kept.removeLast()
                    if (isBroken) removed += "${file.name} : ${line.trim()}"
                } else kept += line
            }
            file.writeText(kept.joinToString("\n"))
        }
        return removed
    }

    /**
     * Les classes à importer d'une bibliothèque, sans les écrire à la main : celles, publiques, de son paquet principal,
     * puis celles que leurs fonctions demandent aux autres bibliothèques. Le reste de son propre code est à usage interne.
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
        // Le chargeur du système, et non celui de Gradle, qui a son propre Kotlin.
        URLClassLoader((appFiles + libraries).filter { it.exists() }.map { it.toURI().toURL() }.toTypedArray(), ClassLoader.getPlatformClassLoader()).use { loader ->
            val own = mutableSetOf<File>()
            for (coordinate in coordinates) {
                if (coordinate == "app") {
                    own += appFiles
                    // Tout ce que l'app écrit, sauf sa page et ce qu'Android fabrique ; et `Salangane`, qui donne le `Context`.
                    val written = origin.filterValues { it in appFiles }.keys.filter { it.substringAfterLast('.').substringBefore('$') !in setOf("MainActivity", "R", "BuildConfig") } + "io.github.frankois944.salangane.Salangane"
                    written.mapNotNull { load(loader, it) }.filter(::isOpen).forEach { chosen[it.name] = it; main += it.packageName }
                    continue
                }
                val name = coordinate.split(":").take(2).joinToString(":")
                // Une bibliothèque multiplateforme range son code Android dans une autre, au nom plus long.
                val found = jars.filterKeys { it == name || it == "$name-android" || it == "$name-jvm" }.values.map(::File)
                if (found.isEmpty()) throw GradleException("Pas de classes dans $coordinate")
                own += found
                val open = origin.filterValues { it in found }.keys.mapNotNull { load(loader, it) }.filter(::isOpen)
                // Le paquet qui ressemble le plus au nom de la bibliothèque : `com.google.firebase:firebase-firestore` donne `com.google.firebase.firestore`.
                val words = name.split(':', '.', '-').toSet()
                val pack = open.map { it.packageName }.distinct().sorted().maxByOrNull { p -> p.split('.').sumOf { if (it in words) 1L else -1L } } ?: throw GradleException("Rien de public dans $coordinate")
                main += pack
                open.filter { it.packageName == pack }.forEach { chosen[it.name] = it }
            }
            // Deux pas suffisent (`FirebaseApp`, puis ses `FirebaseOptions`) ; au-delà, c'est l'intérieur des autres bibliothèques.
            var step = chosen.values.toList()
            repeat(2) { step = buildList { for (type in step.flatMap(::mentioned).distinct()) {
                val file = origin[type.name] ?: continue
                if (type.name in chosen || type.name in elsewhere || file in own || !isOpen(type)) continue
                if (listOf("java.", "javax.", "kotlin.jvm.internal", "kotlin.enums").any { type.name.startsWith(it) }) continue
                // D'Android, seulement ce que presque toute bibliothèque demande : le reste ferait entrer Android entier.
                if (file.name == "android.jar") { if (type.name == "android.content.Context") chosen[type.name] = type; continue }
                chosen[type.name] = type
                add(type)
            } } }
            // Une classe rangée dans une autre s'écrit en Swift dans une extension de celle-ci : sans elle, rien à étendre.
            chosen.values.removeAll { type -> generateSequence(type.enclosingClass) { it.enclosingClass }.any { it.name !in chosen && it.name !in elsewhere } }
        }
        // Deux classes du même nom : celle de la bibliothèque le garde, l'autre prend devant elle la fin de son paquet (`TasksContinuation`).
        fun short(type: Class<*>) = type.name.removePrefix(type.packageName + ".").replace('$', '.')
        val shared = chosen.values.groupBy { short(it).substringBefore('.') }.filterValues { types -> types.map { it.packageName }.distinct().size > 1 }.keys
        val names = chosen.mapValues { (_, type) ->
            // Un nom de Swift lui-même serait caché dans tout fichier qui importe le module.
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

    /** Les types dont parlent les fonctions publiques d'une classe. */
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
        // Une bibliothèque peut parler d'une autre qu'elle n'apporte pas : ses autres classes restent bonnes.
        try {
            visit(type.genericSuperclass)
            type.genericInterfaces.forEach(::visit)
            type.constructors.forEach { it.genericParameterTypes.forEach(::visit) }
            type.declaredMethods.filter { Modifier.isPublic(it.modifiers) && !it.isSynthetic }.forEach { visit(it.genericReturnType); it.genericParameterTypes.forEach(::visit) }
        } catch (_: LinkageError) {} catch (_: TypeNotPresentException) {}
        return found
    }
}
