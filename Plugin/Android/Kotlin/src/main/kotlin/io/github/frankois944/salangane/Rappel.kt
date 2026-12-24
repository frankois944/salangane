package io.github.frankois944.salangane

import java.lang.reflect.InvocationHandler
import java.lang.reflect.Method
import java.lang.reflect.Proxy
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.intrinsics.COROUTINE_SUSPENDED

/** Laisse Swift répondre à la place d'une interface Kotlin ou Java. Les mêmes noms sont dans `SalanganeKotlin/Rappels.swift`. */
internal object Rappel {
    /** Un objet qui remplit cette interface, quelle qu'elle soit : un écouteur, une lambda Kotlin… */
    @JvmStatic fun pour(type: String, numero: Long): Any {
        val chargeur = Rappel::class.java.classLoader
        return Proxy.newProxyInstance(chargeur, arrayOf(Class.forName(type, false, chargeur)), Gardien(numero))
    }

    /** La fin d'une fonction `suspend`. */
    @JvmStatic fun suite(numero: Long): Any = object : Continuation<Any?> {
        override val context = EmptyCoroutineContext
        override fun resumeWith(result: Result<Any?>) {
            result.fold({ appeler(numero, "fin", arrayOf(it)) }, { appeler(numero, "erreur", arrayOf(it.toString())) })
            oublier(numero)
        }
    }

    /** La fonction répondra plus tard, par sa suite. */
    @JvmStatic fun estSuspendue(reponse: Any?) = reponse === COROUTINE_SUSPENDED

    @JvmStatic private external fun appeler(numero: Long, fonction: String, valeurs: Array<Any?>?): Any?
    @JvmStatic private external fun oublier(numero: Long)

    private class Gardien(private val numero: Long) : InvocationHandler {
        override fun invoke(proxy: Any, methode: Method, valeurs: Array<Any?>?): Any? {
            if (methode.declaringClass == Any::class.java) return when (methode.name) {
                "equals" -> proxy === valeurs?.get(0)
                "hashCode" -> System.identityHashCode(proxy)
                else -> "Rappel Swift n° $numero"
            }
            val reponse = appeler(numero, methode.name, valeurs)
            // Java refuse « rien » là où il attend un nombre ou un booléen : zéro, ou faux.
            val type = methode.returnType
            return if (reponse == null && type.isPrimitive && type != Void.TYPE) java.lang.reflect.Array.get(java.lang.reflect.Array.newInstance(type, 1), 0) else reponse
        }

        /** Plus personne en Kotlin ne peut rappeler : Swift peut oublier sa fonction et ce qu'elle retient. */
        @Suppress("unused") protected fun finalize() = oublier(numero)
    }
}
