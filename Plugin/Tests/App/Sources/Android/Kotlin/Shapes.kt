package io.github.frankois944.salangane.tests

import android.os.Handler
import android.os.Looper
import java.io.IOException
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.coroutines.suspendCoroutine

/** Between the page, in Swift, and the tests, in Kotlin. */
class Reports {
    fun add(text: String) { Received.add(text) }
    fun listen(action: (String) -> Unit) { Received.listener = action }
}
internal object Received {
    private val texts = mutableListOf<String>()
    @Volatile var listener: ((String) -> Unit)? = null
    @Synchronized fun add(text: String) { texts += text }
    @Synchronized fun all() = texts.toList()
    @Synchronized fun clear() = texts.clear()
}

/** Every kind of function an app's Kotlin can have: `importKotlin` must give them to Swift. */
class Shapes(private var count: Int) {
    constructor(text: String) : this(text.length)
    var name: String = "none"
    val isEmpty: Boolean get() = count == 0
    fun numbers(a: Int, b: Long, c: Double, d: Float, e: Boolean): String = "$a $b $c $d $e"
    fun maybe(text: String?): String? = text?.uppercase()
    fun same(number: Int) = "int $number"
    fun same(text: String) = "text $text"
    fun reversed(bytes: ByteArray): ByteArray = bytes.reversedArray()
    fun words(): List<String> = listOf("a", "é", "🐦")
    @Throws(IOException::class) fun fail(): String = throw IOException("no way")
    fun next(): Shapes = Shapes(count + 1)
    fun current() = count

    interface Listener {
        fun accepts(name: String, number: Int): Boolean
        fun changed()
        fun title(): String?
    }
    fun ask(listener: Listener): String { listener.changed(); return "${listener.accepts("a", 3)} ${listener.accepts("b", 4)} ${listener.title()}" }
    /** What Java asks of every object: the Swift function must not receive it. */
    fun identity(listener: Listener) = listener == listener && !listener.equals("x") && listener.hashCode() == listener.hashCode() && listener.toString().startsWith("Swift callback")

    suspend fun now(text: String): String = "now $text"
    suspend fun later(text: String): String = suspendCoroutine { end -> Handler(Looper.getMainLooper()).postDelayed({ end.resume("later $text") }, 50) }
    @Throws(IOException::class) suspend fun broken(): String = suspendCoroutine { end -> Handler(Looper.getMainLooper()).post { end.resumeWithException(IOException("broken")) } }

    /** swift-java 0.7.0 cannot import an enumeration, nor what mentions it: the rest of the class must still arrive. */
    enum class Side { LEFT, RIGHT }
    fun side(isLeft: Boolean): Side = if (isLeft) Side.LEFT else Side.RIGHT
    fun collect() { repeat(3) { Runtime.getRuntime().gc(); System.runFinalization(); Thread.sleep(50) } }
}
object Single { @JvmStatic fun answer() = 42 }
