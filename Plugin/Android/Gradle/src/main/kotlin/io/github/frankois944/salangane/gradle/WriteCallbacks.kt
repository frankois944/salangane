package io.github.frankois944.salangane.gradle

import java.lang.reflect.Method
import java.lang.reflect.Modifier
import java.net.URLClassLoader
import java.util.jar.JarFile
import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.ListProperty
import org.gradle.api.tasks.Classpath
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.TaskAction
import org.objectweb.asm.ClassWriter
import org.objectweb.asm.Label
import org.objectweb.asm.Opcodes.*
import org.objectweb.asm.Type
import org.objectweb.asm.commons.GeneratorAdapter
import org.objectweb.asm.commons.Method as Signature

/**
 * A subclass for each abstract class of Android that `Package.swift` names (`ScanCallback`), which passes its calls to a Swift function.
 *
 * Also for the classes named `…Callback` that are not abstract, but are there to be replaced all the same (`ConnectivityManager.NetworkCallback`).
 *
 * Java makes one by itself for an interface, while the app runs, but never for a class. `SwiftCallback.kt` looks for these by their name.
 * Written as bytecode and not as Kotlin: there, a class with free types (`AsyncTask`) has a single way to be written.
 */
abstract class WriteCallbacks : DefaultTask() {
    /** The packages and the classes of Android, as in `.kotlin(…)`. */
    @get:Input abstract val names: ListProperty<String>
    @get:Classpath abstract val platform: ConfigurableFileCollection
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun write() {
        val folder = output.get().asFile
        folder.deleteRecursively()
        folder.mkdirs()
        // What does not exist is said by `importKotlin`.
        val jar = platform.files.first { it.name == "android.jar" }
        val all = JarFile(jar).use { file -> file.entries().asSequence().map { it.name }.filter { it.endsWith(".class") }.map { it.removeSuffix(".class").replace('/', '.') }.toList() }
        URLClassLoader(arrayOf(jar.toURI().toURL()), ClassLoader.getPlatformClassLoader()).use { loader ->
            for (name in names.get().flatMap { matching(it, all) }.distinct()) {
                val type = Class.forName(name, false, loader)
                val functions = functions(type) ?: continue
                val file = folder.resolve(ours(type) + ".class")
                file.parentFile.mkdirs()
                file.writeBytes(subclass(type, functions))
            }
        }
    }

    /** What the subclass answers, or nothing if this class cannot have any: not abstract, hidden, or impossible to make without a value. A `…Callback` does not have to be abstract. */
    private fun functions(type: Class<*>): List<Method>? {
        fun isSeen(modifiers: Int) = Modifier.isPublic(modifiers) || Modifier.isProtected(modifiers)
        if (type.isInterface || Modifier.isFinal(type.modifiers) || !Modifier.isAbstract(type.modifiers) && !type.simpleName.endsWith("Callback") || !generateSequence(type) { it.enclosingClass }.all { Modifier.isPublic(it.modifiers) }) return null
        if (type.declaredConstructors.none { it.parameterCount == 0 && isSeen(it.modifiers) }) return null
        val found = linkedMapOf<String, Method>()
        val parents = generateSequence<Class<*>>(type) { it.superclass }.takeWhile { it != Any::class.java }.toList()
        // From the closest one: it hides those of its parents.
        for (parent in parents) for (function in parent.declaredMethods) {
            if (Modifier.isStatic(function.modifiers) || Modifier.isPrivate(function.modifiers)) continue
            // Nobody outside Android could write this one.
            if (Modifier.isAbstract(function.modifiers) && !isSeen(function.modifiers)) return null
            found.putIfAbsent(signature(function), function)
        }
        fun interfaces(from: Class<*>): List<Class<*>> = from.interfaces.flatMap { listOf(it) + interfaces(it) }
        for (parent in parents.flatMap(::interfaces)) for (function in parent.methods) if (Modifier.isAbstract(function.modifiers)) found.putIfAbsent(signature(function), function)
        // What Java asks of every object stays as it is, as for an interface.
        val ofEveryObject = Any::class.java.declaredMethods.map(::signature).toSet()
        return found.filter { (signature, function) -> Modifier.isAbstract(function.modifiers) || isSeen(function.modifiers) && !Modifier.isFinal(function.modifiers) && !function.isSynthetic && signature !in ofEveryObject }.values
            .sortedBy(::signature)
    }

    private fun signature(function: Method) = function.name + Type.getMethodDescriptor(function)

    private fun ours(type: Class<*>) = "io/github/frankois944/salangane/callbacks/" + type.name.replace('.', '/').replace('$', '_')

    private fun subclass(type: Class<*>, functions: List<Method>): ByteArray {
        val own = Type.getObjectType(ours(type))
        val parent = Type.getType(type)
        // Java 6: the last format that does without the description of every jump.
        val writer = ClassWriter(ClassWriter.COMPUTE_MAXS)
        writer.visit(V1_6, ACC_PUBLIC or ACC_FINAL or ACC_SUPER, own.internalName, null, parent.internalName, null)
        writer.visitField(ACC_PRIVATE, "function", SWIFT.descriptor, null, null).visitEnd()
        fun write(access: Int, signature: Signature, body: GeneratorAdapter.() -> Unit) = GeneratorAdapter(access, signature, writer.visitMethod(access, signature.name, signature.descriptor, null, null)).run { visitCode(); body(); endMethod() }

        write(ACC_PUBLIC, Signature("<init>", Type.VOID_TYPE, arrayOf(SWIFT))) {
            loadThis(); invokeConstructor(parent, Signature("<init>", "()V"))
            loadThis(); loadArg(0); putField(own, "function", SWIFT)
            returnValue()
        }
        for (function in functions) {
            val signature = Signature(function.name, Type.getMethodDescriptor(function))
            val answer = signature.returnType
            val isAbstract = Modifier.isAbstract(function.modifiers)
            write(function.modifiers and (ACC_PUBLIC or ACC_PROTECTED), signature) {
                fun callParent() { loadThis(); loadArgs(); visitMethodInsn(INVOKESPECIAL, parent.internalName, signature.name, signature.descriptor, false) }
                // What Android does there still happens. With an answer to give, only when Swift gives none.
                if (answer == Type.VOID_TYPE && !isAbstract) callParent()
                loadThis(); getField(own, "function", SWIFT); push(function.name); loadArgArray(); invokeStatic(SWIFT, ANSWER)
                if (answer == Type.VOID_TYPE) pop() else {
                    val none = Label()
                    dup(); ifNull(none)
                    unbox(answer); returnValue()
                    mark(none); pop()
                    if (!isAbstract) callParent() else when (answer.sort) {
                        Type.LONG -> push(0L)
                        Type.FLOAT -> push(0f)
                        Type.DOUBLE -> push(0.0)
                        Type.OBJECT, Type.ARRAY -> visitInsn(ACONST_NULL)
                        else -> push(0)
                    }
                }
                returnValue()
            }
        }
        writer.visitEnd()
        return writer.toByteArray()
    }

    companion object {
        /** In `SwiftCallback.kt`. */
        private val SWIFT = Type.getObjectType("io/github/frankois944/salangane/SwiftFunction")
        private val ANSWER = Signature("answer", "(${SWIFT.descriptor}Ljava/lang/String;[Ljava/lang/Object;)Ljava/lang/Object;")

        /**
         * Among all the classes of Android, or of the libraries, those that a name of `.kotlin(…)` means: a package, without those inside it, or a class with the ones nested in it.
         * "name.*" is the package "name"; "name.**" takes those inside it too. They come package by package, a package before those inside it.
         *
         * Java's own classes are read from this computer's Java, not from Android's: one by one (`java.util.UUID`), never a whole package.
         */
        fun matching(name: String, all: Collection<String>): List<String> {
            val isJava = listOf("java.", "javax.").any { name.startsWith(it) }
            if (name.endsWith(".**")) {
                val root = name.removeSuffix(".**")
                // One word would bring the whole of Android, or all that a company has written.
                if ('.' !in root) throw GradleException("$name is too wide: name at least two words, as in android.nfc.**")
                return if (isJava) emptyList() else all.filter { it.startsWith("$root.") }.sortedBy { it.substringBeforeLast('.') }
            }
            val exact = name.removeSuffix(".*")
            return all.filter { it == exact || it.startsWith("$exact$") || !isJava && it.substringBeforeLast('.', "") == exact }
        }
    }
}
