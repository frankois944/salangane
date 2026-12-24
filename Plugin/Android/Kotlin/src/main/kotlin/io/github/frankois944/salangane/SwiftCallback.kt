package io.github.frankois944.salangane

import java.lang.reflect.InvocationHandler
import java.lang.reflect.Method
import java.lang.reflect.Proxy
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.intrinsics.COROUTINE_SUSPENDED

/** Lets Swift answer in place of a Kotlin or Java interface. The same names are in `SalanganeKotlin/Callbacks.swift`. */
internal object SwiftCallback {
    /** An object that implements this interface, whatever it is: a listener, a Kotlin lambda… */
    @JvmStatic fun forInterface(type: String, id: Long): Any {
        val loader = SwiftCallback::class.java.classLoader
        return Proxy.newProxyInstance(loader, arrayOf(Class.forName(type, false, loader)), Handler(id))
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

    @JvmStatic private external fun call(id: Long, function: String, values: Array<Any?>?): Any?
    @JvmStatic private external fun forget(id: Long)

    private class Handler(private val id: Long) : InvocationHandler {
        override fun invoke(proxy: Any, method: Method, values: Array<Any?>?): Any? {
            if (method.declaringClass == Any::class.java) return when (method.name) {
                "equals" -> proxy === values?.get(0)
                "hashCode" -> System.identityHashCode(proxy)
                else -> "Swift callback #$id"
            }
            val answer = call(id, method.name, values)
            // Java rejects "nothing" where it expects a number or a boolean: zero, or false.
            val type = method.returnType
            return if (answer == null && type.isPrimitive && type != Void.TYPE) java.lang.reflect.Array.get(java.lang.reflect.Array.newInstance(type, 1), 0) else answer
        }

        /** Nobody in Kotlin can call back any more: Swift can forget its function and what it retains. */
        @Suppress("unused") protected fun finalize() = forget(id)
    }
}
