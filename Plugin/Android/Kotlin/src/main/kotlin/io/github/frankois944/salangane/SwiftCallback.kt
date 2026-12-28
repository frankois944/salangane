package io.github.frankois944.salangane

import java.lang.reflect.InvocationHandler
import java.lang.reflect.Method
import java.lang.reflect.Proxy
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.intrinsics.COROUTINE_SUSPENDED

/** Lets Swift answer in place of a Kotlin or Java interface, or of an abstract class or a `…Callback` of Android. The same names are in `SalanganeKotlin/Callbacks.swift`. */
internal object SwiftCallback {
    /** An object that implements this interface, whatever it is: a listener, a Kotlin lambda… For an abstract class, the build wrote a subclass (`WriteCallbacks.kt`). */
    @JvmStatic fun forInterface(type: String, id: Long): Any {
        val loader = SwiftCallback::class.java.classLoader
        val wanted = Class.forName(type, false, loader)
        val function = SwiftFunction(id)
        if (wanted.isInterface) return Proxy.newProxyInstance(loader, arrayOf(wanted), Handler(function))
        val ours = try { Class.forName("io.github.frankois944.salangane.callbacks.${type.replace('$', '_')}", true, loader) } catch (_: ClassNotFoundException) {
            throw IllegalArgumentException("Swift cannot answer for $type: only for an interface, or for an abstract class or a \"…Callback\" of Android named in Package.swift that can be made without any value")
        }
        return ours.getConstructor(SwiftFunction::class.java).newInstance(function)
    }

    /** The end of a `suspend` function. */
    @JvmStatic fun continuation(id: Long): Any = object : Continuation<Any?> {
        override val context = EmptyCoroutineContext
        override fun resumeWith(result: Result<Any?>) {
            result.fold({ call(id, "result", arrayOf(it)) }, { call(id, "error", arrayOf(it.toString())) })
            forget(id)
        }
    }

    /** The function will answer later, through its continuation. */
    @JvmStatic fun isSuspended(answer: Any?) = answer === COROUTINE_SUSPENDED

    @JvmStatic external fun call(id: Long, function: String, values: Array<Any?>?): Any?
    @JvmStatic external fun forget(id: Long)

    private class Handler(private val function: SwiftFunction) : InvocationHandler {
        override fun invoke(proxy: Any, method: Method, values: Array<Any?>?): Any? {
            if (method.declaringClass == Any::class.java) return when (method.name) {
                "equals" -> proxy === values?.get(0)
                "hashCode" -> System.identityHashCode(proxy)
                else -> "Swift callback #${function.id}"
            }
            val answer = SwiftFunction.answer(function, method.name, values)
            // Java rejects "nothing" where it expects a number or a boolean: zero, or false.
            val type = method.returnType
            return if (answer == null && type.isPrimitive && type != Void.TYPE) java.lang.reflect.Array.get(java.lang.reflect.Array.newInstance(type, 1), 0) else answer
        }
    }
}

/** A Swift function, known by its number. The subclasses written by the build hold one too. */
internal class SwiftFunction(val id: Long) {
    /** Nobody in Kotlin can call back any more: Swift can forget its function and what it retains. */
    @Suppress("unused") protected fun finalize() = SwiftCallback.forget(id)

    companion object {
        /** Without a function, the object is still being made: its parent's constructor can already call it. */
        @JvmStatic fun answer(function: SwiftFunction?, name: String, values: Array<Any?>?): Any? = function?.let { SwiftCallback.call(it.id, name, values) }
    }
}
